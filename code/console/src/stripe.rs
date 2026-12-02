//! Payments, handed out to Stripe (business/MEMBERSHIP.md; migration 34). Nala never sees or stores card data.
//!
//! How a sale works:
//!   1. /buy/<product>?email=...  records the buyer (guest or member) and a pending purchase, then asks Stripe for a
//!      Checkout page and sends the buyer there. Stripe takes the card.
//!   2. Stripe calls /stripe/webhook when the payment completes. The call is signed; only a correctly signed event may
//!      grant anything (dossier credits, a subscription). Each event is handled once (member.stripe_event).
//! Until Stripe is connected (no STRIPE_SECRET_KEY, or no Stripe price on the product), /buy shows what it WOULD do.
//! Keys come from the environment only, never the repo. A live key (sk_live_) is refused unless NALA_STRIPE_LIVE=1.

use anyhow::{Context, Result, bail};
use hmac::{Hmac, Mac};
use serde_json::Value;
use sha2::Sha256;
use sqlx::{PgConnection, Row};

pub enum Outcome { Redirect(String), Stub(String) }

/// The secret key and its mode, if Stripe is connected
pub fn key() -> Result<Option<(String, &'static str)>> {
    let Ok(k) = std::env::var("STRIPE_SECRET_KEY") else { return Ok(None) };
    if k.starts_with("sk_test_") || k.starts_with("rk_test_") { return Ok(Some((k, "test"))); }
    if k.starts_with("sk_live_") || k.starts_with("rk_live_") {
        if std::env::var("NALA_STRIPE_LIVE").as_deref() == Ok("1") { return Ok(Some((k, "live"))); }
        bail!("a LIVE Stripe key is set: refused (set NALA_STRIPE_LIVE=1 only in production)");
    }
    bail!("STRIPE_SECRET_KEY does not look like a Stripe key")
}

pub(crate) fn public_url() -> String { std::env::var("NALA_PUBLIC_URL").unwrap_or_else(|_| "http://localhost:3001".into()) }

