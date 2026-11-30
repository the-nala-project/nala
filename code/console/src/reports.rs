//! Report products (migration 46; business/STATE_OF_THE_FLEET.md, business/CLASS_MARKET_REPORT.md). Nala publishes alone.
//! Public:  /fleet (editions)   /fleet/<year> (one frozen edition)   /market (class teasers)   /market/<class> (one class)
//!          + a Survivors and a Market block on every Class Profile (from the latest published edition / period)
//! Curator: /reports  preview of today's numbers, and the buttons that publish (freeze) an edition or a market period.

use anyhow::Result;
use sqlx::{PgConnection, Row};

use crate::esc;

/// 1234567.0 -> "$1,234,567"
fn usd(v: f64) -> String {
    let n = v.round() as i64;
    let s = n.abs().to_string();
    let mut out = String::new();
    for (i, ch) in s.chars().enumerate() {
        if i > 0 && (s.len() - i) % 3 == 0 { out.push(','); }
        out.push(ch);
    }
    format!("{}${out}", if n < 0 { "-" } else { "" })
}
fn opt_usd(v: Option<f64>) -> String { v.map(usd).unwrap_or_else(|| "<span class=\"muted\">too few to say</span>".into()) }

const FLEET_METHOD: &str = r#"<h2 id="method">How these numbers are made</h2>
<p><b>Hulls on file</b> are the boats of each class Nala has found and a curator has accepted: from the US Coast Guard vessel file,
the Transport Canada register, broker listings and published rosters. It is not the builder's full production count.</p>
<ul><li><b>Documented (USCG):</b> the boat is in the Coast Guard's most recent monthly file.</li>
<li><b>Registered in Canada:</b> a Transport Canada registration is on file.</li>
<li><b>Seen in the last 10 years:</b> a registry record or a listing within ten years (or known to be in storage).</li>
<li><b>Dormant:</b> last heard from more than ten years ago. <b>Silence is never counted as loss.</b></li>
<li><b>Lost:</b> only a documented total loss (sinking, wreck, fire) with a cited source.</li></ul>
<p>Each edition is frozen when published so that year-on-year comparisons stay honest; corrections appear as dated errata.
No owner names and no locations are published.</p>"#;

