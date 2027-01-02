//! Class Market Report (business/CLASS_MARKET_REPORT.md): what one class asks now, by build decade, over time, how fast
//! boats move, comparable classes and supply. Free teaser line on the Class Profile; the full report is product market_1,
//! bought for one class (purchase.hull_id holds the design's entity id; the return link ?cs= is the proof, like a dossier).
//! Honesty rules: every figure shows n; no median from fewer than 5 boats; asking prices only (never called sold);
//! not a valuation; no owner names. NALA_MARKET=1 (staging) opens every report without payment.

use anyhow::Result;
use sqlx::{PgConnection, Row};

use crate::esc;

pub const MIN_N: usize = 5;

pub fn enabled() -> bool { std::env::var("NALA_MARKET").map(|v| v == "1").unwrap_or(false) }

/// Latest asking price per listed hull of the class, with today's dollars (CPI-U)
const LISTED: &str = "WITH latest AS (
  SELECT DISTINCT ON (p.hull_id) p.hull_id, p.listing_id, p.amount::float8 AS amount, p.year, p.seen_on
    FROM gold.price_point p
    JOIN core.relationship r ON r.from_entity = p.hull_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
   WHERE r.to_entity = $1::uuid AND p.currency = 'USD' AND p.price_kind = 'ask' AND p.status <> 'rejected'
   ORDER BY p.hull_id, p.seen_on DESC)
SELECT l.hull_id::text, l.amount,
       l.amount * (SELECT cpi_u FROM ref.cpi ORDER BY year DESC LIMIT 1)::float8 / NULLIF((SELECT cpi_u FROM ref.cpi c WHERE c.year = l.year), 0)::float8 AS today,
       to_char(l.seen_on, 'Mon FMDD, YYYY'), (SELECT value_num::int FROM core.claim c WHERE c.entity_id = l.hull_id AND c.attribute = 'year_built' AND c.recorded_to IS NULL
                     AND c.status <> 'rejected' ORDER BY c.status = 'accepted' DESC LIMIT 1) AS built,
       coalesce((SELECT value_text FROM core.claim c WHERE c.entity_id = l.hull_id AND c.attribute = 'name' AND c.recorded_to IS NULL
                   AND c.status <> 'rejected' ORDER BY c.status = 'accepted' DESC LIMIT 1), 'Unnamed') AS name,
       (SELECT count(DISTINCT q.amount) FROM gold.price_point q WHERE q.listing_id = l.listing_id) AS prices,
       l.seen_on - (SELECT min(q.seen_on) FROM gold.price_point q WHERE q.listing_id = l.listing_id) AS days_listed,
       current_date - (SELECT min(q.seen_on) FROM gold.price_point q WHERE q.listing_id = l.listing_id) AS history_days,
       to_char((SELECT min(q.seen_on) FROM gold.price_point q WHERE q.listing_id = l.listing_id), 'FMMonth FMDD, YYYY') AS first_seen
  FROM latest l ORDER BY today";

struct Listed { hull: String, today: f64, seen: String, built: Option<i32>, name: String, prices: i64, days: Option<i32>, history: Option<i32>, first: Option<String> }

async fn listed(conn: &mut PgConnection, design: &str) -> Result<Vec<Listed>> {
    Ok(sqlx::query(LISTED).bind(design).fetch_all(&mut *conn).await?.into_iter().filter_map(|r| {
        let today: Option<f64> = r.get(2);
        today.map(|t| Listed { hull: r.get(0), today: t, seen: r.get(3), built: r.get(4), name: r.get(5), prices: r.get(6), days: r.get(7), history: r.get(8), first: r.get(9) })
    }).collect())
}

fn median(v: &mut [f64]) -> Option<f64> {
    if v.is_empty() { return None }
    v.sort_by(|a, b| a.partial_cmp(b).unwrap());
    let m = v.len() / 2;
    Some(if v.len() % 2 == 1 { v[m] } else { (v[m - 1] + v[m]) / 2.0 })
}

pub fn money(v: f64) -> String {
    if v >= 1_000_000.0 { format!("${:.2}M", v / 1_000_000.0) } else { format!("${}k", (v / 1000.0).round() as i64) }
}

/// "median $X (n=N)" or "too few to say (n=N)"
fn med(v: &mut Vec<f64>) -> String {
    let n = v.len();
    if n < MIN_N { return format!("too few to say (n={n})") }
    format!("median {} (n={n})", money(median(v).unwrap()))
}

