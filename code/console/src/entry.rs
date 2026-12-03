//! Add and correct by hand (BJ Dec 2): classes, hulls, designers and yards, one at a time, instead of a batch load.
//! Nothing is deleted: a correction retires the old fact (or link) and adds a new accepted one, stamped with the curator and the
//! source. Possible duplicates and odd values are flagged, not blocked. There is no owner field anywhere on purpose.
use std::collections::HashMap;

use anyhow::{Result, anyhow, bail, ensure};
use sqlx::{PgConnection, Row};

use crate::{curators::who, esc};

pub type Form = HashMap<String, String>;

const DESIGN: &[&str] = &["brand", "vessel_type", "design_number", "design_year", "hulls_built", "rig", "keel_type", "loa_ft", "lwl_ft", "beam_ft",
    "draft_max_ft", "draft_min_ft", "displacement_lb", "ballast_lb", "sail_area_sqft", "sail_area_displacement", "ballast_displacement", "displacement_length", "comfort_ratio", "capsize_screening", "hull_speed_kn", "pounds_per_inch",
    "hull_material", "power_style", "hull_form", "engine_count",
    "cruise_speed_kn", "max_speed_kn", "range_nm", "fuel_gal", "water_gal", "berths", "staterooms", "heads"];
const HULL: &[&str] = &["name", "year_built", "hin", "official_number", "hull_no", "mmsi", "call_sign", "home_port", "flag_state", "vessel_type", "rig", "keel_type",
    "loa_ft", "lwl_ft", "beam_ft", "draft_max_ft", "draft_min_ft", "displacement_lb", "ballast_lb", "sail_area_sqft", "sail_area_displacement", "ballast_displacement", "displacement_length", "comfort_ratio", "capsize_screening", "hull_speed_kn", "pounds_per_inch",
    "hull_material", "engine_count", "launched_on", "lost_on"];
const PARTY: &[&str] = &["party_kind", "location", "nationality", "website", "party_status", "founded_on", "closed_on", "born_on", "died_on"];

fn fields(kind: &str) -> &'static [&'static str] { match kind { "design" => DESIGN, "hull" => HULL, _ => PARTY } }
fn noun(kind: &str) -> &'static str { match kind { "design" => "class", "hull" => "hull", _ => "designer or yard" } }
fn title(attr: &str) -> String {
    match attr {
        "loa_ft" => "Length overall, ft".into(), "lwl_ft" => "Waterline, ft".into(), "beam_ft" => "Beam, ft".into(), "draft_max_ft" => "Draft, deepest, ft".into(),
        "draft_min_ft" => "Draft, board up or shoal, ft".into(), "hin" => "HIN".into(), "mmsi" => "MMSI".into(), "hull_no" => "Hull number".into(),
        "vessel_type" => "Sail, power or motorsailer".into(), "party_kind" => "Person or firm".into(), "hulls_built" => "Number built".into(),
        a if crate::report::SAIL_FIGURES.iter().any(|x| x.0 == a) => crate::report::SAIL_FIGURES.iter().filter(|x| x.0 == a).map(|x| x.1.to_string()
            + match a { "ballast_displacement" => ", percent", "hull_speed_kn" => ", knots", "pounds_per_inch" => ", lb" , _ => "" }).collect(),
        a => { let t = a.replace("_sqft", ", sq ft").replace("_lb", ", lb").replace("_kn", ", knots").replace("_nm", ", nm").replace("_gal", ", gal").replace('_', " ");
               let mut c = t.chars(); c.next().map(|f| f.to_uppercase().collect::<String>() + c.as_str()).unwrap_or_default() }
    }
}

/// "40.75", "40' 9\"", "40 ft 9 in", "19,000" -> a number
fn number(s: &str, feet: bool) -> Option<f64> {
    let t = s.trim().replace(',', "").replace(['′', '’'], "'").replace(['″', '”'], "\"").to_lowercase();
    if let Ok(v) = t.parse::<f64>() { return v.is_finite().then_some(v) }
    if !feet { return None }
    let t = t.replace("ft", "'").replace("in", "\"").replace("''", "\"");
    let (f, i) = t.split_once('\'')?;
    let f: f64 = f.trim().parse().ok()?;
    let i = i.trim().trim_end_matches('"').trim();
    let i: f64 = if i.is_empty() { 0.0 } else { i.parse().ok()? };
    (f >= 0.0 && (0.0..12.0).contains(&i)).then_some(((f + i / 12.0) * 100.0).round() / 100.0)
}

fn norm(s: &str) -> String { s.split_whitespace().collect::<Vec<_>>().join(" ") }

