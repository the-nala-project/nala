//! Admin > Schedules (migration 88): which scraper runs when, and how its runs went. Only ids and timing; a scraper itself is
//! code (code/scrapers.txt, infra/docker/scrape.sh). Times are shown and typed in Eastern time. Delete keeps the run history.

use anyhow::Result;
use sqlx::{PgConnection, Row};

use crate::esc;

const LIST: &str = include_str!("../../scrapers.txt");

pub struct Scraper { pub id: &'static str, pub name: &'static str, pub runner: &'static str, pub args: &'static str }

pub fn scrapers() -> Vec<Scraper> {
    LIST.lines().filter(|l| !l.starts_with('#')).filter_map(|l| {
        let mut p = l.splitn(4, '|');
        Some(Scraper { id: p.next()?, name: p.next()?, runner: p.next()?, args: p.next()? })
    }).collect()
}

fn name_of(id: &str) -> &str { scrapers().iter().find(|s| s.id == id).map(|s| s.name).unwrap_or(id) }

/// For the overview: scrapers whose latest finished run failed
pub async fn failing(pool: &sqlx::PgPool) -> i64 {
    sqlx::query_scalar("SELECT count(*) FROM ref.scrape_schedule s WHERE deleted_at IS NULL AND 'failed' = (SELECT status FROM bronze.scrape_run r
                         WHERE r.scraper = s.scraper AND r.status <> 'running' ORDER BY started_at DESC LIMIT 1)").fetch_one(pool).await.unwrap_or(0)
}

