//! State of the Fleet (business/STATE_OF_THE_FLEET.md): the free annual survivor report. /fleet shows the latest frozen
//! edition (gold.fleet_census) or, before the first one, a dated preview counted today (gold.fleet_census_live).
//! /fleet/<year> is one edition. Counts only: no owner names, no locations, no "missing boat" lists.
//! Silence never means lost (decision 66): only a documented total loss counts as lost.

use anyhow::Result;
use sqlx::{PgConnection, Row};

use crate::esc;

struct Row_ { id: String, yard: String, len: f64, design: String, kind: String, first: Option<i32>, last: Option<i32>, on_file: i32, us: i32, ca: i32, active: i32,
              stored: i32, dormant: i32, lost: i32, unknown: i32, age: Option<i32> }

const COLS: &str = "design_id::text, design, kind, first_year, last_year, on_file, documented_us, registered_ca, active, stored, dormant, lost, unknown, median_age";

async fn rows(conn: &mut PgConnection, edition: Option<i32>) -> Result<Vec<Row_>> {
    let q = match edition {
        Some(_) => format!("SELECT {COLS} FROM gold.fleet_census WHERE edition = $1 AND on_file > 0 ORDER BY kind DESC, on_file DESC, design"),
        None => format!("SELECT {COLS} FROM gold.fleet_census_live WHERE on_file > 0 AND $1::int IS NULL ORDER BY kind DESC, on_file DESC, design"),
    };
    Ok(sqlx::query(sqlx::AssertSqlSafe(q)).bind(edition).fetch_all(&mut *conn).await?.into_iter().map(|r| Row_ {
        id: r.get(0), yard: String::new(), len: 0.0,
        design: r.get(1), kind: r.get(2), first: r.get(3), last: r.get(4), on_file: r.get(5), us: r.get(6), ca: r.get(7), active: r.get(8),
        stored: r.get(9), dormant: r.get(10), lost: r.get(11), unknown: r.get(12), age: r.get(13) }).collect())
}

/// 100% only when it is every boat: 5,754 of 5,767 reads "over 99%"
fn pct(a: i32, b: i32) -> String { if b == 0 { "–".into() } else if a < b && 200 * a as i64 >= 199 * b as i64 { "over 99%".into() } else { format!("{}%", (100.0 * a as f64 / b as f64).round() as i64) } }

