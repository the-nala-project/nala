//! Watchlist and digest (migration 55): a signed-in member watches classes and boats; `console --digest` (weekly) emails
//! each member what changed since their last digest. Changes: new asking prices on a watched class or boat, new facts
//! accepted on a watched boat, a new State of the Fleet edition. No owner data; unwatch from the account page.

use anyhow::Result;
use sqlx::{PgConnection, Row};

use crate::esc;

fn public_url() -> String { std::env::var("NALA_PUBLIC_URL").unwrap_or_else(|_| "http://localhost:8080".into()) }

pub async fn is_watching(conn: &mut PgConnection, member: &str, entity: &str) -> Result<bool> {
    Ok(sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM member.watch_item WHERE customer_id = $1::uuid AND entity_id = $2::uuid)")
        .bind(member).bind(entity).fetch_one(&mut *conn).await?)
}

/// Watch or unwatch; the kind is read from the entity itself
pub async fn toggle(conn: &mut PgConnection, member: &str, entity: &str) -> Result<bool> {
    if is_watching(conn, member, entity).await? {
        sqlx::query("DELETE FROM member.watch_item WHERE customer_id = $1::uuid AND entity_id = $2::uuid").bind(member).bind(entity).execute(&mut *conn).await?;
        return Ok(false);
    }
    let kind: Option<String> = sqlx::query_scalar("SELECT CASE entity_type WHEN 'design' THEN 'class' WHEN 'hull' THEN 'hull' END FROM core.entity
                                                    WHERE entity_id = $1::uuid AND merged_into IS NULL").bind(entity).fetch_optional(&mut *conn).await?.flatten();
    let Some(kind) = kind else { return Ok(false) };
    sqlx::query("INSERT INTO member.watch_item (customer_id, kind, entity_id) VALUES ($1::uuid, $2, $3::uuid) ON CONFLICT DO NOTHING")
        .bind(member).bind(kind).bind(entity).execute(&mut *conn).await?;
    Ok(true)
}

/// The Watch button (a form posting to /watch/<id>); signed-out visitors get a sign-in link
pub fn button(entity: &str, back: &str, watching: Option<bool>, what: &str) -> String {
    match watching {
        None => format!(r#"<p class="watch"><a href="/signin?next={back}">Sign in to watch this {what}</a>: a weekly email when she's listed, her price changes or new facts arrive.</p>"#),
        Some(w) => format!(r#"<form class="watch" method="post" action="/watch/{entity}"><input type="hidden" name="back" value="{back}">
<button>{}</button> <small class="muted">{}</small></form>"#,
            if w { format!("✓ Watching this {what} (stop)") } else { format!("☆ Watch this {what}") },
            if w { "in your weekly digest" } else { "a weekly email when one is listed, a price changes or new facts arrive" }),
    }
}

/// The member's watchlist, for the account page
pub async fn account_list(conn: &mut PgConnection, member: &str) -> Result<String> {
    let rows = sqlx::query("SELECT w.kind, e.entity_id::text, e.label FROM member.watch_item w JOIN core.entity e ON e.entity_id = w.entity_id
                             WHERE w.customer_id = $1::uuid ORDER BY w.kind, e.label").bind(member).fetch_all(&mut *conn).await?;
    let mut rows = rows;   // A to Z within each kind, numbers by value (BJ Dec 9)
    rows.sort_by(|a, b| a.get::<String, _>(0).cmp(&b.get::<String, _>(0)).then_with(|| crate::order::natural_cmp(&a.get::<String, _>(2), &b.get::<String, _>(2))));
    let mut h = String::from("<h2>Your watchlist</h2>");
    if rows.is_empty() { return Ok(h + r#"<p class="muted">Nothing yet. Open a class or a boat and press "Watch".</p>"#) }
    h += "<ul>";
    for r in rows {
        let (kind, id, label): (String, String, String) = (r.get(0), r.get(1), r.get(2));
        let (href, what) = if kind == "class" { (format!("/class/{id}"), "class") } else { (format!("/dossier/{id}"), "boat") };
        h += &format!(r#"<li><a href="{href}">{}</a> <small class="muted">{what}</small>
<form method="post" action="/watch/{id}" style="display:inline"><input type="hidden" name="back" value="/account"><button>stop</button></form></li>"#,
            esc(label.split(" [").next().unwrap_or(&label)));
    }
    Ok(h + "</ul><p class=\"muted\"><small>The digest comes weekly, only when something changed.</small></p>")
}

/// What changed for one member since `since`: (text lines, html lines)
async fn changes(conn: &mut PgConnection, member: &str, since: &str) -> Result<Vec<(String, String)>> {
    let base = public_url();
    let mut out = Vec::new();
    // new asking prices on a watched boat, or on any boat of a watched class
    let rows = sqlx::query("WITH w AS (SELECT entity_id, kind FROM member.watch_item WHERE customer_id = $1::uuid),
           hulls AS (SELECT entity_id AS hull FROM w WHERE kind = 'hull'
                     UNION SELECT r.from_entity FROM w JOIN core.relationship r ON r.to_entity = w.entity_id AND r.rel_type = 'instance_of_design'
                            AND r.recorded_to IS NULL AND r.status <> 'rejected' WHERE w.kind = 'class')
         SELECT DISTINCT ON (p.hull_id) p.hull_id::text, h.label, p.amount::float8, p.seen_on::text,
                (SELECT count(DISTINCT q.amount) FROM gold.price_point q WHERE q.hull_id = p.hull_id) > 1 AS changed
           FROM gold.price_point p JOIN hulls ON hulls.hull = p.hull_id JOIN core.entity h ON h.entity_id = p.hull_id
          WHERE p.seen_on > $2::timestamptz::date AND p.currency = 'USD' AND p.status <> 'rejected'
          ORDER BY p.hull_id, p.seen_on DESC").bind(member).bind(since).fetch_all(&mut *conn).await?;
    for r in rows {
        let (id, label, amt, _seen, changed): (String, String, f64, Option<String>, bool) = (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4));
        let name = label.split(" [").next().unwrap_or(&label).to_string();
        let what = if changed { "new asking price" } else { "listed for sale" };
        out.push((format!("{name}: {what}, ${:.0}k  {base}/dossier/{id}", amt / 1000.0),
                  format!(r#"<a href="{base}/dossier/{id}">{}</a>: {what}, ${:.0}k"#, esc(&name), amt / 1000.0)));
    }
    // new facts accepted on a watched boat
    let rows = sqlx::query("SELECT e.entity_id::text, e.label, count(*) FROM member.watch_item w JOIN core.entity e ON e.entity_id = w.entity_id
                              JOIN core.claim c ON c.entity_id = w.entity_id AND c.status = 'accepted' AND c.recorded_to IS NULL
                             WHERE w.customer_id = $1::uuid AND w.kind = 'hull' AND coalesce(c.decided_at, c.recorded_from) > $2::timestamptz
                               AND c.attribute NOT IN ('owner_type', 'party_name')
                             GROUP BY 1, 2").bind(member).bind(since).fetch_all(&mut *conn).await?;
    for r in rows {
        let (id, label, n): (String, String, i64) = (r.get(0), r.get(1), r.get(2));
        let name = label.split(" [").next().unwrap_or(&label).to_string();
        out.push((format!("{name}: {n} new fact{} on file  {base}/dossier/{id}", if n == 1 { "" } else { "s" }),
                  format!(r#"<a href="{base}/dossier/{id}">{}</a>: {n} new fact{} on file"#, esc(&name), if n == 1 { "" } else { "s" })));
    }
    // a new State of the Fleet edition
    let ed: Option<i32> = sqlx::query_scalar("SELECT max(edition) FROM gold.fleet_edition WHERE published_at > $1::timestamptz").bind(since).fetch_one(&mut *conn).await?;
    if let Some(y) = ed {
        out.push((format!("The {y} State of the Fleet is out  {base}/fleet/{y}"), format!(r#"The <a href="{base}/fleet/{y}">{y} State of the Fleet</a> is out"#)));
    }
    Ok(out)
}

/// `console --digest [--dry-run]`: one email per member with changes; prints what it sends. Returns (members, emails).
pub async fn send_digests(conn: &mut PgConnection, dry: bool) -> Result<(usize, usize)> {
    let members = sqlx::query("SELECT c.customer_id::text, c.email::text,
             coalesce((SELECT max(sent_at) FROM member.digest_sent d WHERE d.customer_id = c.customer_id),
                      (SELECT min(created_at) FROM member.watch_item w WHERE w.customer_id = c.customer_id))::text
        FROM member.customer c WHERE c.status = 'active' AND EXISTS (SELECT 1 FROM member.watch_item w WHERE w.customer_id = c.customer_id)")
        .fetch_all(&mut *conn).await?;
    let (n, mut sent) = (members.len(), 0);
    for m in members {
        let (id, email, since): (String, String, String) = (m.get(0), m.get(1), m.get(2));
        let ch = changes(conn, &id, &since).await?;
        if ch.is_empty() { continue }
        let text = format!("What changed on your Pedigreed Yacht Guide watchlist:\n\n{}\n\nStop or change what you watch: {}/account\n",
            ch.iter().map(|c| format!("- {}", c.0)).collect::<Vec<_>>().join("\n"), public_url());
        let html = format!(r#"<p>What changed on your Pedigreed Yacht Guide watchlist:</p><ul>{}</ul><p><small>Stop or change what you watch: <a href="{}/account">your account</a></small></p>"#,
            ch.iter().map(|c| format!("<li>{}</li>", c.1)).collect::<String>(), public_url());
        println!("digest -> {} ({} item{})", if dry { email.clone() } else { "member".into() }, ch.len(), if ch.len() == 1 { "" } else { "s" });
        if dry { println!("{text}"); continue }
        crate::mail::send(&email, "Your watchlist: what changed this week", &text, &html).await?;
        sqlx::query("INSERT INTO member.digest_sent (customer_id, items) VALUES ($1::uuid, $2)").bind(&id).bind(ch.len() as i32).execute(&mut *conn).await?;
        sent += 1;
    }
    Ok((n, sent))
}
