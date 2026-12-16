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
    // "Newport Bermuda Race 2000, 2004; Marblehead to Halifax Ocean Race 2015, 2017"
    let mut order: Vec<String> = Vec::new();
    for y in &years { if !order.contains(&y.0) { order.push(y.0.clone()) } }
    let parts: Vec<String> = order.iter().map(|race| format!("{} {}", esc(race),
        years.iter().filter(|y| &y.0 == race).map(|y| y.1.to_string()).collect::<Vec<_>>().join(", "))).collect();
    Ok(format!(r#"<p class="locked"><b>Race history:</b> {}. Places and divisions are in the dossier.</p>"#, parts.join("; ")))
}

/// The public Ocean races page: each race's history, then our boats that sailed it (accepted results), linked to their reports
pub async fn public_page(conn: &mut PgConnection) -> Result<String> {
    let mut h = String::from(r#"<article class="report"><p class="kicker">Nala</p><h1>Ocean races</h1>
<p class="muted">The long races of the East Coast, and the yachts on this site that have sailed them, from published results. Not a complete record.</p>
<p><a href="/guide/racing-rules">Racing rules, and how they shaped the boats</a></p>
<p><a href="/guide/ten-metres">The 10 Metres: the ones still with us</a></p>"#);
    let on = have(conn).await?;
    for (race, history) in crate::editorial::ocean_races() {
        h += &format!("<h2>{}</h2>{history}", esc(&race));
        if !on { continue }
        let rows: Vec<(String, String, i32)> = sqlx::query_as("SELECT h.hull_id::text,
              coalesce((SELECT c.value_text FROM core.claim c WHERE c.entity_id = h.hull_id AND c.attribute = 'name' AND c.recorded_to IS NULL AND c.status <> 'rejected'
                         ORDER BY c.status = 'accepted' DESC LIMIT 1), e.label), x.year
             FROM gold.hull_race h JOIN bronze.race_result x USING (result_id) JOIN core.entity e ON e.entity_id = h.hull_id AND e.merged_into IS NULL
            WHERE h.status = 'accepted' AND x.race = $1 ORDER BY 2, 1, 3").bind(&race).fetch_all(&mut *conn).await?;
        let mut boats: Vec<(String, String, Vec<String>)> = Vec::new();
        for (id, name, year) in rows {
            match boats.iter_mut().find(|b| b.0 == id) { Some(b) => b.2.push(year.to_string()), None => boats.push((id, name, vec![year.to_string()])) }
        }
        boats.sort_by(|a, b| crate::order::boat_cmp(&a.1, &b.1));
        if boats.is_empty() { continue }
        h += r#"<table><tr><th>Yacht</th><th>Years</th></tr>"#;
        for (id, name, years) in boats { h += &format!(r#"<tr><td><a href="/report/{id}">{}</a></td><td>{}</td></tr>"#, esc(&name), years.join(", ")) }
        h += "</table>";
    }
    Ok(h + "</article>")
}

/// Has any boat of this class an accepted result?
pub async fn class_has(conn: &mut PgConnection, design: &str) -> Result<bool> {
    if !have(conn).await? { return Ok(false) }
    Ok(sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM gold.hull_race h JOIN core.relationship r ON r.from_entity = h.hull_id AND r.rel_type = 'instance_of_design'
          AND r.recorded_to IS NULL AND r.status <> 'rejected' WHERE r.to_entity = $1::uuid AND h.status = 'accepted')").bind(design).fetch_one(&mut *conn).await?)
}

/// The class's races: which boats, which races and years (free); places and divisions are in each boat's dossier
pub async fn class_line(conn: &mut PgConnection, design: &str) -> Result<String> {
    if !have(conn).await? { return Ok(String::new()) }
    let rows: Vec<(String, String, String, i32)> = sqlx::query_as("SELECT h.hull_id::text,
              coalesce((SELECT c.value_text FROM core.claim c WHERE c.entity_id = h.hull_id AND c.attribute = 'name' AND c.recorded_to IS NULL AND c.status <> 'rejected'
                         ORDER BY c.status = 'accepted' DESC LIMIT 1), e.label), x.race, x.year
         FROM gold.hull_race h JOIN bronze.race_result x USING (result_id) JOIN core.entity e ON e.entity_id = h.hull_id AND e.merged_into IS NULL
        WHERE h.status = 'accepted' AND EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = h.hull_id AND r.to_entity = $1::uuid
               AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected')
        ORDER BY 2, 1, 3, 4").bind(design).fetch_all(&mut *conn).await?;
    let mut rows = rows;   // boats A to Z, numbers by value (BJ Dec 9); grouping below needs each boat's rows together
    rows.sort_by(|a, b| crate::order::boat_cmp(&a.1, &b.1).then_with(|| a.0.cmp(&b.0)).then_with(|| crate::order::natural_cmp(&a.2, &b.2)).then(a.3.cmp(&b.3)));
    if rows.is_empty() { return Ok(String::new()) }
    let mut lines: Vec<(String, String, String, Vec<String>)> = Vec::new();
    for (id, name, race, year) in &rows {
        match lines.last_mut() { Some(l) if l.0 == *id && l.2 == *race => l.3.push(year.to_string()), _ => lines.push((id.clone(), name.clone(), race.clone(), vec![year.to_string()])) }
    }
    let boats = rows.iter().map(|r| &r.0).collect::<std::collections::BTreeSet<_>>().len();
    let body: String = lines.iter().map(|(id, name, race, years)| format!(r#"<tr><td><a href="/report/{id}">{}</a></td><td>{}</td><td>{}</td></tr>"#, esc(name), esc(race), years.join(", "))).collect();
    Ok(format!(r#"<section class="report"><h2>Racing</h2><p class="muted">{boats} boat{} of the class, {} start{} on record, from published results of East Coast ocean races and
regattas. Not a complete record. Places and divisions are in each boat's dossier. <a href="/ocean-races">The races</a>.</p><table><tr><th>Boat</th><th>Race</th><th>Years</th></tr>{body}</table></section>"#,
        if boats == 1 { "" } else { "s" }, rows.len(), if rows.len() == 1 { "" } else { "s" }))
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
    h += "</table>";
    let done = sqlx::query("SELECT h.hull_id::text, r.result_id, e.label, r.race, r.year, r.division, r.place_div, r.place_all, r.finished FROM gold.hull_race h
                              JOIN bronze.race_result r USING (result_id) JOIN core.entity e ON e.entity_id = h.hull_id WHERE h.status = 'accepted' ORDER BY e.label, r.year LIMIT 1000")
        .fetch_all(&mut *conn).await?;
    h += "<h3>Accepted</h3><table><tr><th>Our hull</th><th>Race</th><th>Result</th><th></th></tr>";
    for r in done {
        let (hull, rid, label, race, year): (String, i64, String, String, i32) = (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4));
        h += &format!(r#"<tr><td><a href="/report/{hull}">{}</a></td><td>{} {year}</td><td>{}</td><td class="act"><button hx-post="/race/{hull}/{rid}/proposed" hx-target="closest tr" hx-swap="outerHTML">Undo</button></td></tr>"#,
            esc(&label), esc(&race), place(r.get(6), r.get(7), &r.get(5), r.get(8)));
    }
    Ok(h + "</table>")
}

pub async fn decide(conn: &mut PgConnection, hull: &str, result: i64, decision: &str) -> Result<String> {
    let d = match decision { "accepted" => "accepted", "proposed" => "proposed", _ => "rejected" };
    if d == "accepted" {
        let other: Option<String> = sqlx::query_scalar("SELECT e.label FROM gold.hull_race h JOIN core.entity e ON e.entity_id = h.hull_id WHERE h.result_id = $2 AND h.status = 'accepted' AND h.hull_id <> $1::uuid")
            .bind(hull).bind(result).fetch_optional(&mut *conn).await?;
        if let Some(o) = other { return Ok(format!(r#"<tr><td colspan="4" class="warn">Not accepted: this result already belongs to {}. Undo that one first.</td></tr>"#, esc(&o))) }
    }
    sqlx::query("UPDATE gold.hull_race SET status = $3, decided_at = now() WHERE hull_id = $1::uuid AND result_id = $2").bind(hull).bind(result).bind(d).execute(&mut *conn).await?;
    Ok(format!(r#"<tr class="{d}"><td colspan="4">{}</td></tr>"#, if d == "proposed" { "back to review" } else { d }))
}