pub async fn home(conn: &mut PgConnection, msg: &str) -> Result<String> {
    let roles: Vec<String> = sqlx::query_scalar("SELECT role FROM ref.party_role ORDER BY 1").fetch_all(&mut *conn).await?;
    let ticks: String = roles.iter().map(|r| format!(r#"<label style="margin-right:12px"><input type="checkbox" name="role_{0}" value="1"> {1}</label>"#, esc(r), esc(&r.replace('_', " ")))).collect();
    Ok(format!(r##"<h2>Add or correct</h2>{msg}<div id="entry-err"></div><p class="hint">One at a time, straight into the live records, stamped with your name and dated. Nothing is ever deleted: a
correction keeps the old value on record.</p>
<div class="card-box"><h3 style="margin-top:0">Correct something on file</h3><form hx-get="/entry/find" hx-target="#found"><input name="q" size="40" placeholder="name, HIN, official number, class, yard…" required>
<button>Find</button></form><div id="found"></div></div>
<div class="card-box"><h3 style="margin-top:0">New designer or yard</h3><form hx-post="/entry/new/party" hx-target="#detail"><p><input name="label" size="40" placeholder="e.g. Hoek Design Naval Architects" required></p>
<p>{ticks}</p><p><input name="source" size="50" placeholder="source: a web link or a few words"> <button class="ok">Add</button></p></form></div>
<div class="card-box"><h3 style="margin-top:0">New class</h3><form hx-post="/entry/new/design" hx-target="#detail"><p><input name="label" size="40" placeholder="e.g. Nautor Swan 441" required>
<select name="vessel_type"><option>sail</option><option>power</option><option>motorsailer</option></select></p>
<p>Designer <input name="designer" list="parties" size="28"> Builder <input name="builder" list="parties" size="28"></p>
<p><input name="source" size="50" placeholder="source: a web link or a few words"> <button class="ok">Add</button></p></form></div>
<div class="card-box"><h3 style="margin-top:0">New hull</h3><form hx-post="/entry/new/hull" hx-target="#detail"><p><input name="label" size="24" placeholder="boat's name" required>
Class <input name="design" list="designs" size="30" required> Year <input name="year_built" size="6"></p>
<p>HIN <input name="hin" size="18"> Official number <input name="official_number" size="10"> Builder <input name="builder" list="parties" size="24"></p>
<p><input name="source" size="50" placeholder="source: a web link or a few words"> <button class="ok">Add</button></p></form>
<p class="hint">Boat facts only: no owner names or addresses.</p></div>{}"##, lists(conn).await?))
}

/// The names to pick from
async fn lists(conn: &mut PgConnection) -> Result<String> {
    let mut h = String::new();
    for (id, kind) in [("parties", "party"), ("designs", "design")] {
        let l: Vec<String> = sqlx::query_scalar("SELECT DISTINCT label FROM core.entity WHERE entity_type = $1 AND merged_into IS NULL ORDER BY 1").bind(kind).fetch_all(&mut *conn).await?;
        h += &format!(r#"<datalist id="{id}">{}</datalist>"#, l.iter().map(|x| format!(r#"<option value="{}">"#, esc(x))).collect::<String>());
    }
    Ok(h)
}

pub async fn find(conn: &mut PgConnection, q: &str) -> Result<String> {
    let q = norm(q);
    if q.len() < 2 { return Ok(r#"<p class="muted">Type at least two letters.</p>"#.into()) }
    let like = format!("%{}%", q.replace('\\', "\\\\").replace('%', "\\%").replace('_', "\\_"));
    let rows = sqlx::query("SELECT e.entity_id::text, e.entity_type, e.label FROM core.entity e
          WHERE e.entity_type IN ('hull','design','party') AND e.merged_into IS NULL AND (e.label ILIKE $1
             OR e.entity_id IN (SELECT c.entity_id FROM core.claim c WHERE c.attribute IN ('hin','official_number','mmsi','name') AND c.recorded_to IS NULL
                                 AND c.status <> 'rejected' AND c.value_text ILIKE $1))
          ORDER BY e.entity_type, length(e.label), e.label LIMIT 60").bind(&like).fetch_all(&mut *conn).await?;
    if rows.is_empty() { return Ok(r#"<p class="muted">Nothing on file by that name.</p>"#.into()) }
    Ok(format!("<table>{}</table>", rows.iter().map(|r| { let (id, k, l): (String, String, String) = (r.get(0), r.get(1), r.get(2));
        format!(r##"<tr><td><a href="/entry/edit/{id}" hx-get="/entry/edit/{id}" hx-target="#detail" hx-push-url="true">{}</a></td><td class="muted">{}</td></tr>"##, esc(&l), noun(&k)) }).collect::<String>()))
}

/// The source of a hand entry: an existing one with the same link or words, else a new one
async fn source(conn: &mut PgConnection, text: &str) -> Result<Option<i64>> {
    let t = norm(text);
    if t.is_empty() { return Ok(None) }
    let url = t.starts_with("https://") || t.starts_with("http://");
    if let Some(id) = sqlx::query_scalar::<_, i64>("SELECT source_id FROM bronze.source WHERE (CASE WHEN $2 THEN url = $1 ELSE url IS NULL AND title = $1 AND kind = 'curator' END) ORDER BY 1 LIMIT 1")
        .bind(&t).bind(url).fetch_optional(&mut *conn).await? { return Ok(Some(id)) }
    Ok(Some(sqlx::query_scalar("INSERT INTO bronze.source (kind, url, title, publisher, fetched_at) VALUES ('curator', $1, $2, $3, now()) RETURNING source_id")
        .bind(url.then_some(&t)).bind((!url).then_some(&t))
        .bind(if url { t.split('/').nth(2).map(|h| h.trim_start_matches("www.").to_string()) } else { None }).fetch_one(&mut *conn).await?))
}

async fn entity(conn: &mut PgConnection, id: &str) -> Result<(String, String)> {
    let r = sqlx::query("SELECT entity_type, label FROM core.entity WHERE entity_id::text = $1 AND merged_into IS NULL AND entity_type IN ('hull','design','party')")
        .bind(id).fetch_optional(&mut *conn).await?.ok_or_else(|| anyhow!("not on file (or merged into another)"))?;
    Ok((r.get(0), r.get(1)))
}

async fn by_label(conn: &mut PgConnection, kind: &str, label: &str) -> Result<String> {
    let ids: Vec<String> = sqlx::query_scalar("SELECT entity_id::text FROM core.entity WHERE entity_type = $1 AND lower(label) = lower($2) AND merged_into IS NULL")
        .bind(kind).bind(norm(label)).fetch_all(&mut *conn).await?;
    match ids.as_slice() {
        [one] => Ok(one.clone()),
        [] => bail!("no {} called \"{}\" on file: add it first, or pick it from the list", noun(kind), norm(label)),
        _ => bail!("more than one {} is called \"{}\"", noun(kind), norm(label)),
    }
}

/// One fact: retires what it replaces. Returns true when something changed.
async fn set(conn: &mut PgConnection, id: &str, kind: &str, attr: &str, text: &str, src: Option<i64>, reason: &str) -> Result<bool> {
    ensure!(fields(kind).contains(&attr) || (kind == "design" && matches!(attr, "design_name" | "design_era")), "{attr} cannot be set here");
    let text = norm(text);
    let (datatype, unit): (String, Option<String>) = sqlx::query_as("SELECT datatype, unit FROM core.attribute_def WHERE attribute = $1").bind(attr).fetch_one(&mut *conn).await?;
    let old = sqlx::query("SELECT claim_id, value_text, valid_period::text FROM core.claim WHERE entity_id = $1::uuid AND attribute = $2 AND status = 'accepted'
          AND recorded_to IS NULL AND (upper_inf(valid_period) OR valid_period @> current_date) ORDER BY recorded_from DESC")
        .bind(id).bind(attr).fetch_all(&mut *conn).await?;
    let value = if text.is_empty() { None } else { Some(match datatype.as_str() {
        "number" => { let v = number(&text, unit.as_deref() == Some("ft")).ok_or_else(|| anyhow!("{}: \"{text}\" is not a number", title(attr)))?;
                      ensure!(v >= 0.0, "{}: a number below zero", title(attr));
                      if v.fract() == 0.0 { serde_json::json!(v as i64) } else { serde_json::json!(v) } }
        "date" => { ensure!(text.len() == 10 && text.as_bytes()[4] == b'-' && text.as_bytes()[7] == b'-', "{}: write the date as 1974-06-30", title(attr)); serde_json::json!(text) }
        "text" => { match attr {
                "mmsi" => ensure!(text.len() == 9 && text.bytes().all(|b| b.is_ascii_digit()), "MMSI is nine digits"),
                "vessel_type" => ensure!(matches!(text.as_str(), "sail" | "power" | "motorsailer"), "sail, power or motorsailer"),
                "party_kind" => ensure!(matches!(text.as_str(), "person" | "firm"), "person or firm"),
                _ => {} }
            serde_json::json!(if matches!(attr, "hin") { text.to_uppercase() } else { text.clone() }) }
        d => bail!("{attr} ({d}) cannot be set here"),
    }) };
    if let (Some(v), [o]) = (&value, old.as_slice()) {
        let now: String = o.get(1);
        let same = v.as_str().map(|s| s == now).unwrap_or_else(|| matches!((v.as_f64(), now.parse::<f64>().ok()), (Some(a), Some(b)) if (a - b).abs() < 1e-9));
        if same { return Ok(false) }
    }
    if value.is_none() && old.is_empty() { return Ok(false) }
    for o in &old {
        sqlx::query("UPDATE core.claim SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = $2, decided_at = clock_timestamp(), decision_reason = $3 WHERE claim_id = $1")
            .bind(o.get::<i64, _>(0)).bind(who()).bind(format!("corrected by hand: {reason}")).execute(&mut *conn).await?;
    }
    let Some(v) = value else { return Ok(true) };
    let past: bool = sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM core.claim WHERE entity_id = $1::uuid AND attribute = $2 AND status = 'accepted' AND recorded_to IS NULL)")
        .bind(id).bind(attr).fetch_one(&mut *conn).await?;
    let period = old.first().map(|o| o.get::<String, _>(2));
    sqlx::query("INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
          VALUES ($1::uuid, $2, $3, coalesce($4::daterange, CASE WHEN $5 THEN daterange(current_date, NULL) ELSE daterange(NULL, NULL) END), $6, 'curator_observed', $7, 'curator', 'curator_observed',
                  'accepted', $7, clock_timestamp(), $8, clock_timestamp())")
        .bind(id).bind(attr).bind(&v).bind(period).bind(past).bind(src).bind(who()).bind(format!("entered by hand: {reason}")).execute(&mut *conn).await?;
    Ok(true)
}

async fn link(conn: &mut PgConnection, from: &str, to: &str, rel: &str, src: Option<i64>) -> Result<bool> {
    let have: bool = sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM core.relationship WHERE from_entity = $1::uuid AND to_entity = $2::uuid AND rel_type = $3 AND status = 'accepted' AND recorded_to IS NULL)")
        .bind(from).bind(to).bind(rel).fetch_one(&mut *conn).await?;
    if have { return Ok(false) }
    sqlx::query("INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason)
          VALUES ($1::uuid, $2::uuid, $3, $4, $5, 'curator', 'curator_observed', 'accepted', $5, clock_timestamp(), 'entered by hand')")
        .bind(from).bind(to).bind(rel).bind(src).bind(who()).execute(&mut *conn).await?;
    Ok(true)
}

async fn role(conn: &mut PgConnection, id: &str, role: &str, src: Option<i64>) -> Result<bool> {
    let have: bool = sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM core.claim WHERE entity_id = $1::uuid AND attribute = 'party_role' AND value_text = $2 AND status = 'accepted' AND recorded_to IS NULL)")
        .bind(id).bind(role).fetch_one(&mut *conn).await?;
    if have { return Ok(false) }
    sqlx::query("INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
          VALUES ($1::uuid, 'party_role', to_jsonb($2::text), $3, 'curator_observed', $4, 'curator', 'curator_observed', 'accepted', $4, clock_timestamp(), 'entered by hand', clock_timestamp())")
        .bind(id).bind(role).bind(src).bind(who()).execute(&mut *conn).await?;
    Ok(true)
}

/// The smallest boat we carry, by class name (BJ's 35 ft rule)
fn floor(label: &str) -> f64 {
    let l = label.to_lowercase();
    if ["morris", "shannon", "hinckley", "spirit"].iter().any(|n| l.contains(n)) { 0.0 }
    else if l.contains("cape dory") || l.contains("robinhood") { 25.0 } else if l.contains("alerion") { 29.0 } else { 35.0 }
}

/// Things worth a second look; never a refusal
async fn flags(conn: &mut PgConnection, id: &str, kind: &str, label: &str) -> Result<Vec<String>> {
    let mut v = Vec::new();
    let num = async |conn: &mut PgConnection, a: &str| -> Result<Option<f64>> {
        Ok(sqlx::query_scalar::<_, Option<f64>>("SELECT value_num::float8 FROM core.claim WHERE entity_id = $1::uuid AND attribute = $2 AND status = 'accepted' AND recorded_to IS NULL ORDER BY recorded_from DESC LIMIT 1")
            .bind(id).bind(a).fetch_optional(&mut *conn).await?.flatten()) };
    if kind == "design" {
        if let Some(l) = num(conn, "loa_ft").await? { if l < floor(label) { v.push(format!("{l} ft is under the size we carry ({} ft for this yard).", floor(label))) } }
    }
    if let (Some(a), Some(b)) = (num(conn, "loa_ft").await?, num(conn, "beam_ft").await?) { if b > a * 0.55 || b < a * 0.12 { v.push(format!("Beam {b} ft against length {a} ft looks odd.")) } }
    if let (Some(a), Some(b)) = (num(conn, "draft_max_ft").await?, num(conn, "draft_min_ft").await?) { if b > a { v.push("The board-up draft is more than the deepest draft.".into()) } }
    if let (Some(a), Some(b)) = (num(conn, "loa_ft").await?, num(conn, "lwl_ft").await?) { if b > a { v.push("The waterline is longer than the boat.".into()) } }
    if kind == "hull" {
        let designs: Vec<String> = sqlx::query_scalar("SELECT d.label FROM core.relationship r JOIN core.entity d ON d.entity_id = r.to_entity WHERE r.from_entity = $1::uuid AND r.rel_type = 'instance_of_design'
              AND r.status = 'accepted' AND r.recorded_to IS NULL").bind(id).fetch_all(&mut *conn).await?;
        if designs.len() > 1 { v.push(format!("She is in {} classes: {}. Remove the wrong one.", designs.len(), designs.join(", "))) }
        if let (Some(y), Some(d)) = (num(conn, "year_built").await?, designs.first()) {
            if !(1850.0..=2100.0).contains(&y) { v.push(format!("Year {y} looks wrong.")) }
            let modern = d.ends_with(" (2000 on)");
            if y >= 2000.0 && !modern { v.push(format!("Built {y}: 2000 on belongs in \"{d} (2000 on)\" if that class is split.")) }
            if y < 2000.0 && modern { v.push(format!("Built {y}: she belongs in the classic class, not \"{d}\".")) }
        }
        let twins: Vec<String> = sqlx::query_scalar("SELECT DISTINCT e.label FROM core.claim c JOIN core.claim m ON m.attribute = c.attribute AND m.entity_id = $1::uuid AND m.recorded_to IS NULL AND m.status = 'accepted'
                AND upper(regexp_replace(m.value_text, '[^A-Za-z0-9]', '', 'g')) = upper(regexp_replace(c.value_text, '[^A-Za-z0-9]', '', 'g'))
                JOIN core.entity e ON e.entity_id = c.entity_id AND e.merged_into IS NULL AND e.entity_type = 'hull' AND e.entity_id <> $1::uuid
              WHERE c.attribute IN ('hin','official_number','mmsi') AND c.recorded_to IS NULL AND c.status = 'accepted' LIMIT 5").bind(id).fetch_all(&mut *conn).await?;
        for t in twins { v.push(format!("Same HIN, official number or MMSI as {t}.")) }
    }
    Ok(v)
}

pub async fn create(conn: &mut PgConnection, kind: &str, f: &Form) -> Result<String> {
    ensure!(matches!(kind, "party" | "design" | "hull"), "cannot add that");
    let get = |k: &str| f.get(k).map(|s| norm(s)).unwrap_or_default();
    let label = get("label");
    ensure!(!label.is_empty() && label.len() <= 120, "give a name");
    let design = if kind == "hull" { Some(by_label(conn, "design", &get("design")).await?) } else { None };
    // links must exist before anything is written
    let designer = if get("designer").is_empty() { None } else { Some(by_label(conn, "party", &get("designer")).await?) };
    let builder = if get("builder").is_empty() { None } else { Some(by_label(conn, "party", &get("builder")).await?) };
    // possible duplicates: an exact name stops a class or yard; a near one asks
    let near: Vec<(String, String)> = if kind == "hull" {
        sqlx::query_as("SELECT DISTINCT e.entity_id::text, e.label FROM core.entity e JOIN core.claim c ON c.entity_id = e.entity_id AND c.recorded_to IS NULL AND c.status <> 'rejected'
              WHERE e.entity_type = 'hull' AND e.merged_into IS NULL AND (
                 (c.attribute = 'name' AND lower(c.value_text) = lower($1) AND EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = e.entity_id AND r.to_entity = $2::uuid AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'))
              OR (c.attribute = 'hin' AND $3 <> '' AND upper(regexp_replace(c.value_text, '[^A-Za-z0-9]', '', 'g')) = upper(regexp_replace($3, '[^A-Za-z0-9]', '', 'g')))
              OR (c.attribute = 'official_number' AND $4 <> '' AND c.value_text = $4)) LIMIT 8")
            .bind(&label).bind(&design).bind(get("hin")).bind(get("official_number")).fetch_all(&mut *conn).await?
    } else {
        let same: bool = sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = $1 AND merged_into IS NULL AND lower(label) = lower($2))").bind(kind).bind(&label).fetch_one(&mut *conn).await?;
        ensure!(!same, "\"{label}\" is already on file: find it above and correct it");
        sqlx::query_as("SELECT entity_id::text, label FROM core.entity WHERE entity_type = $1 AND merged_into IS NULL AND similarity(label, $2) > 0.55 ORDER BY similarity(label, $2) DESC LIMIT 8")
            .bind(kind).bind(&label).fetch_all(&mut *conn).await?
    };
    if !near.is_empty() && get("anyway") != "1" {
        let keep: String = f.iter().filter(|(k, _)| *k != "anyway").map(|(k, v)| format!(r#"<input type="hidden" name="{}" value="{}">"#, esc(k), esc(v))).collect();
        return Ok(format!(r##"<h2>Already on file?</h2><p>These look close to <b>{}</b>. If one is the same, open it and correct it.</p><ul>{}</ul>
<form hx-post="/entry/new/{kind}" hx-target="#detail">{keep}<input type="hidden" name="anyway" value="1"><button class="ok">None of these: add it</button>
<a href="/entry" hx-get="/entry" hx-target="#detail">Cancel</a></form>"##, esc(&label),
            near.iter().map(|(id, l)| format!(r##"<li><a href="/entry/edit/{id}" hx-get="/entry/edit/{id}" hx-target="#detail" hx-push-url="true">{}</a></li>"##, esc(l))).collect::<String>()));
    }
    let src = source(conn, &get("source")).await?;
    let full = match kind {
        "hull" => format!("{} ({} {}) [by hand]", label, get("design"), if get("year_built").is_empty() { "?".into() } else { get("year_built") }),
        _ => label.clone(),
    };
    let id: String = sqlx::query_scalar("INSERT INTO core.entity (entity_type, label, created_by) VALUES ($1, $2, $3) RETURNING entity_id::text").bind(kind).bind(&full).bind(who()).fetch_one(&mut *conn).await?;
    match kind {
        "party" => for (k, _) in f.iter().filter(|(k, v)| k.starts_with("role_") && *v == "1") { role(conn, &id, &k[5..], src).await?; },
        "design" => {
            set(conn, &id, kind, "design_name", &label, src, "new class").await?;
            set(conn, &id, kind, "vessel_type", &get("vessel_type"), src, "new class").await?;
            set(conn, &id, kind, "design_era", if label.ends_with("(2000 on)") { "modern" } else { "classic" }, src, "new class").await?;
            if let Some(p) = designer { link(conn, &p, &id, "designed", src).await?; }
            if let Some(p) = builder { link(conn, &id, &p, "built_by", src).await?; }
        }
        _ => {
            set(conn, &id, kind, "name", &label, src, "new hull").await?;
            for a in ["year_built", "hin", "official_number"] { set(conn, &id, kind, a, &get(a), src, "new hull").await?; }
            link(conn, &id, &design.expect("checked"), "instance_of_design", src).await?;
            if let Some(p) = builder { link(conn, &id, &p, "hull_built_by", src).await?; }
        }
    }
    edit(conn, &id, &format!(r#"<p class="ok-msg">Added {}. Fill in what you know.</p>"#, esc(&full))).await
}

/// What may be linked from an entity's page: (form name, title, rel, entity is the "from" side, kind at the other end)
fn rels(kind: &str) -> &'static [(&'static str, &'static str, &'static str, bool, &'static str)] {
    match kind {
        "design" => &[("designer", "Designer", "designed", false, "party"), ("builder", "Builder", "built_by", true, "party")],
        "hull" => &[("design", "Class", "instance_of_design", true, "design"), ("builder", "Builder", "hull_built_by", true, "party")],
        _ => &[("designed", "Designed (class)", "designed", true, "design"), ("built", "Builds (class)", "built_by", false, "design")],
    }
}

pub async fn edit(conn: &mut PgConnection, id: &str, msg: &str) -> Result<String> {
    let (kind, label) = entity(conn, id).await?;
    let mut h = format!(r##"<p><a href="/entry" hx-get="/entry" hx-target="#detail" hx-push-url="true">← Add or correct</a></p><h2>{} <small class="muted">{}</small></h2>{msg}<div id="entry-err"></div>"##, esc(&label), noun(&kind));
    for f in flags(conn, id, &kind, &label).await? { h += &format!(r#"<p class="warn">Check: {}</p>"#, esc(&f)); }
    h += &match kind.as_str() {
        "design" => format!(r#"<p><a href="/class/{id}" target="_blank">Class page</a></p>"#), "hull" => format!(r#"<p><a href="/report/{id}" target="_blank">Dossier</a></p>"#), _ => String::new() };
    // links
    h += r#"<div class="card-box"><h3 style="margin-top:0">Links</h3><table>"#;
    for (name, t, rel, from, other) in rels(&kind) {
        let (mine, theirs) = if *from { ("from_entity", "to_entity") } else { ("to_entity", "from_entity") };
        let rows = sqlx::query(sqlx::AssertSqlSafe(format!("SELECT r.rel_id, e.label, r.status FROM core.relationship r JOIN core.entity e ON e.entity_id = r.{theirs} AND e.entity_type = '{other}'
              WHERE r.{mine} = $1::uuid AND r.rel_type = '{rel}' AND r.recorded_to IS NULL AND r.status IN ('accepted','proposed') ORDER BY e.label LIMIT 200"))).bind(id).fetch_all(&mut *conn).await?;
        let now: String = rows.iter().map(|r| format!(r##"<div>{} {}<button class="no" hx-post="/entry/unlink/{id}/{}" hx-target="#detail" hx-confirm="Remove this link? It stays on record as removed.">Remove</button></div>"##,
            esc(&r.get::<String, _>(1)), if r.get::<String, _>(2) == "proposed" { r#"<small class="muted">to review</small> "# } else { "" }, r.get::<i64, _>(0))).collect();
        h += &format!(r##"<tr><th>{t}</th><td>{now}<form hx-post="/entry/link/{id}" hx-target="#detail"><input type="hidden" name="what" value="{name}"><input name="label" list="{}" size="30" required>
<input name="source" size="26" placeholder="source"> <button>Add</button></form></td></tr>"##, if *other == "party" { "parties" } else { "designs" });
    }
    h += "</table></div>";
    // facts
    let now: HashMap<String, (String, String)> = sqlx::query("SELECT DISTINCT ON (c.attribute) c.attribute, c.value_text, coalesce(s.publisher, s.title, c.asserted_by) FROM core.claim c LEFT JOIN bronze.source s ON s.source_id = c.source_id
          WHERE c.entity_id = $1::uuid AND c.status = 'accepted' AND c.recorded_to IS NULL AND (upper_inf(c.valid_period) OR c.valid_period @> current_date) ORDER BY c.attribute, c.recorded_from DESC")
        .bind(id).fetch_all(&mut *conn).await?.into_iter().map(|r| (r.get(0), (r.get(1), r.get(2)))).collect();
    h += &format!(r##"<form class="card-box" hx-post="/entry/save/{id}" hx-target="#detail"><h3 style="margin-top:0">Facts</h3><p class="hint">Change only what is wrong or missing. Feet may be 40.75 or 40' 9". Dates as
1974-06-30. Emptying a box takes the fact off the pages.</p><table><tr><th>{}</th><td><input name="label" size="44" value="{}"></td><td></td></tr>"##,
        if kind == "hull" { "Title on our lists" } else { "Name" }, esc(&label));
    for a in fields(&kind) {
        let (v, s) = now.get(*a).cloned().unwrap_or_default();
        h += &format!(r#"<tr><th>{}</th><td><input name="{a}" size="30" value="{}"><input type="hidden" name="was_{a}" value="{}"></td><td class="muted"><small>{}</small></td></tr>"#, title(a), esc(&v), esc(&v), esc(&s));
    }
    if kind == "party" {
        let mine: Vec<String> = sqlx::query_scalar("SELECT value_text FROM core.claim WHERE entity_id = $1::uuid AND attribute = 'party_role' AND status = 'accepted' AND recorded_to IS NULL").bind(id).fetch_all(&mut *conn).await?;
        let all: Vec<String> = sqlx::query_scalar("SELECT role FROM ref.party_role ORDER BY 1").fetch_all(&mut *conn).await?;
        h += &format!("<tr><th>Roles</th><td colspan=2>{}</td></tr>", all.iter().map(|r| if mine.contains(r) { format!("<b>✓ {}</b> &nbsp;", esc(&r.replace('_', " "))) }
            else { format!(r#"<label><input type="checkbox" name="role_{0}" value="1"> {1}</label> &nbsp;"#, esc(r), esc(&r.replace('_', " "))) }).collect::<String>());
    }
    h += r#"<tr><th>Source</th><td colspan=2><input name="source" size="50" placeholder="a web link, or a few words: owner told me, boat show 2026…"></td></tr></table><p><button class="ok">Save</button></p></form>"#;
    Ok(h + &lists(conn).await?)
}

pub async fn save(conn: &mut PgConnection, id: &str, f: &Form) -> Result<String> {
    let (kind, label) = entity(conn, id).await?;
    let get = |k: &str| f.get(k).map(|s| norm(s)).unwrap_or_default();
    let src = source(conn, &get("source")).await?;
    let reason = if get("source").is_empty() { "no source given".to_string() } else { get("source") };
    let mut n = 0;
    for a in fields(&kind) {
        // only what the curator changed on this page
        if let (Some(v), Some(was)) = (f.get(*a), f.get(&format!("was_{a}"))) { if norm(v) != norm(was) && set(conn, id, &kind, a, v, src, &reason).await? { n += 1; } }
    }
    if kind == "party" { for (k, _) in f.iter().filter(|(k, v)| k.starts_with("role_") && *v == "1") { if role(conn, id, &k[5..], src).await? { n += 1; } } }
    let new = get("label");
    if !new.is_empty() && new != label {
        ensure!(new.len() <= 160, "that name is too long");
        if kind != "hull" {
            let same: bool = sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = $1 AND merged_into IS NULL AND lower(label) = lower($2) AND entity_id <> $3::uuid)").bind(&kind).bind(&new).bind(id).fetch_one(&mut *conn).await?;
            ensure!(!same, "another {} is already called \"{new}\"", noun(&kind));
        }
        sqlx::query("UPDATE core.entity SET label = $2 WHERE entity_id = $1::uuid").bind(id).bind(&new).execute(&mut *conn).await?;
        if kind == "design" {
            set(conn, id, &kind, "design_name", &new, src, &reason).await?;
            // a class's "(2000 on)" twin carries the class's name
            sqlx::query("UPDATE core.entity SET label = $2 || ' (2000 on)' WHERE entity_type = 'design' AND merged_into IS NULL AND label = $1 || ' (2000 on)'").bind(&label).bind(&new).execute(&mut *conn).await?;
        }
        n += 1;
    }
    edit(conn, id, &format!(r#"<p class="ok-msg">{}</p>"#, match n { 0 => "Nothing changed.".into(), 1 => "Saved: 1 change.".into(), n => format!("Saved: {n} changes.") })).await
}

pub async fn add_link(conn: &mut PgConnection, id: &str, f: &Form) -> Result<String> {
    let (kind, _) = entity(conn, id).await?;
    let what = f.get("what").cloned().unwrap_or_default();
    let (_, _, rel, from, other) = rels(&kind).iter().find(|r| r.0 == what).ok_or_else(|| anyhow!("unknown link"))?;
    let to = by_label(conn, other, f.get("label").map(String::as_str).unwrap_or("")).await?;
    let src = source(conn, f.get("source").map(String::as_str).unwrap_or("")).await?;
    let done = if *from { link(conn, id, &to, rel, src).await? } else { link(conn, &to, id, rel, src).await? };
    edit(conn, id, if done { r#"<p class="ok-msg">Link added.</p>"# } else { r#"<p class="ok-msg">That link was already there.</p>"# }).await
}

pub async fn unlink(conn: &mut PgConnection, id: &str, rel_id: i64) -> Result<String> {
    let (kind, _) = entity(conn, id).await?;
    let allowed: Vec<String> = rels(&kind).iter().map(|r| r.2.to_string()).collect();
    let n = sqlx::query("UPDATE core.relationship SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = $3, decided_at = clock_timestamp(), decision_reason = 'removed by hand'
          WHERE rel_id = $1 AND (from_entity = $2::uuid OR to_entity = $2::uuid) AND rel_type = ANY($4) AND recorded_to IS NULL")
        .bind(rel_id).bind(id).bind(who()).bind(&allowed).execute(&mut *conn).await?.rows_affected();
    edit(conn, id, if n == 1 { r#"<p class="ok-msg">Link removed (kept on record).</p>"# } else { r#"<p class="warn">That link is already gone.</p>"# }).await
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn feet_and_numbers() {
        assert_eq!(number("40' 9\"", true), Some(40.75));
        assert_eq!(number("40 ft 9 in", true), Some(40.75));
        assert_eq!(number("40′", true), Some(40.0));
        assert_eq!(number("19,000", false), Some(19000.0));
        assert_eq!(number("40' 14\"", true), None);
        assert_eq!(number("about 40", true), None);
        assert_eq!(number("40' 9\"", false), None);
        assert_eq!(number("inf", false), None);
    }
    #[test]
    fn sizes() { assert_eq!(floor("Hinckley 29"), 0.0); assert_eq!(floor("Cape Dory 28"), 25.0); assert_eq!(floor("Hoek 60"), 35.0); }
}