/// /fleet: every published edition, newest first
pub async fn fleet_index(conn: &mut PgConnection) -> Result<String> {
    let mut h = String::from(r#"<article class="report"><p class="kicker">State of the Fleet</p><h1>How many are left</h1>
<p class="lede">Once a year Nala counts what survives of each heirloom class: how many were built that we know of, how many are
still documented, how many have been lost, and how many have gone quiet.</p>"#);
    let eds = sqlx::query("SELECT edition_year, as_of::text, coalesce(headline, '') FROM gold.fleet_edition WHERE status = 'published' ORDER BY edition_year DESC")
        .fetch_all(&mut *conn).await?;
    if eds.is_empty() {
        h += r#"<p><b>The first edition, covering 2026, will be published in January 2027</b>, from the Coast Guard's December file.</p>"#;
    } else {
        h += "<h2>Editions</h2><ul>";
        for r in eds {
            let (y, asof, head): (i32, String, String) = (r.get(0), r.get(1), r.get(2));
            h += &format!(r#"<li><a href="/fleet/{y}"><b>{y} edition</b></a> <span class="muted">(as of {})</span>{}</li>"#,
                esc(&asof), if head.is_empty() { String::new() } else { format!(" — {}", esc(&head)) });
        }
        h += "</ul>";
    }
    Ok(h + FLEET_METHOD + "</article>")
}

/// /fleet/<year>: one frozen edition (None if it isn't published)
pub async fn fleet_edition(conn: &mut PgConnection, year: i32) -> Result<Option<String>> {
    let Some(e) = sqlx::query("SELECT as_of::text, coalesce(uscg_snapshot, ''), coalesce(canada_snapshot, ''), coalesce(headline, ''), coalesce(errata, '')
                               FROM gold.fleet_edition WHERE edition_year = $1 AND status = 'published'")
        .bind(year).fetch_optional(&mut *conn).await? else { return Ok(None) };
    let (asof, us, ca, head, errata): (String, String, String, String, String) = (e.get(0), e.get(1), e.get(2), e.get(3), e.get(4));
    let t = sqlx::query("SELECT coalesce(sum(hulls_on_file),0)::int8, coalesce(sum(documented_uscg),0)::int8, coalesce(sum(lost),0)::int8, count(*)
                         FROM gold.fleet_census WHERE edition_year = $1").bind(year).fetch_one(&mut *conn).await?;
    let (on_file, documented, lost, classes): (i64, i64, i64, i64) = (t.get(0), t.get(1), t.get(2), t.get(3));
    let mut h = format!(r##"<article class="report"><p class="kicker">State of the Fleet · {year} edition</p><h1>The classic fleet in {year}</h1>
<p class="lede">{}</p>
<div class="cards"><a class="card"><span class="big">{classes}</span>classes</a><a class="card"><span class="big">{on_file}</span>hulls on file</a>
<a class="card"><span class="big">{documented}</span>still documented (USCG)</a><a class="card"><span class="big">{lost}</span>documented losses</a></div>
<p class="muted">As of {}. Coast Guard file {} · Transport Canada register {}. <a href="#method">How these numbers are made</a>.</p>
<table><tr><th>Class</th><th>Built (years)</th><th>On file</th><th>Documented USCG</th><th>Canada</th><th>Seen in 10 yrs</th><th>Dormant</th><th>Lost</th><th>Unknown</th><th>Median age</th></tr>"##,
        if head.is_empty() { "Every class Nala follows: what survives, and what has gone quiet.".to_string() } else { esc(&head) },
        esc(&asof), if us.is_empty() { "—".into() } else { esc(&us) }, if ca.is_empty() { "—".into() } else { esc(&ca) });
    for r in sqlx::query("SELECT design_id::text, design, first_year, last_year, hulls_on_file, documented_uscg, registered_canada,
                                 active + stored, seen_recently_pct, dormant, lost, unknown, median_age
                          FROM gold.fleet_census WHERE edition_year = $1 ORDER BY hulls_on_file DESC, design").bind(year).fetch_all(&mut *conn).await? {
        let (id, name): (String, String) = (r.get(0), r.get(1));
        let (a, b): (Option<i32>, Option<i32>) = (r.get(2), r.get(3));
        let years = match (a, b) { (Some(a), Some(b)) if a != b => format!("{a}–{b}"), (Some(a), _) => a.to_string(), _ => "—".into() };
        let pct: Option<i32> = r.get(8);
        let age: Option<i32> = r.get(12);
        h += &format!(r#"<tr><td><a href="/class/{id}">{}</a></td><td>{years}</td><td>{}</td><td>{}</td><td>{}</td><td>{}{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td></tr>"#,
            esc(&name), r.get::<i32, _>(4), r.get::<i32, _>(5), r.get::<i32, _>(6), r.get::<i32, _>(7),
            pct.map(|p| format!(" <small class=\"muted\">({p}%)</small>")).unwrap_or_default(),
            r.get::<i32, _>(9), r.get::<i32, _>(10), r.get::<i32, _>(11), age.map(|a| a.to_string()).unwrap_or("—".into()));
    }
    h += "</table>";
    if !errata.is_empty() { h += &format!(r#"<h2>Errata</h2><p>{}</p>"#, esc(&errata)); }
    h += FLEET_METHOD;
    h += r#"<p><a href="/fleet">All editions</a> · <a href="/market">Class market reports</a></p></article>"#;
    Ok(Some(h))
}

/// the latest published market period, if any
async fn latest_period(conn: &mut PgConnection) -> Result<Option<(String, String)>> {
    Ok(sqlx::query_as("SELECT period, as_of::text FROM gold.market_period WHERE status = 'published' ORDER BY as_of DESC, period DESC LIMIT 1")
        .fetch_optional(&mut *conn).await?)
}

const MARKET_WHAT: &str = r#"<h2>What a full Class Market Report covers</h2><ul>
<li>Boats listed now, with low, median and high asking prices, in today's dollars too.</li>
<li>Asking prices by decade built, and what refits, repowers and new rigs do to them.</li>
<li>How long boats stay on the market, price cuts, and boats that left the market (likely sold).</li>
<li>Sold prices where a public source reports them, always marked apart from asking prices.</li>
<li>Comparable classes, and supply on the market against documented survivors.</li></ul>
<p class="muted">Every figure shows how many boats it rests on; nothing is averaged from fewer than five. Asking prices are not
valuations: a surveyor or appraiser values a particular boat.</p>"#;

/// /market: one teaser line per class from the latest published period
pub async fn market_index(conn: &mut PgConnection) -> Result<String> {
    let mut h = String::from(r#"<article class="report"><p class="kicker">Class Market Reports</p><h1>What these boats ask, and how fast they go</h1>
<p class="lede">For each heirloom class: the asking prices on the market, how long boats take to sell, and how that changes over time.</p>"#);
    match latest_period(conn).await? {
        None => h += "<p><b>The first market figures are being collected.</b> Weekly readings of the brokers' listings started in December 2026; the first period is published once enough history exists.</p>",
        Some((period, asof)) => {
            h += &format!(r#"<p class="muted">Period {} (as of {}).</p><table><tr><th>Class</th><th>Listed now</th><th>Median asking</th><th>Prices behind it</th><th>Left the market (12 mo)</th></tr>"#, esc(&period), esc(&asof));
            for r in sqlx::query("SELECT design_id::text, design, listed_now, median_ask::float8, n_asks, gone_last_year FROM gold.class_market
                                  WHERE period = $1 AND (listed_now > 0 OR gone_last_year > 0) ORDER BY listed_now DESC, design").bind(&period).fetch_all(&mut *conn).await? {
                let (id, name): (String, String) = (r.get(0), r.get(1));
                h += &format!(r#"<tr><td><a href="/market/{id}">{}</a></td><td>{}</td><td>{}</td><td>{}</td><td>{}</td></tr>"#,
                    esc(&name), r.get::<i32, _>(2), opt_usd(r.get(3)), r.get::<i32, _>(4), r.get::<i32, _>(5));
            }
            h += "</table>";
        }
    }
    Ok(h + MARKET_WHAT + "</article>")
}

/// /market/<class>: the free figures, and the full report (not on sale yet)
pub async fn market_class(conn: &mut PgConnection, design: &str) -> Result<Option<String>> {
    let Some(name) = sqlx::query_scalar::<_, String>("SELECT label FROM core.entity WHERE entity_id::text = $1 AND entity_type = 'design'")
        .bind(design).fetch_optional(&mut *conn).await? else { return Ok(None) };
    let mut h = format!(r#"<nav class="crumbs"><a href="/market">← All market reports</a> › <a href="/class/{d}">{n}</a></nav>
<article class="report"><p class="kicker">Class Market Report</p><h1>{n}</h1>"#, d = esc(design), n = esc(&name));
    let row = match latest_period(conn).await? {
        Some((p, _)) => sqlx::query("SELECT period, listed_now, n_asks, median_ask::float8, low_ask::float8, high_ask::float8, median_ask_today_usd::float8,
                                            gone_last_year, median_days_listed, with_price_cut FROM gold.class_market WHERE period = $1 AND design_id::text = $2")
            .bind(&p).bind(design).fetch_optional(&mut *conn).await?,
        None => None,
    };
    match row {
        None => h += "<p>No market figures for this class yet. They appear once its listings have been read for a full period.</p>",
        Some(r) => {
            let period: String = r.get(0);
            h += &format!(r#"<p class="muted">Period {}.</p><div class="cards"><a class="card"><span class="big">{}</span>listed now</a>
<a class="card"><span class="big">{}</span>median asking ({} prices)</a><a class="card"><span class="big">{}</span>left the market in 12 months</a></div>"#,
                esc(&period), r.get::<i32, _>(1), opt_usd(r.get(3)), r.get::<i32, _>(2), r.get::<i32, _>(7));
        }
    }
    let on_sale: bool = sqlx::query_scalar("SELECT coalesce((SELECT active AND stripe_price_id IS NOT NULL FROM member.product WHERE product = 'class_market_report'), false)")
        .fetch_one(&mut *conn).await?;
    h += MARKET_WHAT;
    h += if on_sale { r#"<p><b>The full report for this class is available.</b> (Purchase opens with member sign-in.)</p>"# }
         else { r#"<div class="buy"><p><b>Full Class Market Report: coming soon.</b> The free figures above stay free.</p></div>"# };
    Ok(Some(h + "</article>"))
}

/// Survivors + Market blocks for a Class Profile (empty until something is published)
pub async fn class_blocks(conn: &mut PgConnection, design: &str) -> Result<String> {
    let mut h = String::new();
    if let Some(r) = sqlx::query("SELECT c.edition_year, c.hulls_on_file, c.documented_uscg, c.registered_canada, c.active + c.stored, c.dormant, c.lost
                                  FROM gold.fleet_census c JOIN gold.fleet_edition e USING (edition_year)
                                  WHERE e.status = 'published' AND c.design_id::text = $1 ORDER BY c.edition_year DESC LIMIT 1")
        .bind(design).fetch_optional(&mut *conn).await? {
        let y: i32 = r.get(0);
        h += &format!(r#"<section class="report"><h2>Survivors</h2><p>{} hulls on file · <b>{}</b> still documented with the US Coast Guard ·
{} registered in Canada · {} seen in the last ten years · {} dormant · {} documented losses.
<a href="/fleet/{y}">State of the Fleet {y}</a></p></section>"#,
            r.get::<i32, _>(1), r.get::<i32, _>(2), r.get::<i32, _>(3), r.get::<i32, _>(4), r.get::<i32, _>(5), r.get::<i32, _>(6));
    }
    if let Some((p, _)) = latest_period(conn).await? {
        if let Some(r) = sqlx::query("SELECT listed_now, n_asks, median_ask::float8 FROM gold.class_market WHERE period = $1 AND design_id::text = $2")
            .bind(&p).bind(design).fetch_optional(&mut *conn).await? {
            h += &format!(r#"<section class="report"><h2>On the market</h2><p>{} listed now · median asking {} ({} prices). <a href="/market/{}">Class market report</a></p></section>"#,
                r.get::<i32, _>(0), opt_usd(r.get(2)), r.get::<i32, _>(1), esc(design));
        }
    }
    Ok(h)
}

/// extra sitemap URLs: the report sections and every published edition
pub async fn sitemap_urls(conn: &mut PgConnection, base: &str) -> Result<Vec<String>> {
    let mut v = vec![format!("{base}/fleet"), format!("{base}/market")];
    for y in sqlx::query_scalar::<_, i32>("SELECT edition_year FROM gold.fleet_edition WHERE status = 'published'").fetch_all(&mut *conn).await? {
        v.push(format!("{base}/fleet/{y}"));
    }
    Ok(v)
}

// ------------------------------------------------------------------ curator console ------------------------------------------------------------------

/// /reports in the console: today's numbers (what publishing would freeze) and the publish buttons
pub async fn console_page(conn: &mut PgConnection, msg: &str) -> Result<String> {
    let mut h = format!(r#"<h2>Reports</h2>{msg}<p class="muted">Publishing freezes the numbers: an edition or period can't be changed afterwards
(corrections go in errata). Nala publishes alone for now (BJ, Nov 30 2026).</p>"#);
    // State of the Fleet
    let eds: Vec<(i32, String)> = sqlx::query_as("SELECT edition_year, as_of::text FROM gold.fleet_edition WHERE status = 'published' ORDER BY 1 DESC")
        .fetch_all(&mut *conn).await?;
    h += &format!("<h3>State of the Fleet</h3><p>Published: {}</p>",
        if eds.is_empty() { "none yet".to_string() } else { eds.iter().map(|(y, a)| format!(r#"<a href="/fleet/{y}" target="_blank">{y}</a> ({})"#, esc(a))).collect::<Vec<_>>().join(", ") });
    h += r#"<form method="post" action="/reports/fleet" style="display:flex;gap:8px;flex-wrap:wrap">
<input name="year" type="number" min="2000" max="2100" placeholder="edition year, e.g. 2026" required>
<input name="headline" placeholder="headline (one or two sentences, optional)" style="min-width:420px">
<button class="ok" onclick="return confirm('Publish and freeze this edition?')">Publish edition</button></form>
<p class="muted">Preview: the census as it would be published today (largest classes first).</p>
<table><tr><th>Class</th><th>On file</th><th>Documented</th><th>Canada</th><th>Seen 10 yrs</th><th>Dormant</th><th>Lost</th><th>Unknown</th></tr>"#;
    for r in sqlx::query("SELECT design, hulls_on_file, documented_uscg, registered_canada, active + stored, dormant, lost, unknown
                          FROM gold.fleet_census_live() ORDER BY hulls_on_file DESC LIMIT 25").fetch_all(&mut *conn).await? {
        h += &format!("<tr><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td></tr>", esc(&r.get::<String, _>(0)),
            r.get::<i32, _>(1), r.get::<i32, _>(2), r.get::<i32, _>(3), r.get::<i32, _>(4), r.get::<i32, _>(5), r.get::<i32, _>(6), r.get::<i32, _>(7));
    }
    h += "</table>";
    // Market
    let seen: (i64, Option<String>, Option<String>) = sqlx::query_as("SELECT count(*), min(seen_on)::text, max(seen_on)::text FROM bronze.listing_seen")
        .fetch_one(&mut *conn).await?;
    h += &format!(r#"<h3>Class Market Reports</h3><p>Listing sightings on file: {} ({} to {}).</p>
<form method="post" action="/reports/market" style="display:flex;gap:8px"><input name="period" placeholder="period, e.g. 2026-Q4" pattern="[0-9]{{4}}-(Q[1-4]|H[12]|Y)" required>
<button class="ok" onclick="return confirm('Publish and freeze this market period?')">Publish period</button></form>
<table><tr><th>Class</th><th>Listed now</th><th>Median asking</th><th>Prices</th><th>Left (12 mo)</th><th>Median days listed</th><th>With price cut</th></tr>"#,
        seen.0, esc(&seen.1.unwrap_or("—".into())), esc(&seen.2.unwrap_or("—".into())));
    for r in sqlx::query("SELECT design, listed_now, median_ask::float8, n_asks, gone_last_year, median_days_listed, with_price_cut
                          FROM gold.class_market_live() ORDER BY listed_now DESC LIMIT 25").fetch_all(&mut *conn).await? {
        let days: Option<i32> = r.get(5);
        h += &format!("<tr><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td></tr>", esc(&r.get::<String, _>(0)),
            r.get::<i32, _>(1), opt_usd(r.get(2)), r.get::<i32, _>(3), r.get::<i32, _>(4), days.map(|d| d.to_string()).unwrap_or("—".into()), r.get::<i32, _>(6));
    }
    Ok(h + "</table>")
}

pub async fn publish_fleet(conn: &mut PgConnection, year: i32, headline: &str, by: &str) -> Result<i32> {
    let head = if headline.trim().is_empty() { None } else { Some(headline.trim().to_string()) };
    Ok(sqlx::query_scalar("SELECT core.publish_fleet_edition($1, $2, $3, false)").bind(year).bind(by).bind(head).fetch_one(&mut *conn).await?)
}
pub async fn publish_market(conn: &mut PgConnection, period: &str, by: &str) -> Result<i32> {
    Ok(sqlx::query_scalar("SELECT core.publish_market_period($1, $2, false)").bind(period.trim()).bind(by).fetch_one(&mut *conn).await?)
}

#[cfg(test)]
mod tests {
    #[test]
    fn money() {
        assert_eq!(super::usd(1234567.4), "$1,234,567");
        assert_eq!(super::usd(950.0), "$950");
        assert_eq!(super::usd(100000.0), "$100,000");
    }
}