/// Step 1: record the buyer and the pending purchase, then hand over to Stripe Checkout (or explain the stub)
pub async fn checkout(conn: &mut PgConnection, product: &str, email: &str, hull: Option<&str>) -> Result<Outcome> {
    // Sparse-dossier guard (BJ): a buyer who picked a boat is never sent to pay for one with too little on file
    if let Some(h) = hull.filter(|_| product != "market_1") {
        let (pct, min): (i32, f64) = sqlx::query_as("SELECT gold.dossier_completeness($1::uuid), (SELECT value::float8 FROM member.setting WHERE name = 'min_dossier_pct')")
            .bind(h).fetch_one(&mut *conn).await?;
        if (pct as f64) < min {
            return Ok(Outcome::Stub(sparse_message(pct, min)));
        }
    }
    let p = sqlx::query("SELECT title, kind, stripe_price_id FROM member.product WHERE product = $1 AND active")
        .bind(product).fetch_optional(&mut *conn).await?.with_context(|| format!("no such product: {product}"))?;
    let (title, kind, price): (String, String, Option<String>) = (p.get(0), p.get(1), p.get(2));
    if kind == "free" { bail!("{title} is free: no payment needed"); }
    let customer: String = sqlx::query_scalar(
        "INSERT INTO member.customer (email) VALUES ($1) ON CONFLICT (email) DO UPDATE SET email = EXCLUDED.email RETURNING customer_id::text")
        .bind(email).fetch_one(&mut *conn).await.context("email not accepted")?;
    let purchase: Option<i64> = if kind == "one_time" {
        Some(sqlx::query_scalar("INSERT INTO member.purchase (customer_id, product, amount, hull_id) VALUES ($1::uuid, $2, 0, $3::uuid) RETURNING purchase_id")
            .bind(&customer).bind(product).bind(hull).fetch_one(&mut *conn).await?)
    } else { None };

    let (key, price) = match (key()?, price) {
        (Some((k, _)), Some(p)) => (k, p),
        (k, p) => return Ok(Outcome::Stub(format!(
            "<h2>Checkout (not connected yet)</h2><p>Recorded <b>{}</b> for {} as a pending purchase{}. With Stripe connected, the buyer would now go to
             Stripe's own checkout page ({} mode) and Stripe would tell Nala when the payment completes.</p>
             <p class=\"muted\">Missing: {}{}</p>",
            crate::esc(&title), crate::esc(email), purchase.map(|n| format!(" (#{n})")).unwrap_or_default(),
            if kind == "subscription" { "subscription" } else { "one-time payment" },
            if k.is_none() { "the Stripe test key (STRIPE_SECRET_KEY). " } else { "" },
            if p.is_none() { "a Stripe price for this product (member.product.stripe_price_id)." } else { "" }))),
    };

    let mut form: Vec<(String, String)> = vec![
        ("mode".into(), if kind == "subscription" { "subscription".into() } else { "payment".into() }),
        ("line_items[0][price]".into(), price),
        ("line_items[0][quantity]".into(), "1".into()),
        ("customer_email".into(), email.into()),
        ("client_reference_id".into(), customer.clone()),
        ("metadata[product]".into(), product.into()),
        // a buyer who picked a boat comes back to that boat's dossier, with the checkout id as the proof of payment
        ("success_url".into(), match hull {
            Some(h) if product == "market_1" => format!("{}/market/{h}?cs={{CHECKOUT_SESSION_ID}}", public_url()),
            Some(h) => format!("{}/dossier/{h}?cs={{CHECKOUT_SESSION_ID}}", public_url()),
            None => format!("{}/thanks?cs={{CHECKOUT_SESSION_ID}}", public_url()),
        }),
        ("cancel_url".into(), match hull {
            Some(h) if product == "market_1" => format!("{}/market/{h}", public_url()),
            Some(h) => format!("{}/dossier/{h}", public_url()),
            None => format!("{}/", public_url()),
        }),
    ];
    if let Some(n) = purchase { form.push(("metadata[purchase_id]".into(), n.to_string())); }
    let resp: Value = reqwest::Client::new().post("https://api.stripe.com/v1/checkout/sessions")
        .basic_auth(key, None::<&str>).form(&form).send().await?.json().await?;
    let (Some(id), Some(url)) = (resp["id"].as_str(), resp["url"].as_str()) else {
        bail!("Stripe refused the checkout: {}", resp["error"]["message"].as_str().unwrap_or("no reason given"));
    };
    sqlx::query("INSERT INTO member.payment_ref (customer_id, purchase_id, kind, provider_ref, status) VALUES ($1::uuid, $2, 'checkout_session', $3, 'open')")
        .bind(&customer).bind(purchase).bind(id).execute(&mut *conn).await?;
    Ok(Outcome::Redirect(url.to_string()))
}

