//! Restoration cost and valuation estimate (RESTORATION_COST_MODEL.md, migration 56), in the paid Hull Dossier:
//! what it costs to bring her to a sailing classic, a sympathetic restoration or concours, as a range (never a quote),
//! beside what her class asks. Bottom-up from yard hours x regional rates + materials, scaled by length; a job's range is
//! replaced by anonymous owner observations once 5 or more exist for her class. Only verified figures show on live;
//! NALA_ESTIMATOR=1 (staging) shows BJ's draft starting assumptions too, marked as such.

use anyhow::Result;
use sqlx::{PgConnection, Row};

use crate::esc;

fn drafts() -> bool { std::env::var("NALA_ESTIMATOR").map(|v| v == "1").unwrap_or(false) }

const GRADES: [(&str, &str); 3] = [("sailing", "Sailing classic: safe and sound"), ("sympathetic", "Sympathetic restoration"), ("concours", "Concours")];

fn rank(g: &str) -> usize { GRADES.iter().position(|x| x.0 == g).unwrap_or(0) }

fn money(v: f64) -> String { if v >= 1_000_000.0 { format!("${:.2}M", v / 1e6) } else { format!("${}k", (v / 1000.0).round() as i64) } }

pub async fn section(conn: &mut PgConnection, hull: &str) -> Result<String> {
    let have: bool = sqlx::query_scalar("SELECT to_regclass('ref.restoration_job') IS NOT NULL").fetch_one(&mut *conn).await?;
    if !have { return Ok(String::new()) }
    let only = if drafts() { "" } else { " WHERE verified" };
    let jobs = sqlx::query(sqlx::AssertSqlSafe(format!("SELECT job, label, grade, hours_low::float8, hours_typ::float8, hours_high::float8, mat_low::float8, mat_typ::float8,
              mat_high::float8, size_exp::float8, verified FROM ref.restoration_job{only} ORDER BY hours_typ * 110 + mat_typ")))
        .fetch_all(&mut *conn).await?;
    let rate: (Option<f64>, Option<f64>) = sqlx::query_as(sqlx::AssertSqlSafe(format!("SELECT min(rate_low)::float8, max(rate_high)::float8 FROM ref.yard_labor_rate{only}")))
        .fetch_one(&mut *conn).await?;
    let mut h = String::from(r#"<section class="report"><h2>What she'll cost to put right</h2>"#);
    let (Some(rl), Some(rh)) = rate else {
        return Ok(h + r#"<p class="muted">The restoration estimate opens once our yard rates and job figures are verified against published sources.</p></section>"#);
    };
    if jobs.is_empty() { return Ok(h + r#"<p class="muted">The restoration estimate opens once our job figures are verified.</p></section>"#) }
    // her length: her own LOA, else her class's registered length
    let (loa, design): (Option<f64>, Option<String>) = sqlx::query_as(
        "SELECT coalesce((SELECT value_num::float8 FROM core.claim WHERE entity_id = $1::uuid AND attribute = 'loa_ft' AND recorded_to IS NULL AND status <> 'rejected' LIMIT 1),
                         (SELECT c.median_len::float8 FROM core.relationship r JOIN ref.design_cluster c ON c.design_id = r.to_entity
                           WHERE r.from_entity = $1::uuid AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
                             AND c.median_len IS NOT NULL ORDER BY c.boats DESC LIMIT 1)),
                (SELECT r.to_entity::text FROM core.relationship r WHERE r.from_entity = $1::uuid AND r.rel_type = 'instance_of_design'
                   AND r.recorded_to IS NULL AND r.status <> 'rejected' LIMIT 1)").bind(hull).fetch_one(&mut *conn).await?;
    let loa = loa.unwrap_or(40.0);
    let cells: Vec<(String, i64, f64, f64)> = match &design {
        Some(d) => sqlx::query_as("SELECT job, n, p25_today, p75_today FROM gold.restoration_cost_cell WHERE design_id = $1::uuid").bind(d).fetch_all(&mut *conn).await?,
        None => vec![],
    };
    let mid = (rl + rh) / 2.0;
    let mut totals = [(0.0f64, 0.0f64, 0.0f64); 3];
    let mut any_draft = false;
    let mut rows = String::new();
    for r in jobs {
        let (job, label, grade): (String, String, String) = (r.get(0), r.get(1), r.get(2));
        let v: Vec<f64> = (3..10).map(|i| r.get::<f64, _>(i)).collect();
        let verified: bool = r.get(10);
        any_draft |= !verified;
        let k = (loa / 40.0).powf(v[6]);
        let (mut lo, typ, mut hi) = ((v[0] * rl + v[3]) * k, (v[1] * mid + v[4]) * k, (v[2] * rh + v[5]) * k);
        let mut basis = if verified { "yard hours x rates".to_string() } else { "draft assumption".to_string() };
        if let Some(c) = cells.iter().find(|c| c.0 == job) { lo = c.2; hi = c.3; basis = format!("{} owner reports", c.1); }
        for g in rank(&grade)..3 { totals[g].0 += lo; totals[g].1 += typ; totals[g].2 += hi; }
        rows += &format!("<tr><td>{}</td><td>{}</td><td>{} to {}</td><td><small>{}</small></td></tr>", esc(&label),
            GRADES[rank(&grade)].1.split(':').next().unwrap_or(""), money(lo), money(hi), basis);
    }
    // what her class asks (today's dollars), and her own asking price if listed
    let ask: (i64, Option<f64>, Option<f64>, Option<f64>) = match &design {
        Some(d) => sqlx::query_as("WITH a AS (SELECT DISTINCT ON (p.hull_id) p.amount * (SELECT cpi_u FROM ref.cpi ORDER BY year DESC LIMIT 1) / NULLIF(c.cpi_u, 0) AS v
               FROM gold.price_point p JOIN core.relationship r ON r.from_entity = p.hull_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
               LEFT JOIN ref.cpi c ON c.year = p.year
              WHERE r.to_entity = $1::uuid AND p.currency = 'USD' AND p.status <> 'rejected' ORDER BY p.hull_id, p.seen_on DESC)
             SELECT count(*), percentile_cont(.25) WITHIN GROUP (ORDER BY v)::float8, percentile_cont(.75) WITHIN GROUP (ORDER BY v)::float8,
                    (SELECT p.amount::float8 FROM gold.price_point p WHERE p.hull_id = $2::uuid AND p.currency = 'USD' ORDER BY p.seen_on DESC LIMIT 1) FROM a")
            .bind(d).bind(hull).fetch_one(&mut *conn).await?,
        None => (0, None, None, None),
    };
    h += &format!(r#"<p class="muted">A range, never a quote: yard hours times regional yard rates (${rl:.0} to ${rh:.0} an hour) plus materials, scaled to her
{loa:.0} ft. Where five or more owners of her class have told us what a job cost, their range replaces ours. Have a surveyor scope the work.</p>"#);
    if any_draft { h += r#"<p class="warn"><b>Staging:</b> some figures are draft starting assumptions, not yet checked against published sources. They do not show on the live site.</p>"# }
    h += "<table><tr><th>Target</th><th>All jobs to that grade</th><th>Typical</th></tr>";
    for (i, g) in GRADES.iter().enumerate() {
        h += &format!("<tr><td>{}</td><td>{} to {}</td><td>{}</td></tr>", g.1, money(totals[i].0), money(totals[i].2), money(totals[i].1));
    }
    h += "</table>";
    let (n, p25, p75, mine) = ask;
    h += "<h3>Against what she's worth</h3><p>";
    if n >= 5 { h += &format!("Her class asks {} to {} in today's dollars (the middle half of {n} listings). ", money(p25.unwrap_or(0.0)), money(p75.unwrap_or(0.0))) }
    else { h += &format!("Too few listings of her class to say what it asks (n={n}). ") }
    if let Some(m) = mine {
        h += &format!("She was last asking {}: all-in to a sympathetic restoration about {} to {}.", money(m), money(m + totals[1].0), money(m + totals[1].2));
    }
    h += r#"</p><p class="muted"><small>Classic boats often cost more to restore than they gain in value; buyers who know that up front buy happily.
Spent money on a boat of this class? <a href="/costs/share">Tell us anonymously</a>: individual figures are never shown, only ranges from five or more.</small></p>"#;
    Ok(h + "<details><summary>By job</summary><table><tr><th>Job</th><th>From grade</th><th>Range</th><th>Basis</th></tr>" + &rows + "</table></details></section>")
}

/// /costs/share: an owner tells us what a job cost (signed in, anonymous in every page)
pub async fn share_form(conn: &mut PgConnection, msg: &str) -> Result<String> {
    let jobs: Vec<(String, String)> = sqlx::query_as("SELECT job, label FROM ref.restoration_job ORDER BY label").fetch_all(&mut *conn).await?;
    let opts: String = jobs.iter().map(|(j, l)| format!(r#"<option value="{j}">{}</option>"#, esc(l))).collect();
    Ok(format!(r#"<article class="report"><p class="kicker">Restoration costs</p><h1>What did the work cost?</h1>{msg}
<p>Nobody publishes restoration costs, so buyers fly blind. Tell us what one job cost on your boat. It is <b>never shown on its own</b>: only ranges built
from five or more owners of the same class, with no names and no boat. We never sell individual figures.</p>
<form method="post" action="/costs/share" class="buy">
<p><label>Class <input name="class" required placeholder="e.g. Hinckley Bermuda 40" size="30"></label></p>
<p><label>Job <select name="job">{opts}</select></label></p>
<p><label>Year done <input name="year" inputmode="numeric" size="5" required></label> <label>Region <input name="region" placeholder="e.g. Maine" size="14"></label></p>
<p><label>What it cost, all in (USD) <input name="amount" inputmode="numeric" size="10" required></label></p>
<button class="ok">Send anonymously</button></form></article>"#))
}

#[derive(serde::Deserialize)]
pub struct Share { #[serde(default)] pub class: String, #[serde(default)] pub job: String, #[serde(default)] pub year: String, #[serde(default)] pub region: String, #[serde(default)] pub amount: String }

/// Store one observation; Err(message) when the form is not right
pub async fn share_save(conn: &mut PgConnection, member: &str, f: &Share) -> Result<std::result::Result<(), &'static str>> {
    let year: i32 = match f.year.trim().parse() { Ok(y) if (1950..=2100).contains(&y) => y, _ => return Ok(Err("Please give the year the work was done.")) };
    let amount: f64 = match f.amount.chars().filter(|c| c.is_ascii_digit() || *c == '.').collect::<String>().parse() { Ok(a) if a > 0.0 && a < 5e6 => a, _ => return Ok(Err("Please give what it cost, in dollars.")) };
    let design: Option<String> = sqlx::query_scalar("SELECT design_id::text FROM gold.design_production WHERE lower(design) = lower(trim($1)) LIMIT 1").bind(&f.class).fetch_optional(&mut *conn).await?;
    let Some(design) = design else { return Ok(Err("We don't know that class name: use the name exactly as on its Class Profile.")) };
    let ok: bool = sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM ref.restoration_job WHERE job = $1)").bind(&f.job).fetch_one(&mut *conn).await?;
    if !ok { return Ok(Err("Please pick a job.")) }
    sqlx::query("INSERT INTO member.cost_observation (customer_id, design_id, job, year_done, region, amount) VALUES ($1::uuid, $2::uuid, $3, $4, NULLIF(left(trim($5), 40), ''), $6)")
        .bind(member).bind(design).bind(&f.job).bind(year).bind(&f.region).bind(amount).execute(&mut *conn).await?;
    Ok(Ok(()))
}