/// The free line on a Class Profile
pub async fn teaser(conn: &mut PgConnection, design: &str, slug: &str) -> Result<String> {
    let l = listed(conn, design).await?;
    if l.is_empty() { return Ok(String::new()) }
    let mut v: Vec<f64> = l.iter().map(|x| x.today).collect();
    // no link until the report itself is open (it led to a "coming soon" page)
    let more = if enabled() { format!(r#" The full report: asking prices by build decade and over time, how fast they move, comparable classes and supply
against survivors. <a href="/market/{slug}">See the report</a>"#) } else { String::new() };
    Ok(format!(r#"<div class="buy"><p><b>Class market</b> · {} listed, asking {}.{more}</p></div>"#, l.len(), med(&mut v)))
}

async fn comparables(conn: &mut PgConnection, design: &str) -> Result<Vec<(String, i64, Option<f64>, i64)>> {
    let rows = sqlx::query("WITH me AS (
        SELECT g.design_id, g.first_year, g.last_year,
               (SELECT median_len FROM ref.design_cluster c WHERE c.design_id = g.design_id AND c.median_len IS NOT NULL ORDER BY c.boats DESC LIMIT 1)::float8 AS len
          FROM gold.design_production g WHERE g.design_id = $1::uuid)
      SELECT g.design, g.hulls_on_file,
             (SELECT median_ask_today_usd::float8 FROM gold.design_price_trend t WHERE t.design_id = g.design_id ORDER BY t.decade DESC LIMIT 1),
             (SELECT price_points FROM gold.design_price_trend t WHERE t.design_id = g.design_id ORDER BY t.decade DESC LIMIT 1)
        FROM gold.design_production g, me
       WHERE g.design_id <> me.design_id AND g.hulls_on_file >= 3
         AND abs((SELECT median_len FROM ref.design_cluster c WHERE c.design_id = g.design_id AND c.median_len IS NOT NULL ORDER BY c.boats DESC LIMIT 1)::float8 - me.len) <= 3
         AND g.first_year <= me.last_year + 5 AND g.last_year >= me.first_year - 5
         AND NOT EXISTS (SELECT 1 FROM core.claim v WHERE v.entity_id = g.design_id AND v.attribute = 'vessel_type' AND v.value_text IN ('power', 'motorsailer')
                          AND v.status = 'accepted' AND v.recorded_to IS NULL)
       ORDER BY g.hulls_on_file DESC LIMIT 3").bind(design).fetch_all(&mut *conn).await?;
    Ok(rows.into_iter().map(|r| (r.get(0), r.get(1), r.get(2), r.get::<Option<i64>, _>(3).unwrap_or(0))).collect())
}

/// The full report (paid, or staging)
pub async fn report(conn: &mut PgConnection, design: &str, label: &str, cs: Option<&str>) -> Result<String> {
    let l = listed(conn, design).await?;
    let pass = cs.map(|c| format!("?cs={}", esc(c))).unwrap_or_default();
    let mut h = format!(r#"<article class="report"><p class="kicker">Class Market Report</p><h1>{}</h1>
<p class="muted">Asking prices from the broker listings we read, in today's dollars (CPI-U). Asking is not sold. Every figure shows n, the number of
boats it rests on; under {MIN_N} boats we say "too few to say". Not a valuation of any boat: a surveyor or appraiser values a specific hull.</p>"#, esc(label));

    // 1 snapshot
    let mut all: Vec<f64> = l.iter().map(|x| x.today).collect();
    h += "<h2>On the market now</h2>";
    if l.is_empty() {
        h += "<p>No boats of this class in the listings we read right now.</p>";
    } else {
        let range = if l.len() > 1 { format!("; from {} to {}", money(l.first().unwrap().today), money(l.last().unwrap().today)) } else { String::new() };
        h += &format!("<p><b>{} listed</b>, asking {}{range}.</p>", l.len(), med(&mut all));
        h += r#"<table class="facts"><tr><th>Boat</th><th>Built</th><th>Asking (today's $)</th><th>Seen</th></tr>"#;
        let mut by_name: Vec<&Listed> = l.iter().collect();   // the table A to Z (BJ Dec 9); l stays cheapest first for the range
        by_name.sort_by(|a, b| crate::order::boat_cmp(&a.name, &b.name));
        for x in by_name {
            h += &format!(r#"<tr><td><a href="/dossier/{}">{}</a></td><td>{}</td><td>{}</td><td>{}</td></tr>"#, x.hull, esc(&x.name),
                x.built.map(|y| y.to_string()).unwrap_or_else(|| "?".into()), money(x.today), x.seen);
        }
        h += "</table>";
    }

    // 2 by build decade
    if !l.is_empty() {
        let mut by: std::collections::BTreeMap<i32, Vec<f64>> = Default::default();
        for x in &l { if let Some(b) = x.built { by.entry(b / 10 * 10).or_default().push(x.today) } }
        h += r#"<h2>By build decade</h2><table class="facts"><tr><th>Built</th><th>Asking</th></tr>"#;
        for (d, mut v) in by { h += &format!("<tr><td>{d}s</td><td>{}</td></tr>", med(&mut v)) }
        h += "</table>";
    }

    // 3 trend
    let t = sqlx::query("SELECT decade, price_points, median_ask_nominal::float8, median_ask_today_usd::float8 FROM gold.design_price_trend WHERE design_id = $1::uuid AND decade IS NOT NULL ORDER BY decade")
        .bind(design).fetch_all(&mut *conn).await?;
    h += r#"<h2>Asking prices over time</h2>"#;
    if t.is_empty() { h += "<p>No price history yet.</p>" } else {
        h += r#"<table class="facts"><tr><th>Listed in</th><th>n</th><th>Median then</th><th>In today's $</th></tr>"#;
        for r in t {
            let (d, n, a, b): (i32, i64, Option<f64>, Option<f64>) = (r.get(0), r.get(1), r.get(2), r.get(3));
            let (a, b) = if (n as usize) < MIN_N { ("too few".to_string(), "too few".to_string()) } else { (a.map(money).unwrap_or_default(), b.map(money).unwrap_or_default()) };
            h += &format!("<tr><td>{d}s</td><td>{n}</td><td>{a}</td><td>{b}</td></tr>");
        }
        h += "</table>";
    }

    // 4 movement
    h += "<h2>How fast they move</h2>";
    let cut = l.iter().filter(|x| x.prices > 1).count();
    let history = l.iter().filter_map(|x| x.history).max().unwrap_or(0);
    if history >= 60 {
        let mut days: Vec<f64> = l.iter().filter_map(|x| x.days.map(|d| d as f64)).collect();
        let d = if days.len() < MIN_N { format!("too few to say (n={})", days.len()) } else { format!("median {:.0} days (n={})", median(&mut days).unwrap(), days.len()) };
        h += &format!("<p>Days on market so far: {d}. Price changes seen on {cut} of {} listings.</p>", l.len());
    } else {
        let since = l.iter().filter(|x| x.history == Some(history)).find_map(|x| x.first.clone()).unwrap_or_else(|| "our first read".into());
        h += &format!(r#"<p class="muted">We began keeping listing history on {since}: days on market, price cuts and boats that leave the market
(likely sold) appear here as the weekly reads add up. Each new edition of this report gets better.</p>"#);
    }

    // 7 comparables
    let comps = comparables(conn, design).await?;
    if !comps.is_empty() {
        h += r#"<h2>Classes buyers weigh against her</h2><table class="facts"><tr><th>Class</th><th>Hulls on file</th><th>Asking</th></tr>"#;
        for (name, n, ask, pn) in comps {
            let a = match ask { Some(v) if (pn as usize) >= MIN_N => format!("median {} (n={pn})", money(v)), _ if pn == 0 => "no asking prices yet".to_string(), _ => format!("too few to say (n={pn})") };
            h += &format!(r#"<tr><td><a href="/class/{}">{}</a></td><td>{n}</td><td>{a}</td></tr>"#, crate::public::slug(&name), esc(&name));
        }
        h += "</table>";
    }

    // 8 supply
    let (on_file, active): (i64, i64) = sqlx::query_as(
        "SELECT count(*), count(*) FILTER (WHERE s.survival = 'Active') FROM core.relationship r LEFT JOIN gold.hull_survival s ON s.hull_id = r.from_entity
          WHERE r.to_entity = $1::uuid AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'")
        .bind(design).fetch_one(&mut *conn).await?;
    h += &format!("<h2>Supply</h2><p>{on_file} hulls on file, {active} with an active U.S. or Canadian documentation. {}</p>",
        if active > 0 && !l.is_empty() { format!("About 1 in {} of the documented survivors is for sale now.", (active as f64 / l.len() as f64).round().max(1.0) as i64) } else { String::new() });
    let edition: String = sqlx::query_scalar("SELECT to_char(current_date, 'FMMonth YYYY')").fetch_one(&mut *conn).await?;
    h += &format!(r#"<p class="muted"><small>Edition {edition}. Sources: broker listings read by Nala; CPI-U (U.S. BLS); USCG and Transport Canada vessel registers.
<a href="/class/{}{pass}">Back to the Class Profile</a></small></p></article>"#, crate::public::slug(label));
    Ok(h)
}

/// Before the product has a Stripe price
pub fn coming_soon(label: &str) -> String {
    format!(r#"<article class="report"><p class="kicker">Class Market Report</p><h1>{}</h1>
<p>What these boats ask now, by build decade and over time; how fast they move; the classes buyers weigh against her; and supply against the
documented survivors. Every figure with its n.</p><p class="muted"><b>Coming soon.</b> The free summary is on the Class Profile.</p></article>"#, esc(label))
}

/// The buy box for a class (one class, yours to keep)
pub fn buy_box(design: &str, label: &str) -> String {
    format!(r#"<article class="report"><p class="kicker">Class Market Report</p><h1>{}</h1>
<p>What these boats ask now, by build decade and over time; how fast they move; the classes buyers weigh against her; and supply against the
documented survivors. Every figure with its n. Asking prices only, never passed off as sold; not a valuation.</p>
<div class="buy"><form action="/buy/market_1" method="get"><input type="hidden" name="hull" value="{design}">
<p><b>Buy the Class Market Report</b> · this class, yours to keep. Payment is handled by Stripe; Nala never sees your card.</p>
<input name="email" type="email" placeholder="your email, for the receipt" required> <button class="ok">Continue to payment</button></form></div></article>"#, esc(label))
}