/// What the buyer sees when a dossier is too sparse: nothing charged, credit kept
/// Has this checkout been paid for this boat? (the return link's proof of payment, until member sign-in exists)
pub async fn paid_for(conn: &mut PgConnection, hull: &str, checkout: &str) -> Result<Option<bool>> {
    let row: Option<(String, Option<String>)> = sqlx::query_as(
        "SELECT r.status, p.status FROM member.payment_ref r JOIN member.purchase p ON p.purchase_id = r.purchase_id
          WHERE r.provider_ref = $1 AND p.hull_id = $2::uuid")
        .bind(checkout).bind(hull).fetch_optional(&mut *conn).await?;
    Ok(row.map(|(r, p)| r == "complete" && p.as_deref() == Some("paid")))
}

pub fn sparse_message(pct: i32, min: f64) -> String {
    format!(r#"<h2>Not enough on file yet</h2><p>This boat's dossier is only <b>{pct}% complete</b> (a full dossier needs at least {min:.0}%).
        <b>You have not been charged and no credit was used.</b> You can use it on another hull, or track this boat and we will tell you when more is on file.</p>"#)
}

/// What a member sees after trying to open a dossier with a credit
pub fn unlock_message(code: &str) -> &'static str {
    match code {
        "unlocked" => "Dossier unlocked: it is yours to keep. One credit used.",
        "already_unlocked" => "You already own this dossier. No credit used.",
        "too_sparse" => "Not enough on file for a full dossier on this boat yet. Your credit has not been used: you can use it for another hull.",
        "no_credit" => "No dossier credits left. Buy a 1-boat or 3-boat pack to open this dossier.",
        _ => "Something went wrong. No credit used.",
    }
}

/// Check Stripe's signature header ("t=<time>,v1=<hmac>") against the webhook secret; reject anything older than 5 minutes
pub fn verify(sig_header: &str, body: &[u8], secret: &str, now: i64) -> bool {
    let mut t = None;
    let mut sigs = Vec::new();
    for part in sig_header.split(',') {
        match part.split_once('=') { Some(("t", v)) => t = v.parse::<i64>().ok(), Some(("v1", v)) => sigs.push(v.to_string()), _ => {} }
    }
    let Some(t) = t else { return false };
    if (now - t).abs() > 300 { return false; }
    let Ok(mut mac) = Hmac::<Sha256>::new_from_slice(secret.as_bytes()) else { return false };
    mac.update(format!("{t}.").as_bytes());
    mac.update(body);
    let expected = hex::encode(mac.finalize().into_bytes());
    sigs.iter().any(|s| s.len() == expected.len() && s.bytes().zip(expected.bytes()).fold(0u8, |a, (x, y)| a | (x ^ y)) == 0)
}

/// Step 2: Stripe's notice. Stored once; grants only when the signature checks out.
pub async fn webhook(conn: &mut PgConnection, sig_header: &str, body: &[u8]) -> Result<String> {
    let secret = std::env::var("STRIPE_WEBHOOK_SECRET").unwrap_or_default();
    let now = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH)?.as_secs() as i64;
    let verified = !secret.is_empty() && verify(sig_header, body, &secret, now);
    let ev: Value = serde_json::from_slice(body).context("not JSON")?;
    let (Some(id), Some(kind)) = (ev["id"].as_str(), ev["type"].as_str()) else { bail!("not a Stripe event") };
    let fresh = sqlx::query("INSERT INTO member.stripe_event (event_id, type, verified) VALUES ($1, $2, $3) ON CONFLICT DO NOTHING")
        .bind(id).bind(kind).bind(verified).execute(&mut *conn).await?.rows_affected() == 1;
    if !fresh { return Ok("already handled".into()); }
    if !verified { return Ok("recorded, NOT verified: nothing granted".into()); }
    if kind != "checkout.session.completed" { return Ok("recorded".into()); }

    let o = &ev["data"]["object"];
    let customer = o["client_reference_id"].as_str().context("no client_reference_id")?;
    let product = o["metadata"]["product"].as_str().context("no product")?;
    let amount = o["amount_total"].as_i64().unwrap_or(0) as f64 / 100.0;
    let currency = o["currency"].as_str().unwrap_or("usd").to_uppercase();
    let session = o["id"].as_str().unwrap_or_default();
    sqlx::query("UPDATE member.payment_ref SET status = 'complete', amount = $2, currency = $3 WHERE provider_ref = $1")
        .bind(session).bind(amount).bind(&currency).execute(&mut *conn).await?;
    if let Some(purchase) = o["metadata"]["purchase_id"].as_str().and_then(|p| p.parse::<i64>().ok()) {
        sqlx::query("UPDATE member.purchase SET status = 'paid', paid_at = now(), amount = $2, currency = $3 WHERE purchase_id = $1")
            .bind(purchase).bind(amount).bind(&currency).execute(&mut *conn).await?;
        sqlx::query("INSERT INTO member.entitlement (customer_id, kind, credits, purchase_id)
                     SELECT $1::uuid, 'dossier_credit', dossier_credits, $2 FROM member.product WHERE product = $3 AND dossier_credits > 0")
            .bind(customer).bind(purchase).bind(product).execute(&mut *conn).await?;
        // bought for a particular boat: spend the credit on it straight away (the sparse guard ran before checkout)
        sqlx::query("SELECT member.unlock_dossier($1::uuid, hull_id) FROM member.purchase WHERE purchase_id = $2 AND hull_id IS NOT NULL")
            .bind(customer).bind(purchase).execute(&mut *conn).await?;
    }
    if let Some(sub) = o["subscription"].as_str() {
        sqlx::query("INSERT INTO member.subscription (customer_id, plan, stripe_subscription_id) VALUES ($1::uuid, $2, $3) ON CONFLICT DO NOTHING")
            .bind(customer).bind(product).bind(sub).execute(&mut *conn).await?;
    }
    sqlx::query("UPDATE member.stripe_event SET processed_at = now() WHERE event_id = $1").bind(id).execute(&mut *conn).await?;
    Ok(format!("granted {product}"))
}

/// The Members tab: products, Stripe connection, recent sales and events
pub async fn page(conn: &mut PgConnection) -> Result<String> {
    let esc = crate::esc;
    let have: bool = sqlx::query_scalar("SELECT to_regclass('member.product') IS NOT NULL").fetch_one(&mut *conn).await?;
    if !have { return Ok(r#"<h2>Membership / Products</h2><p class="err">Migration 34 is not applied yet.</p>"#.into()); }
    let conn_state = match key() {
        Ok(Some((_, mode))) => format!("<b class=\"ok-msg\">connected ({mode} mode)</b>"),
        Ok(None) => "not connected (no STRIPE_SECRET_KEY)".into(),
        Err(e) => format!("<b class=\"err\">{}</b>", esc(&e.to_string())),
    };
    let hook = if std::env::var("STRIPE_WEBHOOK_SECRET").is_ok() { "set" } else { "not set (events are recorded but grant nothing)" };
    let n = |sql: &'static str| sqlx::query_scalar::<_, i64>(sql);
    let customers = n("SELECT count(*) FROM member.customer").fetch_one(&mut *conn).await?;
    let paid = n("SELECT count(*) FROM member.purchase WHERE status = 'paid'").fetch_one(&mut *conn).await?;
    let subs = n("SELECT count(*) FROM member.subscription WHERE status = 'active'").fetch_one(&mut *conn).await?;
    let mut h = format!(r#"<h2>Membership / Products</h2><div class="cards">
        <a class="card"><span class="big">{customers}</span>members and buyers</a><a class="card"><span class="big">{paid}</span>paid purchases</a>
        <a class="card"><span class="big">{subs}</span>active subscriptions</a></div>
        <p>Stripe: {conn_state} · webhook signing secret: {hook}</p>
        <h3>Products</h3><table><tr><th>Product</th><th>Kind</th><th>Grants</th><th>Stripe price</th><th>Try it</th></tr>"#);
    for r in sqlx::query("SELECT product, title, kind, dossier_credits, owner_access, stripe_price_id FROM member.product WHERE active ORDER BY kind, product")
        .fetch_all(&mut *conn).await? {
        let (code, title, kind, credits, owner, price): (String, String, String, i32, bool, Option<String>) =
            (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4), r.get(5));
        let grants = match (credits, owner) { (0, true) => "class data incl. maintenance".to_string(), (0, false) => "—".into(), (c, _) => format!("{c} dossier credit{}", if c == 1 { "" } else { "s" }) };
        let tryit = if kind == "free" { String::new() } else {
            format!(r#"<form action="/buy/{code}" method="get" style="display:flex;gap:6px"><input name="email" type="email" placeholder="test buyer email" required><button>Buy</button></form>"#) };
        h += &format!("<tr><td><b>{}</b><small>{}</small></td><td>{}</td><td>{}</td><td>{}</td><td>{tryit}</td></tr>", esc(&title), esc(&code), esc(&kind), esc(&grants),
            price.map(|p| esc(&p)).unwrap_or(r#"<span class="muted">not set</span>"#.into()));
    }
    h += "</table><h3>Latest Stripe events</h3><table><tr><th>When</th><th>Event</th><th>Signed</th><th>Handled</th></tr>";
    for r in sqlx::query("SELECT received_at::text, type, verified, processed_at IS NOT NULL FROM member.stripe_event ORDER BY received_at DESC LIMIT 10")
        .fetch_all(&mut *conn).await? {
        h += &format!("<tr><td>{}</td><td>{}</td><td>{}</td><td>{}</td></tr>", esc(&r.get::<String, _>(0)[..16]), esc(&r.get::<String, _>(1)),
            if r.get(2) { "yes" } else { "NO" }, if r.get(3) { "yes" } else { "—" });
    }
    Ok(h + "</table>")
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn signature_check() {
        let (secret, body, t) = ("whsec_test", br#"{"id":"evt_1"}"#.as_slice(), 1_700_000_000i64);
        let mut mac = Hmac::<Sha256>::new_from_slice(secret.as_bytes()).unwrap();
        mac.update(format!("{t}.").as_bytes());
        mac.update(body);
        let good = format!("t={t},v1={}", hex::encode(mac.finalize().into_bytes()));
        assert!(verify(&good, body, secret, t + 10));
        assert!(!verify(&good, body, secret, t + 1000), "too old");
        assert!(!verify(&good, b"{\"id\":\"evt_2\"}", secret, t), "body changed");
        assert!(!verify(&good, body, "whsec_other", t), "wrong secret");
    }
}