fn table(rows: &[Row_], kind: &str) -> String {
    let mut h = String::from(r#"<table class="facts fleet"><tr><th>Class</th><th>Built</th><th>On file</th><th>Documented (US)</th><th>Registered (Canada)</th>
<th>Active</th><th>Stored</th><th>Dormant</th><th>Lost</th><th>Unknown</th><th>Survival</th><th>Median age</th></tr>"#);
    let mut yard = "";
    for r in rows.iter().filter(|r| r.kind == kind) {
        if r.yard != yard { yard = &r.yard; h += &format!(r#"<tr class="yard"><th colspan="12">{}</th></tr>"#, esc(yard)); }
        let years = match (r.first, r.last) { (Some(a), Some(b)) if a != b => format!("{a}–{b}"), (Some(a), _) => a.to_string(), _ => String::new() };
        h += &format!(r#"<tr><td><a href="/class/{}">{}</a></td><td>{years}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td></tr>"#,
            crate::public::slug(&r.design), esc(&r.design), r.on_file, r.us, r.ca, r.active, r.stored, r.dormant, r.lost, r.unknown,
            pct(r.active + r.stored, r.on_file), r.age.map(|a| format!("{a} yrs")).unwrap_or_default());
    }
    h + "</table>"
}

const METHOD: &str = r#"<h2>How we count</h2><ul>
<li><b>On file</b>: hulls of the class we have identified (registers, builder rosters, listings). Not every boat built: some were never documented.</li>
<li><b>Documented (US)</b>: on the U.S. Coast Guard documentation file; <b>Registered (Canada)</b>: on the Transport Canada register.</li>
<li><b>Active</b>: heard from in the last ten years (a register renewal, a listing). <b>Stored</b>: last heard from in storage.
<b>Dormant</b>: last heard from more than ten years ago ("last heard from 2009"). <b>Unknown</b>: on file with no dated record yet.</li>
<li><b>Lost</b>: a documented total loss only. Silence never means lost: a boat no one has heard from may be in a barn, waiting.</li>
<li><b>Survival</b>: active plus stored, as a share of the hulls on file.</li>
<li>Counts only: no owner names, no locations, no lists of missing boats. Each edition is frozen when published; corrections appear as dated errata.</li></ul>"#;

/// Boats, heard from, and US documented in these classes, each boat counted once: a boat whose design is still to be chosen
/// is on file under two or three neighbouring classes, so adding up the table would count it two or three times.
async fn once(conn: &mut PgConnection, ids: &[String]) -> Result<(i64, i64, i64)> {
    Ok(sqlx::query_as(
        "SELECT count(*), count(*) FILTER (WHERE s.survival IN ('Active','Stored')),
                count(*) FILTER (WHERE EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = h.hull AND c.attribute = 'uscg_status'
                                                AND c.value_text = 'documented' AND c.recorded_to IS NULL AND c.status <> 'rejected'))
           FROM (SELECT DISTINCT r.from_entity AS hull FROM core.relationship r JOIN core.entity e ON e.entity_id = r.from_entity AND e.merged_into IS NULL
                  WHERE r.to_entity = ANY($1::uuid[]) AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
                    AND NOT EXISTS (SELECT 1 FROM core.claim a WHERE a.entity_id = r.from_entity AND a.attribute = 'admission_status'
                                     AND a.value_text = 'rejected' AND a.status = 'accepted' AND a.recorded_to IS NULL)) h
           LEFT JOIN gold.hull_survival s ON s.hull_id = h.hull").bind(ids).fetch_one(&mut *conn).await?)
}

/// One fleet's summary: sail and power are never added together (BJ Dec 12)
fn headline(rows: &[&Row_], word: &str, still: &str, (on, alive, us): (i64, i64, i64)) -> String {
    let classes = rows.len();
    let share = |r: &Row_| (r.active + r.stored) as f64 / r.on_file as f64;
    let top = rows.iter().filter(|r| r.on_file >= 20).max_by(|a, b| share(a).partial_cmp(&share(b)).unwrap().then(a.on_file.cmp(&b.on_file)));
    let oldest = rows.iter().filter(|r| r.on_file >= 10 && r.age.is_some()).max_by_key(|r| r.age.unwrap());
    let mut h = format!("<p class=\"lede\">We follow <b>{on}</b> {word} in <b>{classes}</b> classes. <b>{alive}</b> ({}) have been heard from in the last ten years; <b>{us}</b> are documented with the U.S. Coast Guard.",
        pct(alive as i32, on as i32));
    if let Some(t) = top { h += &format!(" Best survivor among the larger classes: the <b>{}</b>, {} of {} hulls on file still active.", esc(&t.design), t.active + t.stored, t.on_file) }
    if let Some(o) = oldest { h += &format!(" The <b>{}</b> fleet is the eldest, a median {} years old, and still {still}.", esc(&o.design), o.age.unwrap()) }
    h + "</p>"
}

/// /fleet and /fleet/<year>
pub async fn page(conn: &mut PgConnection, year: Option<i32>) -> Result<Option<String>> {
    let editions: Vec<(i32, String, Option<String>)> = sqlx::query_as("SELECT edition, sources, headline FROM gold.fleet_edition ORDER BY edition DESC")
        .fetch_all(&mut *conn).await?;
    let pick = match year { Some(y) => editions.iter().find(|e| e.0 == y).cloned(), None => editions.first().cloned() };
    if year.is_some() && pick.is_none() { return Ok(None) }
    let mut h = String::from(r#"<article class="report fleet-page"><p class="kicker">State of the Fleet</p>"#);
    let rows = match &pick {
        Some((y, sources, head)) => {
            h += &format!("<h1>The {y} edition</h1>");
            let r = rows(conn, Some(*y)).await?;
            if let Some(t) = head { h += &format!("<p class=\"lede\">{}</p>", esc(t)) }
            h += &format!("<p class=\"muted\"><small>Sources: {}. Frozen when published.</small></p>", esc(sources));
            r
        }
        None => {
            h += "<h1>Who's still sailing?</h1><p class=\"muted\">Our annual census of the pedigreed fleet: class by class, how many we know of, how many survive.
The first edition is published in January 2027. Below, a preview counted today; the numbers move until the edition is frozen.</p>";
            let r = rows(conn, None).await?;
            r
        }
    };
    h += r##"<p class="subcats"><a href="#sail">The sail fleet</a>, motor sailors included · <a href="#power">The power fleet</a>, trawlers included</p>"##;
    // the tables by yard, then class A to Z (BJ Dec 9)
    let mut rows = rows;
    let keys: Vec<(String, String)> = rows.iter().map(|r| (r.id.clone(), r.design.clone())).collect();
    let at = crate::public::yard_and_length(conn, &keys).await?;
    // two fleets: motor sailors go with sail, trawlers are already power (BJ Dec 12)
    for r in rows.iter_mut() { if r.kind == "motorsailer" { r.kind = "sail".into() } }
    for r in rows.iter_mut() { if let Some((y, l)) = at.get(&r.id) { r.yard = y.clone(); r.len = *l; } }
    rows.sort_by(|a, b| crate::public::listing_order((&a.yard, a.len, &a.design), (&b.yard, b.len, &b.design)));
    for (kind, title, word, still) in [("sail", "The sail fleet", "sailing yachts", "sailing"), ("power", "The power fleet", "power yachts", "running")] {
        let fleet: Vec<&Row_> = rows.iter().filter(|r| r.kind == kind).collect();
        if fleet.is_empty() { continue }
        let ids: Vec<String> = fleet.iter().map(|r| r.id.clone()).collect();
        // a frozen edition adds up its own table; only the preview may look at today's boats
        let n = if pick.is_none() { once(conn, &ids).await? } else {
            fleet.iter().fold((0, 0, 0), |a, r| (a.0 + r.on_file as i64, a.1 + (r.active + r.stored) as i64, a.2 + r.us as i64)) };
        h += &format!(r#"<h2 id="{kind}">{title}</h2>"#);
        h += &headline(&fleet, word, still, n);
        let listed: i64 = fleet.iter().map(|r| r.on_file as i64).sum();
        if listed > n.0 { h += &format!("<p class=\"muted\"><small>Some boats could be one of two or three neighbouring models, and we have not settled which. \
Each is shown under every class it could be, so the table adds up to {listed}; the total above counts each boat once.</small></p>"); }
        h += &table(&rows, kind);
    }
    if let Some((y, _, _)) = &pick {
        let errata: Vec<(String, String)> = sqlx::query_as("SELECT to_char(noted_on, 'FMMonth FMDD, YYYY'), text FROM gold.fleet_erratum WHERE edition = $1 ORDER BY noted_on")
            .bind(y).fetch_all(&mut *conn).await?;
        if !errata.is_empty() { h += "<h2>Errata</h2><ul>"; for (d, t) in errata { h += &format!("<li>{d}: {}</li>", esc(&t)) } h += "</ul>"; }
    }
    h += METHOD;
    if editions.len() > 1 || (pick.is_none() && !editions.is_empty()) {
        h += "<p>Editions: "; h += &editions.iter().map(|e| format!(r#"<a href="/fleet/{0}">{0}</a>"#, e.0)).collect::<Vec<_>>().join(" · "); h += "</p>";
    }
    Ok(Some(h + "<p class=\"muted\"><small>Free to read and to quote, with credit to the Pedigreed Yacht Guide.</small></p></article>"))
}

/// The "Survivors" block on a Class Profile
pub async fn class_block(conn: &mut PgConnection, design: &str) -> Result<String> {
    let ed: Option<i32> = sqlx::query_scalar("SELECT max(edition) FROM gold.fleet_edition").fetch_one(&mut *conn).await?;
    if ed.is_none() {
        // the live census counts every class (about a second); one class needs only its own hulls
        let (on, alive, dormant, lost): (i64, i64, i64, i64) = sqlx::query_as(
            "SELECT count(*), count(*) FILTER (WHERE s.survival IN ('Active','Stored')), count(*) FILTER (WHERE s.survival = 'Dormant'), count(*) FILTER (WHERE s.survival = 'Lost')
               FROM (SELECT DISTINCT r.from_entity AS hull FROM core.relationship r JOIN core.entity e ON e.entity_id = r.from_entity AND e.merged_into IS NULL
                      WHERE r.to_entity = $1::uuid AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
                        AND NOT EXISTS (SELECT 1 FROM core.claim a WHERE a.entity_id = r.from_entity AND a.attribute = 'admission_status'
                                         AND a.value_text = 'rejected' AND a.status = 'accepted' AND a.recorded_to IS NULL)) h
               LEFT JOIN gold.hull_survival s ON s.hull_id = h.hull").bind(design).fetch_one(&mut *conn).await?;
        if on == 0 { return Ok(String::new()) }
        return Ok(block(on, alive, dormant, lost, on - alive - dormant - lost, None));
    }
    let q = format!("SELECT on_file, active + stored, dormant, lost, unknown FROM {} WHERE design_id = $1::uuid{}",
        if ed.is_some() { "gold.fleet_census" } else { "gold.fleet_census_live" }, if ed.is_some() { " AND edition = $2" } else { " AND $2::int IS NULL" });
    let r = sqlx::query(sqlx::AssertSqlSafe(q)).bind(design).bind(ed).fetch_optional(&mut *conn).await?;
    let Some(r) = r else { return Ok(String::new()) };
    let (on, alive, dormant, lost, unknown): (i32, i32, i32, i32, i32) = (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4));
    Ok(block(on as i64, alive as i64, dormant as i64, lost as i64, unknown as i64, ed))
}

fn block(on: i64, alive: i64, dormant: i64, lost: i64, unknown: i64, ed: Option<i32>) -> String {
    format!(r#"<div class="buy"><p><b>Survivors</b> · {alive} of {on} hulls on file heard from in the last ten years; {dormant} dormant, {lost} documented lost,
{unknown} not yet traced. <a href="/fleet{}">State of the Fleet{}</a></p></div>"#,
        ed.map(|y| format!("/{y}")).unwrap_or_default(), ed.map(|y| format!(", {y} edition")).unwrap_or_else(|| ": preview".into()))
}