fn badge(status: &str) -> String {
    let (color, word) = match status { "ok" => ("#1b7a3d", "success"), "failed" => ("#b3261e", "FAILED"), s => ("#8a6100", s) };
    format!(r#"<b style="color:{color}">{word}</b>"#)
}

pub async fn page(conn: &mut PgConnection, msg: &str) -> Result<String> {
    let have: bool = sqlx::query_scalar("SELECT to_regclass('ref.scrape_schedule') IS NOT NULL").fetch_one(&mut *conn).await?;
    if !have { return Ok("<h2>Admin: schedules</h2><p>Not set up in this database yet (migration 88).</p>".into()) }
    let rows = sqlx::query("SELECT s.schedule_id, s.scraper, s.every_days, s.paused, s.run_now,
              to_char(s.next_run AT TIME ZONE 'America/New_York', 'Dy Mon FMDD, FMHH12:MI am'), to_char(s.next_run AT TIME ZONE 'America/New_York', 'YYYY-MM-DD\"T\"HH24:MI'),
              l.status, to_char(l.started_at AT TIME ZONE 'America/New_York', 'Mon FMDD, FMHH12:MI am'), l.message,
              (s.next_run < now() - interval '2 hours' AND NOT s.paused) AS late,
              to_char((SELECT max(finished_at) FROM bronze.scrape_run k WHERE k.scraper = s.scraper AND k.status = 'ok') AT TIME ZONE 'America/New_York', 'Mon FMDD')
         FROM ref.scrape_schedule s LEFT JOIN LATERAL (SELECT * FROM bronze.scrape_run r WHERE r.scraper = s.scraper ORDER BY started_at DESC LIMIT 1) l ON true
        WHERE s.deleted_at IS NULL ORDER BY s.scraper").fetch_all(&mut *conn).await?;
    let mut h = format!(r##"<h2>Admin: schedules</h2>{msg}<p class="hint">Times are Eastern. The runner looks every 30 minutes and runs one scraper at a time.
<a href="/admin" hx-get="/admin" hx-target="#detail">Look again</a></p>
<table><tr><th>Scraper</th><th>Last run</th><th>Next run</th><th>Schedule</th><th></th></tr>"##);
    let mut used: Vec<String> = Vec::new();
    for r in rows {
        let (id, sc, every, paused, now): (i64, String, i32, bool, bool) = (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4));
        let (next, iso): (String, String) = (r.get(5), r.get(6));
        let (st, at, m): (Option<String>, Option<String>, Option<String>) = (r.get(7), r.get(8), r.get(9));
        let (late, good): (bool, Option<String>) = (r.get(10), r.get(11));
        let last = match st {
            None => "<small>never run</small>".into(),
            Some(s) => format!("{} <small>{}<br>{}</small>{}", badge(&s), esc(at.as_deref().unwrap_or("")), esc(m.as_deref().unwrap_or("")),
                if s == "failed" { format!("<small>last success: {}</small>", good.as_deref().unwrap_or("never")) } else { String::new() }),
        };
        let nx = if now { "<b>as soon as the runner looks</b>".into() } else if paused { "<b>paused</b>".into() }
            else if late { format!(r#"{next} <b style="color:#b3261e">LATE</b>"#) } else { next };
        let act = |a: &str, label: &str, ask: &str| format!(
            r##"<button hx-post="/admin/schedule/{id}/{a}" hx-target="#detail"{}>{label}</button> "##, if ask.is_empty() { String::new() } else { format!(r#" hx-confirm="{ask}""#) });
        h += &format!(r##"<tr><td>{}<br><small><code>{}</code></small></td><td>{last}</td><td>{nx}</td>
<td><form hx-post="/admin/schedule/{id}/change" hx-target="#detail">every <input name="every" type="number" min="1" max="365" value="{every}" style="width:4.5em" required> days<br>
next <input name="next" type="datetime-local" value="{iso}" required> <button class="ok">Save</button></form></td><td>{}{}{}</td></tr>"##,
            esc(name_of(&sc)), esc(&sc), act("run", "Run now", ""), if paused { act("resume", "Resume", "") } else { act("pause", "Pause", "") },
            act("delete", "Delete", "Delete this schedule? Its run history stays, and you can add it again."));
        used.push(sc);
    }
    h += "</table>";
    let free: String = scrapers().iter().filter(|s| s.runner != "hand" && !used.iter().any(|u| u == s.id))
        .map(|s| format!(r#"<option value="{}">{} ({})</option>"#, s.id, esc(s.name), s.id)).collect();
    h += "<h3>Add a schedule</h3>";
    h += &if free.is_empty() { r#"<p class="muted">Every scraper we have is on the schedule. New ones show here once they are built.</p>"#.to_string() } else {
        format!(r##"<form hx-post="/admin/schedule/add" hx-target="#detail" class="card-box"><select name="scraper" required>{free}</select>
every <input name="every" type="number" min="1" max="365" value="7" style="width:4.5em" required> days, first run <input name="next" type="datetime-local" required> <button class="ok">Add</button></form>"##) };
    h += "<h3>Recent runs</h3><table><tr><th>Started</th><th>Scraper</th><th>Result</th><th>Took</th><th>What happened</th></tr>";
    let runs = sqlx::query("SELECT to_char(started_at AT TIME ZONE 'America/New_York', 'Mon FMDD, FMHH12:MI am'), scraper, status,
              CASE WHEN finished_at IS NOT NULL THEN ceil(extract(epoch FROM finished_at - started_at) / 60)::int END, message
         FROM bronze.scrape_run ORDER BY run_id DESC LIMIT 60").fetch_all(&mut *conn).await?;
    if runs.is_empty() { h += r#"<tr><td colspan="5">None yet.</td></tr>"# }
    for r in runs {
        let (at, sc, st, min, m): (String, String, String, Option<i32>, Option<String>) = (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4));
        h += &format!("<tr><td>{at}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td></tr>", esc(name_of(&sc)), badge(&st),
            min.map(|m| format!("{m} min")).unwrap_or_default(), esc(m.as_deref().unwrap_or("")));
    }
    h += "</table><h3>Cannot be scheduled</h3><ul>";
    for s in scrapers().iter().filter(|s| s.runner == "hand") { h += &format!("<li>{} <small><code>{}</code>: {}</small></li>", esc(s.name), s.id, esc(s.args)) }
    Ok(h + "</ul>")
}

#[derive(serde::Deserialize)]
pub struct Form { #[serde(default)] pub scraper: String, #[serde(default)] pub every: String, #[serde(default)] pub next: String }

fn err(m: &str) -> String { format!(r#"<p class="err">{m}</p>"#) }
fn ok(m: &str) -> String { format!(r#"<p class="ok-msg">{m}</p>"#) }

/// "2026-12-07T01:00" and 1-365, or nothing
fn timing(f: &Form) -> Option<(i32, String)> {
    let every: i32 = f.every.trim().parse().ok().filter(|n| (1..=365).contains(n))?;
    let t = f.next.trim();
    let shape = t.len() >= 16 && t.bytes().take(16).enumerate().all(|(i, b)| match i { 4 | 7 => b == b'-', 10 => b == b'T', 13 => b == b':', _ => b.is_ascii_digit() });
    shape.then(|| (every, t[..16].to_string()))
}

async fn real_time(conn: &mut PgConnection, t: &str) -> bool {
    sqlx::query_scalar("SELECT pg_input_is_valid($1, 'timestamp')").bind(t).fetch_one(conn).await.unwrap_or(false)
}

pub async fn add(conn: &mut PgConnection, f: &Form) -> Result<String> {
    if !scrapers().iter().any(|s| s.id == f.scraper && s.runner != "hand") { return Ok(err("No such scraper.")) }
    let Some((every, next)) = timing(f) else { return Ok(err("Give the days (1 to 365) and the first run.")) };
    if !real_time(conn, &next).await { return Ok(err("That is not a date and time.")) }
    let n = sqlx::query("INSERT INTO ref.scrape_schedule (scraper, every_days, next_run, changed_by) VALUES ($1, $2, $3::timestamp AT TIME ZONE 'America/New_York', $4)
                         ON CONFLICT (scraper) WHERE deleted_at IS NULL DO NOTHING")
        .bind(&f.scraper).bind(every).bind(&next).bind(crate::curators::who()).execute(conn).await?.rows_affected();
    Ok(if n == 1 { ok("Added.") } else { err("That scraper already has a schedule.") })
}

pub async fn act(conn: &mut PgConnection, id: i64, what: &str, f: &Form) -> Result<String> {
    let who = crate::curators::who();
    let set = match what {
        "run" => "run_now = true",
        "pause" => "paused = true, run_now = false",
        "resume" => "paused = false",
        "delete" => "deleted_at = now(), run_now = false",
        "change" => "every_days = $3, next_run = $4::timestamp AT TIME ZONE 'America/New_York'",
        _ => return Ok(err("No such action.")),
    };
    // only the fixed pieces above go into the text; everything typed is bound
    let sql = format!("UPDATE ref.scrape_schedule SET {set}, changed_by = $2, changed_at = now() WHERE schedule_id = $1 AND deleted_at IS NULL");
    let mut q = sqlx::query(sqlx::AssertSqlSafe(sql)).bind(id).bind(who);
    if what == "change" {
        let Some((every, next)) = timing(f) else { return Ok(err("Give the days (1 to 365) and the next run.")) };
        if !real_time(conn, &next).await { return Ok(err("That is not a date and time.")) }
        q = q.bind(every).bind(next);
    }
    if q.execute(conn).await?.rows_affected() == 0 { return Ok(err("That schedule is gone.")) }
    Ok(ok(match what { "run" => "It will run when the runner next looks (within 30 minutes).", "pause" => "Paused. A run already under way finishes.",
        "resume" => "Resumed.", "delete" => "Deleted. Its run history stays.", _ => "Saved." }))
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn list_is_sound() {
        let l = scrapers();
        assert!(l.iter().all(|s| ["broker", "ais", "hand"].contains(&s.runner) && (3..=40).contains(&s.id.len())));
        let mut ids: Vec<_> = l.iter().map(|s| s.id).collect(); ids.sort(); ids.dedup();
        assert_eq!(ids.len(), LIST.lines().filter(|x| !x.starts_with('#')).count());
    }
    #[test]
    fn timing_checks() {
        let f = |e: &str, n: &str| timing(&Form { scraper: String::new(), every: e.into(), next: n.into() });
        assert_eq!(f("3", "2026-12-07T01:00"), Some((3, "2026-12-07T01:00".into())));
        assert!(f("0", "2026-12-07T01:00").is_none() && f("3", "tomorrow").is_none() && f("x", "2026-12-07T01:00").is_none() && f("3", "2026-12-07T01:é").is_none());
    }
}
