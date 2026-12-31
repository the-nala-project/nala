//! Permissions tab in the curator console (migration 98, BJ Dec 30 2026: "put it in the curator admin area"): who said yes
//! to what, in their words, with how and when. Rows are added, never deleted. A buyer of the site will ask for this list.

use crate::esc;
use anyhow::Result;
use sqlx::{PgConnection, Row};

#[derive(serde::Deserialize, Default)]
pub struct Form {
    #[serde(default)] pub given_on: String,
    #[serde(default)] pub who: String,
    #[serde(default)] pub subject: String,
    #[serde(default)] pub allowed: String,
    #[serde(default)] pub how: String,
    #[serde(default)] pub words: String,
    #[serde(default)] pub proof: String,
    #[serde(default)] pub status: String,
}

/// The list, newest first, with the form to add one at the top
pub async fn page(conn: &mut PgConnection, msg: &str) -> Result<String> {
    let have: bool = sqlx::query_scalar("SELECT to_regclass('ref.permission') IS NOT NULL").fetch_one(&mut *conn).await?;
    if !have { return Ok(r#"<h2>Permissions</h2><p class="err">Migration 98 is not applied yet.</p>"#.into()); }
    let rows = sqlx::query("SELECT to_char(given_on, 'Mon DD YYYY'), who, subject, allowed, how, words, proof, status
        FROM ref.permission ORDER BY given_on DESC, permission_id DESC").fetch_all(&mut *conn).await?;
    let given = rows.iter().filter(|r| r.get::<String, _>(7) == "given").count();
    let mut h = format!(r##"<h2>Permissions</h2><p class="muted">{given} given, {} asked. Who said yes to what, in their words. Add one whenever someone says yes, and keep the screenshot or email.</p>{msg}
<form hx-post="/permissions" hx-target="#detail" class="cards" style="display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:.4em;margin-bottom:1em">
<input name="given_on" type="date" required title="When they said it">
<input name="who" required placeholder="Who (Mr. / Mrs. / Miss + surname)">
<input name="subject" placeholder="Boat, class or builder">
<select name="status"><option value="given">Given</option><option value="asked">Asked, no yes yet</option></select>
<input name="allowed" required placeholder="What they allowed" style="grid-column:span 2">
<input name="how" placeholder="How it came (Messenger, email…)">
<input name="proof" placeholder="Where the screenshot is kept">
<textarea name="words" rows="2" placeholder="Their words, short" style="grid-column:span 3"></textarea>
<button class="ok">Add</button></form>"##, rows.len() - given);
    if rows.is_empty() { return Ok(h + "<p>None yet.</p>"); }
    h += "<table><tr><th>When</th><th>Who</th><th>About</th><th>Allowed</th><th>How</th><th>Their words</th><th>Kept at</th><th></th></tr>";
    for r in &rows {
        let c = |i: usize| esc(&r.get::<String, _>(i));
        let status: String = r.get(7);
        h += &format!(r#"<tr{}><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td style="white-space:pre-wrap">{}</td><td>{}</td><td>{}</td></tr>"#,
            if status == "given" { "" } else { r#" class="done""# }, c(0), c(1), c(2), c(3), c(4), c(5), c(6), if status == "given" { "given" } else { "asked" });
    }
    Ok(h + "</table>")
}

/// Add one row; Err(message) when something needed is missing
pub async fn add(conn: &mut PgConnection, f: &Form, by: &str) -> Result<std::result::Result<(), String>> {
    let t = |s: &str, n: usize| s.trim().chars().take(n).collect::<String>();
    let (who, allowed) = (t(&f.who, 200), t(&f.allowed, 500));
    if who.is_empty() || allowed.is_empty() { return Ok(Err("Who and what they allowed are both needed.".into())); }
    let day = f.given_on.trim();
    let ok = day.len() == 10 && day.chars().enumerate().all(|(i, c)| if i == 4 || i == 7 { c == '-' } else { c.is_ascii_digit() });
    if !ok { return Ok(Err("Give the date they said it.".into())); }
    let status = if f.status == "asked" { "asked" } else { "given" };
    sqlx::query("INSERT INTO ref.permission (given_on, who, subject, allowed, how, words, proof, status, entered_by) VALUES ($1::date, $2, $3, $4, $5, $6, $7, $8, $9)")
        .bind(day).bind(&who).bind(t(&f.subject, 200)).bind(&allowed).bind(t(&f.how, 200)).bind(t(&f.words, 2000)).bind(t(&f.proof, 300))
        .bind(status).bind(t(by, 100)).execute(&mut *conn).await?;
    Ok(Ok(()))
}
