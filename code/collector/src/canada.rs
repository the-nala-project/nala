//! Transport Canada vessel register (Claude's file; decision 56).
//!
//! Source: "Canadian Register of Large Vessels", open.canada.ca, Open Government Licence - Canada (attribution).
//! BJ OK'd the download (Nov 26, 2026); the file is read from bronze_local/canada/.
//! The file has NO builder and NO owner columns. Builders are found by the HIN's first 3 letters
//! (manufacturer code), using ref.builder_mic codes BJ has CONFIRMED.
//!
//! `canada load`   keeps pleasure craft that are sail ('AUXILIARY' = sail with engine, or 'SAIL') or carry a code in
//!                 ref.builder_mic; lengths converted from metres to feet; year of build stored x100 is fixed.
//! `canada match`  finds Nala hulls in it (same HIN, or same name + year + builder code) and proposes
//!                 registration {CA-TC, number}, flag_state CA and home port.
//! `canada fleet`  every Canadian sailboat whose code is one of our builders and whose size fits one of that
//!                 builder's designs becomes a PROPOSED hull (same rules as the USCG fleet register).
//! All are dry runs unless `--commit`.

use crate::uscg::{PROFILE_CTE, connect, finish, norm};
use anyhow::{Context, Result, bail};
use calamine::{Data, Reader, open_workbook_auto};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use sqlx::postgres::PgConnection;
use sqlx::{QueryBuilder, Row};
use std::collections::BTreeMap;

const REGISTRY: &str = "CA-TC";
const DATASET: &str = "https://open.canada.ca/data/en/dataset/bf00b7f4-e370-46b7-94e4-0bdedc98531b";
const BY: &str = "extractor:canada-v1";
const FT_PER_M: f64 = 3.280_84;

struct Row23 {
    registry_id: String,
    vessel_name: Option<String>,
    hin: Option<String>,
    mic: Option<String>,
    hull_number: Option<String>,
    build_year: Option<i32>,
    port: Option<String>,
    descriptor: Option<String>,
    material: Option<String>,
    propulsion: Option<String>,
    length_ft: Option<f64>,
    breadth_ft: Option<f64>,
    gross_ton: Option<f64>,
}

fn cell(d: &Data) -> String {
    match d {
        Data::Empty => String::new(),
        Data::String(s) => s.trim().to_string(),
        Data::Float(f) => {
            if f.fract() == 0.0 { format!("{}", *f as i64) } else { f.to_string() }
        }
        Data::Int(i) => i.to_string(),
        other => other.to_string().trim().to_string(),
    }
}

/// "801441.0" -> "801441"
fn number_id(s: &str) -> String {
    s.trim().trim_end_matches(".0").to_string()
}

/// The file stores 1981 as 198100
fn year(s: &str) -> Option<i32> {
    let y: f64 = s.trim().parse().ok()?;
    let y = if y > 10_000.0 { y / 100.0 } else { y };
    Some(y.round() as i32).filter(|y| (1800..=2100).contains(y))
}

/// HIN -> manufacturer code (first 3 letters), when the HIN looks like one
fn mic(hin: &str) -> Option<String> {
    let h: String = hin.chars().filter(|c| c.is_ascii_alphanumeric()).collect::<String>().to_uppercase();
    (h.len() >= 8 && h[..3].chars().all(|c| c.is_ascii_alphabetic())).then(|| h[..3].to_string())
}

