//! Race history (migration 57): published race results matched to our hulls. Dossiers show accepted matches only;
//! BJ decides proposals on the console's Races tab. No skippers or crew (people) are ever loaded or shown.

use anyhow::Result;
use sqlx::{PgConnection, Row};

use crate::esc;

async fn have(conn: &mut PgConnection) -> Result<bool> {
    Ok(sqlx::query_scalar("SELECT to_regclass('gold.hull_race') IS NOT NULL").fetch_one(&mut *conn).await?)
}

fn place(div: Option<i32>, all: Option<i32>, division: &Option<String>, finished: bool) -> String {
    if !finished { return "retired".into() }
    let ord = |n: i32| format!("{n}{}", match (n % 10, n % 100) { (1, x) if x != 11 => "st", (2, x) if x != 12 => "nd", (3, x) if x != 13 => "rd", _ => "th" });
    match (div, all) {
        (Some(d), _) => format!("{} in {}", ord(d), division.as_deref().map(esc).unwrap_or_else(|| "class".into())),
        (None, Some(a)) => format!("{} overall", ord(a)),
        _ => "finished".into(),
    }
}

/// Her races (accepted), as a dossier section
pub async fn dossier_section(conn: &mut PgConnection, hull: &str) -> Result<String> {
    if !have(conn).await? { return Ok(String::new()) }
    let rows = sqlx::query("SELECT r.race, r.year, r.place_div, r.place_all, r.division, r.finished, r.source FROM gold.hull_race h
                              JOIN bronze.race_result r USING (result_id) WHERE h.hull_id = $1::uuid AND h.status = 'accepted' ORDER BY r.year")
        .bind(hull).fetch_all(&mut *conn).await?;
    if rows.is_empty() { return Ok(String::new()) }
    let mut h = String::from(r#"<section class="report"><h2>Her races</h2><table><tr><th>Year</th><th>Race</th><th>Result</th><th>Source</th></tr>"#);
    for r in rows {
        let (race, year, d, a, div, fin, src): (String, i32, Option<i32>, Option<i32>, Option<String>, bool, String) =
            (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4), r.get(5), r.get(6));
        h += &format!("<tr><td>{year}</td><td>{}</td><td>{}</td><td><small>{}</small></td></tr>", esc(&race), place(d, a, &div, fin), esc(&src));
    }
    Ok(h + "</table></section>")
}

/// One free line for the dossier preview: "Raced to Bermuda 1972, 1974"
pub async fn teaser(conn: &mut PgConnection, hull: &str) -> Result<String> {
    if !have(conn).await? { return Ok(String::new()) }
    let years: Vec<(String, i32)> = sqlx::query_as("SELECT r.race, r.year FROM gold.hull_race h JOIN bronze.race_result r USING (result_id)
                                                     WHERE h.hull_id = $1::uuid AND h.status = 'accepted' ORDER BY r.year").bind(hull).fetch_all(&mut *conn).await?;
    if years.is_empty() { return Ok(String::new()) }
    // "raced to Bermuda 2000, 2004; to Halifax 2015, 2017"
    let mut parts: Vec<String> = Vec::new();
    for (key, to) in [("Bermuda", "Bermuda"), ("Halifax", "Halifax")] {
        let ys: Vec<String> = years.iter().filter(|y| y.0.contains(key)).map(|y| y.1.to_string()).collect();
        if !ys.is_empty() { parts.push(format!("to {to} {}", ys.join(", "))) }
    }
    let other = years.iter().filter(|y| !y.0.contains("Bermuda") && !y.0.contains("Halifax")).count();
    if other > 0 { parts.push(format!("{other} other race{}", if other == 1 { "" } else { "s" })) }
    Ok(format!(r#"<p class="locked"><b>Race history:</b> raced {}. Places and divisions are in the dossier.</p>"#, parts.join("; ")))
}

/// The class line: how many of her class have raced
pub async fn class_line(conn: &mut PgConnection, design: &str) -> Result<String> {
    if !have(conn).await? { return Ok(String::new()) }
    let (boats, starts): (i64, i64) = sqlx::query_as("SELECT count(DISTINCT h.hull_id), count(*) FROM gold.hull_race h
          JOIN core.relationship r ON r.from_entity = h.hull_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
         WHERE r.to_entity = $1::uuid AND h.status = 'accepted'").bind(design).fetch_one(&mut *conn).await?;
    if boats == 0 { return Ok(String::new()) }
    Ok(format!(r#"<p><b>Racing pedigree</b> · {boats} of her class on file have raced offshore, {starts} starts on record (Newport Bermuda and Marblehead to Halifax race results).</p>"#))
}

/// Console: proposals to decide
pub async fn console_page(conn: &mut PgConnection) -> Result<String> {
    if !have(conn).await? { return Ok("<p>Run migration 57 first.</p>".into()) }
    let rows = sqlx::query("SELECT h.hull_id::text, r.result_id, e.label, r.race, r.year, r.yacht, coalesce(r.design, ''), coalesce(r.sail_no, ''), r.source
                              FROM gold.hull_race h JOIN bronze.race_result r USING (result_id) JOIN core.entity e ON e.entity_id = h.hull_id
                             WHERE h.status = 'proposed' ORDER BY r.year, r.yacht LIMIT 500").fetch_all(&mut *conn).await?;
    let (n, acc): (i64, i64) = sqlx::query_as("SELECT count(*), count(*) FILTER (WHERE status = 'accepted') FROM gold.hull_race").fetch_one(&mut *conn).await?;
    let mut h = format!(r#"<h2>Races</h2><p class="hint">{} proposed, {acc} accepted of {n} matches. A match is the same yacht name and a design that names her class.
Accept only when the year fits her build year and the design is right.</p><table><tr><th>Our hull</th><th>Race</th><th>As entered</th><th></th></tr>"#, rows.len());
    for r in rows {
        let (hull, rid, label, race, year, yacht, design, sail, src): (String, i64, String, String, i32, String, String, String, String) =
            (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4), r.get(5), r.get(6), r.get(7), r.get(8));
        h += &format!(r#"<tr id="race-{hull}-{rid}"><td><a href="/report/{hull}">{}</a></td><td>{} {year}</td><td>{} · {} · sail {}<small>{}</small></td>
<td class="act"><button class="ok" hx-post="/race/{hull}/{rid}/accepted" hx-target="closest tr" hx-swap="outerHTML">Accept</button>
<button class="no" hx-post="/race/{hull}/{rid}/rejected" hx-target="closest tr" hx-swap="outerHTML">Reject</button></td></tr>"#,
            esc(&label), esc(&race), esc(&yacht), esc(&design), esc(&sail), esc(&src));
    }
    Ok(h + "</table>")
}

pub async fn decide(conn: &mut PgConnection, hull: &str, result: i64, decision: &str) -> Result<String> {
    let d = if decision == "accepted" { "accepted" } else { "rejected" };
    sqlx::query("UPDATE gold.hull_race SET status = $3, decided_at = now() WHERE hull_id = $1::uuid AND result_id = $2").bind(hull).bind(result).bind(d).execute(&mut *conn).await?;
    Ok(format!(r#"<tr class="{d}"><td colspan="4">{d}</td></tr>"#))
}