pub async fn load(file: &str, snapshot: Option<String>, replace: bool, commit: bool) -> Result<()> {
    let name = std::path::Path::new(file).file_name().and_then(|n| n.to_str()).unwrap_or(file).to_string();
    let bytes = std::fs::read(file).with_context(|| format!("reading {file}"))?;
    let sha = hex::encode(Sha256::digest(&bytes));
    let snapshot = snapshot.unwrap_or_else(|| {
        let modified: std::time::SystemTime = std::fs::metadata(file).and_then(|m| m.modified()).unwrap_or(std::time::SystemTime::now());
        let secs = modified.duration_since(std::time::UNIX_EPOCH).map(|d| d.as_secs()).unwrap_or(0) as i64;
        // days since epoch -> civil year-month (no extra crate)
        let days = secs.div_euclid(86_400);
        let (y, m) = civil(days);
        format!("{y:04}-{m:02}")
    });

    let mut wb = open_workbook_auto(file).context("opening the xlsx")?;
    let sheet = wb.sheet_names().first().cloned().context("no sheet in the workbook")?;
    let range = wb.worksheet_range(&sheet)?;
    let mut rows = range.rows();
    let header: Vec<String> = rows.next().context("empty sheet")?.iter().map(cell).collect();
    let col = |want: &str| header.iter().position(|h| norm(h) == norm(want));
    let need = |want: &str| col(want).with_context(|| format!("column '{want}' not found: the file layout changed"));
    let (c_on, c_name, c_hull, c_year, c_port, c_desc, c_mat, c_prop, c_len, c_br, c_gt) = (
        need("Official Number")?, need("Vessel Name")?, need("Hull Number")?, need("Year of Build")?,
        need("Port of Registry")?, need("Vessel Descriptor")?, need("Construction Material")?,
        need("Propulsion Type")?, need("Length")?, need("Breadth")?, need("Gross Tonnage")?,
    );

    let mut conn = connect().await?;
    let mut tx = sqlx::Connection::begin(&mut conn).await?;
    if sqlx::query("SELECT 1 FROM bronze.registry_snapshot WHERE registry = $1 AND snapshot = $2")
        .bind(REGISTRY).bind(&snapshot).fetch_optional(&mut *tx).await?.is_some()
    {
        if !replace {
            println!("{REGISTRY} {snapshot} is already loaded: nothing to do (use --replace to load it again)");
            return Ok(());
        }
        sqlx::query("DELETE FROM bronze.registry_vessel WHERE registry = $1 AND snapshot = $2").bind(REGISTRY).bind(&snapshot).execute(&mut *tx).await?;
        sqlx::query("DELETE FROM bronze.registry_snapshot WHERE registry = $1 AND snapshot = $2").bind(REGISTRY).bind(&snapshot).execute(&mut *tx).await?;
        println!("replacing {REGISTRY} {snapshot}");
    }
    let codes: Vec<String> = sqlx::query_scalar("SELECT mic FROM ref.builder_mic").fetch_all(&mut *tx).await?;

    let mut read = 0u32;
    let mut kept: Vec<Row23> = Vec::new();
    for r in rows {
        read += 1;
        let g = |i: usize| r.get(i).map(cell).filter(|s| !s.is_empty());
        let Some(id) = g(c_on).map(|s| number_id(&s)) else { continue };
        let descriptor = g(c_desc);
        if descriptor.as_deref() != Some("PLEASURE CRAFT") {
            continue;
        }
        let hin = g(c_hull);
        let code = hin.as_deref().and_then(mic);
        let propulsion = g(c_prop);
        let is_sail = matches!(propulsion.as_deref(), Some("AUXILIARY") | Some("SAIL"));
        let is_ours = code.as_ref().map(|c| codes.contains(c)).unwrap_or(false);
        if !(is_sail || is_ours) {
            continue;
        }
        let m = |i: usize| g(i).and_then(|s| s.parse::<f64>().ok()).map(|x| (x * FT_PER_M * 100.0).round() / 100.0);
        kept.push(Row23 {
            registry_id: id,
            vessel_name: g(c_name),
            mic: code,
            hull_number: hin.clone().filter(|h| mic(h).is_none()),
            hin: hin.filter(|h| mic(h).is_some()),
            build_year: g(c_year).as_deref().and_then(year),
            port: g(c_port),
            descriptor,
            material: g(c_mat),
            propulsion,
            length_ft: m(c_len),
            breadth_ft: m(c_br),
            gross_ton: g(c_gt).and_then(|s| s.parse().ok()),
        });
    }

    let existing = sqlx::query("SELECT source_id FROM bronze.source WHERE url = $1 AND content_hash = $2")
        .bind(DATASET).bind(&sha).fetch_optional(&mut *tx).await?;
    let source_id: i64 = match existing {
        Some(r) => r.get(0),
        None => sqlx::query(
            "INSERT INTO bronze.source (kind, url, title, publisher, fetched_at, content_hash, blob_path, policy_verdict, rights_note, tag)
             VALUES ('registry', $1, $2, 'Transport Canada', now(), $3, $4, 'GREEN_LICENSED',
                     'Open Government Licence - Canada: attribution required (Contains information licensed under the Open Government Licence - Canada)', $5)
             RETURNING source_id")
            .bind(DATASET).bind(format!("Canadian Register of Large Vessels {snapshot}")).bind(&sha)
            .bind(format!("bronze_local/canada/{name}")).bind(format!("CA-TC-{snapshot}"))
            .fetch_one(&mut *tx).await.context("recording the source row")?.get(0),
    };
    sqlx::query("INSERT INTO bronze.registry_snapshot (registry, snapshot, region, file_name, sha256, rows_read, rows_kept, source_id)
                 VALUES ($1, $2, 'Canada', $3, $4, $5, $6, $7)")
        .bind(REGISTRY).bind(&snapshot).bind(&name).bind(&sha).bind(read as i32).bind(kept.len() as i32).bind(source_id)
        .execute(&mut *tx).await?;
    for chunk in kept.chunks(500) {
        let mut q = QueryBuilder::new(
            "INSERT INTO bronze.registry_vessel (registry, snapshot, registry_id, vessel_name, hin, mic, hull_number, build_year,
               port, descriptor, material, propulsion, length_ft, breadth_ft, gross_ton) ");
        q.push_values(chunk, |mut b, v| {
            b.push_bind(REGISTRY).push_bind(&snapshot).push_bind(&v.registry_id).push_bind(&v.vessel_name)
                .push_bind(&v.hin).push_bind(&v.mic).push_bind(&v.hull_number).push_bind(v.build_year)
                .push_bind(&v.port).push_bind(&v.descriptor).push_bind(&v.material).push_bind(&v.propulsion)
                .push_bind(v.length_ft).push_unseparated("::numeric")
                .push_bind(v.breadth_ft).push_unseparated("::numeric")
                .push_bind(v.gross_ton).push_unseparated("::numeric");
        });
        q.push(" ON CONFLICT DO NOTHING");
        q.build().execute(&mut *tx).await?;
    }
    let sail = kept.iter().filter(|v| matches!(v.propulsion.as_deref(), Some("AUXILIARY") | Some("SAIL"))).count();
    let ours = kept.iter().filter(|v| v.mic.as_ref().map(|c| codes.contains(c)).unwrap_or(false)).count();
    println!("{REGISTRY} {snapshot}: {read} vessels read, {} kept ({sail} sail, {ours} with one of our builder codes)", kept.len());
    finish(tx, commit).await
}

/// days since 1970-01-01 -> (year, month)
fn civil(days: i64) -> (i64, u32) {
    let z = days + 719_468;
    let era = z.div_euclid(146_097);
    let doe = z - era * 146_097;
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let m = if mp < 10 { mp + 3 } else { mp - 9 } as u32;
    (yoe + era * 400 + if m <= 2 { 1 } else { 0 }, m)
}

async fn newest(tx: &mut PgConnection) -> Result<(String, i64)> {
    let Some(r) = sqlx::query("SELECT snapshot, source_id FROM bronze.registry_snapshot WHERE registry = $1 ORDER BY snapshot DESC LIMIT 1")
        .bind(REGISTRY).fetch_optional(&mut *tx).await?
    else {
        bail!("no Canadian file loaded yet: run `canada load` first");
    };
    Ok((r.get(0), r.get(1)))
}

/// Facts a Canadian record gives a hull
fn facts(v: &sqlx::postgres::PgRow) -> Vec<(&'static str, Value, bool)> {
    let mut f = vec![
        ("registration", json!({"registry": REGISTRY, "number": v.get::<String, _>("registry_id")}), true),
        ("flag_state", json!("CA"), true),
    ];
    if let Some(p) = v.get::<Option<String>, _>("port") {
        f.push(("home_port", json!(format!("{p}, Canada")), true));
    }
    f
}

/// Propose claims in one batch. `valid` is a daterange literal.
async fn propose_all(tx: &mut PgConnection, cls: &[(String, &str, Value, String, String, String)], source_id: i64) -> Result<u64> {
    let mut n = 0;
    for chunk in cls.chunks(500) {
        let mut q = QueryBuilder::new(
            "INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis,
                                     asserted_by, asserted_kind, confidence, note) ");
        q.push_values(chunk, |mut b, (hull, attr, val, valid, loc, note)| {
            b.push_bind(hull).push_unseparated("::uuid").push_bind(*attr).push_bind(val)
                .push_bind(valid).push_unseparated("::daterange").push_bind(source_id).push_bind(loc)
                .push_bind("registry").push_bind("registry").push_bind(BY).push_bind("agent")
                .push_bind("single_source").push_bind(note);
        });
        n += q.build().execute(&mut *tx).await?.rows_affected();
    }
    Ok(n)
}

/// Find Nala hulls in the Canadian register: same HIN, or same name + year (+ our builder code when both have one)
pub async fn matcher(commit: bool) -> Result<()> {
    let mut conn = connect().await?;
    let mut tx = sqlx::Connection::begin(&mut conn).await?;
    let (snapshot, source_id) = newest(&mut tx).await?;
    let rows = sqlx::query(
        "WITH h AS (
           SELECT e.entity_id, e.label,
                  (SELECT c.value_text FROM core.claim c WHERE c.entity_id = e.entity_id AND c.attribute = 'name' AND c.status <> 'rejected' AND c.recorded_to IS NULL LIMIT 1) AS name,
                  (SELECT c.value_num::int FROM core.claim c WHERE c.entity_id = e.entity_id AND c.attribute = 'year_built' AND c.status <> 'rejected' AND c.recorded_to IS NULL LIMIT 1) AS year,
                  (SELECT upper(regexp_replace(c.value_text, '[^A-Za-z0-9]', '', 'g')) FROM core.claim c WHERE c.entity_id = e.entity_id AND c.attribute = 'hin' AND c.status <> 'rejected' AND c.recorded_to IS NULL LIMIT 1) AS hin
             FROM core.entity e WHERE e.entity_type = 'hull' AND e.merged_into IS NULL)
         SELECT h.entity_id::text AS hull, h.label, v.registry_id, v.port, v.vessel_name, v.build_year,
                CASE WHEN h.hin IS NOT NULL AND h.hin = upper(regexp_replace(v.hin, '[^A-Za-z0-9]', '', 'g')) THEN 'same HIN'
                     ELSE 'same name + year' END AS how
           FROM h JOIN bronze.registry_vessel v ON v.registry = $1 AND v.snapshot = $2
            AND ((h.hin IS NOT NULL AND h.hin = upper(regexp_replace(v.hin, '[^A-Za-z0-9]', '', 'g')))
              OR (h.name IS NOT NULL AND h.year = v.build_year
                  AND regexp_replace(upper(h.name), '[^A-Z0-9]', '', 'g') = regexp_replace(upper(v.vessel_name), '[^A-Z0-9]', '', 'g')))
          WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = h.entity_id AND x.attribute = 'registration'
                               AND x.value->>'registry' = $1 AND x.value->>'number' = v.registry_id AND x.status <> 'rejected')")
        .bind(REGISTRY).bind(&snapshot).fetch_all(&mut *tx).await?;
    // A hull with several same-name candidates is skipped (can't tell which)
    let mut per_hull: BTreeMap<String, Vec<&sqlx::postgres::PgRow>> = BTreeMap::new();
    for r in &rows {
        per_hull.entry(r.get("hull")).or_default().push(r);
    }
    let month = format!("[{snapshot}-01,)");
    let mut cls = Vec::new();
    for (hull, cands) in &per_hull {
        if cands.len() > 1 {
            println!("skipped   {}: {} Canadian vessels fit", cands[0].get::<String, _>("label"), cands.len());
            continue;
        }
        let v = cands[0];
        let how: String = v.get("how");
        let note = format!("Canada match ({how}), {REGISTRY} {snapshot}");
        for (attr, val, dated) in facts(v) {
            cls.push((hull.clone(), attr, val, if dated { month.clone() } else { "(,)".into() },
                      format!("{REGISTRY} O.N. {}", v.get::<String, _>("registry_id")), note.clone()));
        }
        println!("matched   {} -> Canada O.N. {} ({how}), port {}", v.get::<String, _>("label"),
                 v.get::<String, _>("registry_id"), v.get::<Option<String>, _>("port").unwrap_or_default());
    }
    let n = propose_all(&mut tx, &cls, source_id).await?;
    println!("{REGISTRY} {snapshot}: {} hulls matched, +{n} proposed claims", per_hull.values().filter(|c| c.len() == 1).count());
    finish(tx, commit).await
}

/// Fleet register for Canada: our builder (confirmed code) + size fits one of that builder's designs, sail to sail, power to power
pub async fn fleet(commit: bool) -> Result<()> {
    let mut conn = connect().await?;
    let mut tx = sqlx::Connection::begin(&mut conn).await?;
    let (snapshot, source_id) = newest(&mut tx).await?;
    let sql = format!(
        "{PROFILE_CTE}
         SELECT v.registry_id, v.vessel_name, v.build_year, v.hin, v.port, p.design::text AS design, p.label AS design_label,
                p.builder_id, (abs(v.length_ft - p.plen) + coalesce(abs(v.breadth_ft - p.pbeam), 0))::float8 AS dist
           FROM bronze.registry_vessel v
           JOIN ref.builder_mic bm ON bm.mic = v.mic AND bm.status = 'confirmed'
           JOIN profile p ON bm.builder = ANY (p.builders) AND p.plen IS NOT NULL
          WHERE v.registry = $2 AND v.snapshot = $3
            AND (p.vtype = 'power') = (coalesce(v.propulsion, '') NOT IN ('AUXILIARY', 'SAIL'))   -- migration 43
            AND NOT EXISTS (SELECT 1 FROM ref.power_exclusion pe WHERE upper(coalesce(v.vessel_name, '')) ~* ('\\m' || pe.name::text || '\\M')
                      AND NOT EXISTS (SELECT 1 FROM unnest(string_to_array(coalesce(pe.except_when, ''), ',')) w
                                       WHERE trim(w) <> '' AND upper(coalesce(v.vessel_name, '')) LIKE '%' || upper(trim(w)) || '%'))
            AND abs(v.length_ft - p.plen) <= 1.0 AND coalesce(v.build_year, 0) BETWEEN p.ymin AND p.ymax AND (p.pbeam IS NULL OR v.breadth_ft IS NULL OR abs(v.breadth_ft - p.pbeam) <= 0.6)
            AND NOT EXISTS (SELECT 1 FROM core.claim x JOIN core.entity e ON e.entity_id = x.entity_id AND e.merged_into IS NULL
                             WHERE x.status <> 'rejected' AND (
                                   (x.attribute = 'registration' AND x.value->>'registry' = $2 AND x.value->>'number' = v.registry_id)
                                OR (x.attribute = 'hin' AND v.hin IS NOT NULL
                                    AND upper(regexp_replace(x.value_text, '[^A-Za-z0-9]', '', 'g')) = upper(regexp_replace(v.hin, '[^A-Za-z0-9]', '', 'g')))))
          ORDER BY v.registry_id, dist");
    let rows = sqlx::query(sqlx::AssertSqlSafe(sql))
        .bind(sqlx::query_scalar::<_, String>("SELECT max(snapshot) FROM bronze.uscg_snapshot").fetch_one(&mut *tx).await?)
        .bind(REGISTRY).bind(&snapshot)
        .fetch_all(&mut *tx).await?;
    let mut by_vessel: BTreeMap<String, Vec<&sqlx::postgres::PgRow>> = BTreeMap::new();
    for r in &rows {
        // the same model twice is one candidate, not a choice (BJ Dec 2, BELLATRIX: "Valiant 40 or Valiant 40"); nearest comes first
        let cands = by_vessel.entry(r.get("registry_id")).or_default();
        if !cands.iter().any(|c| c.get::<String, _>("design") == r.get::<String, _>("design")) {
            cands.push(r);
        }
    }
    let ids: Vec<String> = sqlx::query_scalar("SELECT gen_random_uuid()::text FROM generate_series(1, $1)")
        .bind(by_vessel.len() as i32).fetch_all(&mut *tx).await?;
    let month = format!("[{snapshot}-01,)");
    let (mut ents, mut cls, mut rls) = (Vec::new(), Vec::new(), Vec::new());
    let mut per_design: BTreeMap<String, u32> = BTreeMap::new();
    let mut choose = 0;
    for ((on, cands), hull) in by_vessel.iter().zip(ids) {
        let v = cands[0];
        // nearest design wins when clearly closer; otherwise each is proposed
        let picked: Vec<&sqlx::postgres::PgRow> = match cands.as_slice() {
            [one] => vec![*one],
            [a, b, ..] if b.get::<f64, _>("dist") - a.get::<f64, _>("dist") >= 0.4 => vec![*a],
            all => { choose += 1; all.to_vec() }
        };
        let labels: Vec<String> = picked.iter().map(|p| p.get::<String, _>("design_label")).collect();
        for l in &labels {
            *per_design.entry(l.clone()).or_default() += 1;
        }
        let note = if picked.len() == 1 {
            format!("Canada fleet register: fits {} (builder code + size), {REGISTRY} {snapshot}", labels[0])
        } else {
            format!("Canada fleet register: fits {}: keep ONE design, reject the others", labels.join(" or "))
        };
        let name: Option<String> = v.get("vessel_name");
        let year: Option<i32> = v.get("build_year");
        let design_short = if picked.len() == 1 { labels[0].clone() } else { "design to choose".into() };
        ents.push((hull.clone(), format!("{} ({} {}) [Canada {on}]", name.clone().unwrap_or_else(|| "(no name)".into()),
                                         design_short, year.map(|y| y.to_string()).unwrap_or("?".into()))));
        let loc = format!("{REGISTRY} O.N. {on}");
        let mut f = facts(v);
        if let Some(n) = name { f.push(("name", json!(n), true)); }
        if let Some(y) = year { f.push(("year_built", json!(y), false)); }
        if let Some(h) = v.get::<Option<String>, _>("hin") { f.push(("hin", json!(h), false)); }
        for (attr, val, dated) in f {
            cls.push((hull.clone(), attr, val, if dated { month.clone() } else { "(,)".into() }, loc.clone(), note.clone()));
        }
        for p in &picked {
            rls.push((hull.clone(), p.get::<String, _>("design"), "instance_of_design", loc.clone(), note.clone()));
            if picked.len() == 1 {
                if let Some(b) = p.get::<Option<String>, _>("builder_id") {
                    rls.push((hull.clone(), b, "hull_built_by", loc.clone(), note.clone()));
                }
            }
        }
    }
    for chunk in ents.chunks(500) {
        let mut q = QueryBuilder::new("INSERT INTO core.entity (entity_id, entity_type, label, created_by) ");
        q.push_values(chunk, |mut b, (id, label): &(String, String)| {
            b.push_bind(id).push_unseparated("::uuid").push_bind("hull").push_bind(label).push_bind(BY);
        });
        q.build().execute(&mut *tx).await?;
    }
    let claims = propose_all(&mut tx, &cls, source_id).await?;
    for chunk in rls.chunks(500) {
        let mut q = QueryBuilder::new(
            "INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, note) ");
        q.push_values(chunk, |mut b, (from, to, rel, loc, note): &(String, String, &str, String, String)| {
            b.push_bind(from).push_unseparated("::uuid").push_bind(to).push_unseparated("::uuid").push_bind(*rel)
                .push_bind(source_id).push_bind(loc).push_bind(BY).push_bind("agent").push_bind("single_source").push_bind(note);
        });
        q.build().execute(&mut *tx).await?;
    }
    for (d, n) in &per_design {
        println!("{n:>4}  {d}");
    }
    println!("{REGISTRY} {snapshot}: +{} hulls ({choose} with a design to choose), +{claims} claims, +{} links", ents.len(), rls.len());
    finish(tx, commit).await
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn canada_values() {
        assert_eq!(year("198100"), Some(1981));
        assert_eq!(year("1981"), Some(1981));
        assert_eq!(number_id("801441.0"), "801441");
        assert_eq!(mic("HRH40123M80F").as_deref(), Some("HRH"));
        assert_eq!(mic("12345"), None);
        assert_eq!(civil(20_418), (2025, 11)); // 2025-11-26
    }
}
