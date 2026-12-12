//! US Coast Guard vessel data (Claude's file; decision 53).
//!
//! `uscg load`  reads the monthly "Merchant Vessels of the United States" TAB file that BJ downloaded BY HAND
//!              (the USCG site blocks scripts; we never fetch it). Keeps sail vessels and boats by builders Nala tracks.
//!              Keeps vessel particulars, hailing port and ORGANIZATION owners (LLC, trust, corporation). Person names and addresses are
//!              never read into memory past the split, never stored.
//! `uscg match` finds each Nala hull in the newest snapshot by name + build year (+ builder) and PROPOSES
//!              official_number / hin / hull_no / call_sign / home_port / owner_type claims. The curator decides.
//! Both are dry runs (rolled back) unless `--commit`.

use anyhow::{Context, Result, bail};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use sqlx::postgres::PgConnection;
use sqlx::{QueryBuilder, Row};
use std::collections::BTreeMap;

pub const MVUS_PAGE: &str = "https://www.dco.uscg.mil/Our-Organization/Assistant-Commandant-for-Prevention-Policy-CG-5P/Inspections-Compliance-CG-5PC-/Office-of-Investigations-Casualty-Analysis/Merchant-Vessels-of-the-United-States/";
const BY: &str = "extractor:uscg-v1";

/// Field order from the USCG Readme (Nov 2026), used when the file has no header row
const FIELDS: [&str; 75] = [
    "VesselID", "VesselName", "Call_Sign", "Official_Number", "IMO_Number", "Hull_Number", "HIN", "Service", "Flag",
    "Self_Propelled_Ind", "Gross_Ton", "Net_Ton", "Length", "Breadth", "Depth", "ITC_Gross_Ton", "ITC_Net_Ton",
    "ITC_Length", "ITC_Breadth", "ITC_Depth", "Dead_Weight_Ton", "Dead_Weight_Ton_Measure_Unit",
    "Measuring_Organization_Name", "Hailing_Port", "Hailing_Port_State", "Hailing_Port_Country",
    "Coastwise Unrestricted", "Limited Coastwise Bowaters Only", "Limited Coastwise Restricted MARAD Waiver",
    "Limited Coastwise Oil Spill Response Only", "Limited Coastwise Under Charter to Citizen",
    "Limited Coastwise Trade Fish Products Only", "Fishery", "Limited Fishery Only", "Recreation",
    "Limited Recreation Great Lakes Use Only", "Registry", "Limited Registry Cross Border Financing",
    "Limited Registry No Foreign Voyage by Sea", "Limited Registry Trade with Canada Only", "Great Lakes",
    "Builder", "Shipyard", "Build Year", "Vessel Complete Build City", "Vessel Complete Build State",
    "Vessel Complete Build Province", "Vessel Complete Build Country", "Vessel Hull Build City",
    "Vessel Hull Build State", "Vessel Hull Build Province", "Vessel Hull Build Country",
    "Party ID", "Organization Name", "Organization Type", "Person Name First", "Person Name Middle",
    "Person Name Last", "Person Name Suffix", "Address Line 1", "Address Line 2", "Address Line 3", "Address Line 4",
    "City", "State", "Province", "Country", "Postal Code", "Main HP Ahead", "Main HP Astern", "Propulsion Type",
    "Hull Material", "Hull Configuration", "Hull Shape", "COD Status",
];
/// The 15 trade endorsements (an "X" means the vessel holds it)
const ENDORSEMENTS: std::ops::Range<usize> = 26..41;

/// Fields we keep. Everything else (person names, addresses, party id) is never copied out of the raw line.
struct Vessel {
    vessel_id: String,
    official_number: Option<String>,
    vessel_name: Option<String>,
    call_sign: Option<String>,
    hull_number: Option<String>,
    hin: Option<String>,
    service: Option<String>,
    length: Option<String>,
    breadth: Option<String>,
    depth: Option<String>,
    gross_ton: Option<String>,
    builder: Option<String>,
    shipyard: Option<String>,
    build_year: Option<i32>,
    build_state: Option<String>,
    build_country: Option<String>,
    hailing_port: Option<String>,
    hailing_port_state: Option<String>,
    owner_org_name: Option<String>,
    owner_org_type: Option<String>,
    endorsements: Option<String>,
    propulsion_type: Option<String>,
    hull_shape: Option<String>,
    hull_material: Option<String>,
    cod_status: Option<String>,
}

/// "Hull_Number", "Hull Number", "HULLNUMBER" -> "hullnumber"
fn key(s: &str) -> String {
    s.chars().filter(|c| c.is_ascii_alphanumeric()).collect::<String>().to_lowercase()
}

/// Upper-case letters and digits only: "Deux Belles" and "DEUX-BELLES" are the same name
pub fn norm(s: &str) -> String {
    s.chars().filter(|c| c.is_ascii_alphanumeric()).collect::<String>().to_uppercase()
}

/// "vesdocNov26Rtab.txt" -> "2026-11"
fn snapshot_from_name(name: &str) -> Option<String> {
    const MONTHS: [&str; 12] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
    for (i, m) in MONTHS.iter().enumerate() {
        if let Some(pos) = name.find(m) {
            let yy = name.get(pos + 3..pos + 5)?;
            if yy.chars().all(|c| c.is_ascii_digit()) {
                return Some(format!("20{yy}-{:02}", i + 1));
            }
        }
    }
    None
}

pub(crate) async fn connect() -> Result<PgConnection> {
    let url = std::env::var("DATABASE_URL").context("DATABASE_URL not set: run through db/with_dev_db.sh")?;
    Ok(<PgConnection as sqlx::Connection>::connect(&url).await?)
}

/// Aliases of builders Nala tracks (confirmed), normalized, at least 4 characters
async fn tracked_builders(conn: &mut PgConnection) -> Result<Vec<String>> {
    let rows = sqlx::query(
        "SELECT alias FROM ref.name_alias WHERE kind = 'builder' AND status = 'confirmed'
         UNION SELECT unnest(canonical) FROM ref.name_alias WHERE kind = 'builder' AND status = 'confirmed'",
    )
    .fetch_all(&mut *conn)
    .await?;
    Ok(rows.iter().map(|r| norm(&r.get::<String, _>(0))).filter(|a| a.len() >= 4).collect())
}

pub async fn load(file: &str, snapshot: Option<String>, replace: bool, add: bool, commit: bool) -> Result<()> {
    let name = std::path::Path::new(file).file_name().and_then(|n| n.to_str()).unwrap_or(file).to_string();
    let Some(snapshot) = snapshot.or_else(|| snapshot_from_name(&name)) else {
        bail!("can't tell the month from '{name}': add --snapshot YYYY-MM");
    };
    if name.ends_with(".zip") {
        bail!("unzip it first (double-click the .zip in Finder), then point --file at the .txt inside");
    }
    let bytes = std::fs::read(file).with_context(|| format!("reading {file}"))?;
    let sha = hex::encode(Sha256::digest(&bytes));

    let mut conn = connect().await?;
    let mut tx = sqlx::Connection::begin(&mut conn).await?;
    let loaded = sqlx::query("SELECT 1 FROM bronze.uscg_snapshot WHERE snapshot = $1").bind(&snapshot).fetch_optional(&mut *tx).await?.is_some();
    // --add on a loaded month: keep every row, add the vessels missing from it (nothing is deleted)
    let existing_snapshot = loaded && add;
    if existing_snapshot {
        println!("snapshot {snapshot} is already loaded: adding only the vessels missing from it (nothing deleted)");
    } else if loaded && !replace {
        println!("snapshot {snapshot} is already loaded: nothing to do (--add for missing vessels, --replace to load it again)");
        return Ok(());
    } else if loaded {
        // Only the staging copy of THIS month is replaced; bronze.source and claims are untouched
        let gone = sqlx::query("DELETE FROM bronze.uscg_vessel WHERE snapshot = $1").bind(&snapshot).execute(&mut *tx).await?;
        sqlx::query("DELETE FROM bronze.uscg_snapshot WHERE snapshot = $1").bind(&snapshot).execute(&mut *tx).await?;
        println!("replacing snapshot {snapshot} ({} old rows removed)", gone.rows_affected());
    }
    let tracked = tracked_builders(&mut tx).await?;

    // The "Tab" file is really comma-separated with quotes (Nov 2026). Use tabs only if the first line has them.
    let first_line = bytes.split(|b| *b == b'\n').next().unwrap_or(&[]);
    let delim = if first_line.contains(&b'\t') { b'\t' } else { b',' };
    let mut rdr = csv::ReaderBuilder::new()
        .delimiter(delim)
        .has_headers(false)
        .quoting(true)
        .flexible(true)
        .from_reader(bytes.as_slice());
    // Column positions: from the header row when there is one, else the Readme order
    let mut pos: BTreeMap<String, usize> = FIELDS.iter().enumerate().map(|(i, f)| (key(f), i)).collect();
    let mut endorse_cols: Vec<(usize, String)> = ENDORSEMENTS.map(|i| (i, FIELDS[i].to_string())).collect();
    let mut read = 0u32;
    let mut kept: Vec<Vessel> = Vec::new();
    for (n, rec) in rdr.byte_records().enumerate() {
        let rec = rec?;
        // Values like "\"COMPROMISE\"" keep inner quotes: strip them
        let f: Vec<String> = rec.iter().map(|b| String::from_utf8_lossy(b).trim().trim_matches('"').trim().to_string()).collect();
        if n == 0 && f.first().map(|s| key(s) == "vesselid").unwrap_or(false) {
            pos = f.iter().enumerate().map(|(i, h)| (key(h), i)).collect();
            endorse_cols = ENDORSEMENTS
                .filter_map(|i| pos.get(&key(FIELDS[i])).map(|p| (*p, FIELDS[i].to_string())))
                .collect();
            continue;
        }
        read += 1;
        let get = |k: &str| -> Option<String> {
            pos.get(&key(k)).and_then(|i| f.get(*i)).map(|s| s.to_string())
                .filter(|s| !s.is_empty() && !["N/A", "UNSPECIFIED", "Privacy"].contains(&s.as_str()))
        };
        let propulsion = get("Propulsion Type");
        let hull_shape = get("Hull Shape");
        let builder = get("Builder");
        let shipyard = get("Shipyard");
        // USCG marks sail in Hull Shape ("Sail (Faired Keel)"); Propulsion Type is mostly blank (migration 93)
        let is_sail = is_sail(propulsion.as_deref(), hull_shape.as_deref());
        let who = norm(&format!("{} {}", builder.as_deref().unwrap_or(""), shipyard.as_deref().unwrap_or("")));
        let is_tracked = !who.is_empty() && tracked.iter().any(|t| who.contains(t.as_str()));
        if !(is_sail || is_tracked) {
            continue;
        }
        let Some(vessel_id) = get("VesselID") else { continue };
        let endorsements: Vec<&str> = endorse_cols
            .iter()
            .filter(|(i, _)| f.get(*i).map(|v| v.eq_ignore_ascii_case("x")).unwrap_or(false))
            .map(|(_, name)| name.as_str())
            .collect();
        kept.push(Vessel {
            vessel_id,
            official_number: get("Official_Number"),
            vessel_name: get("VesselName"),
            call_sign: get("Call_Sign"),
            hull_number: get("Hull_Number"),
            hin: get("HIN"),
            service: get("Service"),
            length: get("Length").filter(|s| s.parse::<f64>().is_ok()),
            breadth: get("Breadth").filter(|s| s.parse::<f64>().is_ok()),
            depth: get("Depth").filter(|s| s.parse::<f64>().is_ok()),
            gross_ton: get("Gross_Ton").filter(|s| s.parse::<f64>().is_ok()),
            builder,
            shipyard,
            build_year: get("Build Year").and_then(|y| y.parse().ok()),
            build_state: get("Vessel Complete Build State"),
            build_country: get("Vessel Complete Build Country"),
            hailing_port: get("Hailing_Port"),
            hailing_port_state: get("Hailing_Port_State"),
            // Organization owners only. Person name and address columns are never read.
            // Organization owners are kept, trusts included (BJ Nov 26: a registered owner entity in a public
            // federal record is a data point). Person name and address columns are never read.
            owner_org_name: get("Organization Name"),
            owner_org_type: get("Organization Type"),
            endorsements: Some(endorsements.join(", ")).filter(|s| !s.is_empty()),
            propulsion_type: propulsion,
            hull_shape,
            hull_material: get("Hull Material"),
            cod_status: get("COD Status"),
        });
    }

    // bronze.source is append-only: reuse the row if this exact file was recorded before
    let existing = sqlx::query("SELECT source_id FROM bronze.source WHERE url = $1 AND content_hash = $2")
        .bind(MVUS_PAGE).bind(&sha).fetch_optional(&mut *tx).await?;
    let source_id: i64 = match existing {
        Some(r) => r.get(0),
        None => sqlx::query(
            "INSERT INTO bronze.source (kind, url, title, publisher, fetched_at, content_hash, blob_path, policy_verdict, rights_note, tag)
             VALUES ('registry', $1, $2, 'U.S. Coast Guard', now(), $3, $4, 'RED_MANUAL',
                     'public information (USCG site policy); downloaded by hand; person names and addresses not stored', $5)
             RETURNING source_id")
            .bind(MVUS_PAGE)
            .bind(format!("Merchant Vessels of the United States {snapshot}"))
            .bind(&sha)
            .bind(format!("bronze_local/uscg/{name}"))
            .bind(format!("USCG-{snapshot}"))
            .fetch_one(&mut *tx)
            .await
            .context("recording the source row")?
            .get(0),
    };
    if existing_snapshot {
        sqlx::query("UPDATE bronze.uscg_snapshot SET rows_kept = $2 WHERE snapshot = $1 AND sha256 = $3")
            .bind(&snapshot).bind(kept.len() as i32).bind(&sha).execute(&mut *tx).await?;
    } else {
        sqlx::query("INSERT INTO bronze.uscg_snapshot (snapshot, file_name, sha256, rows_read, rows_kept, source_id) VALUES ($1,$2,$3,$4,$5,$6)")
            .bind(&snapshot).bind(&name).bind(&sha).bind(read as i32).bind(kept.len() as i32).bind(source_id)
            .execute(&mut *tx).await?;
    }
    let before: i64 = sqlx::query_scalar("SELECT count(*) FROM bronze.uscg_vessel WHERE snapshot = $1").bind(&snapshot).fetch_one(&mut *tx).await?;

    for chunk in kept.chunks(500) {
        let mut q = QueryBuilder::new(
            "INSERT INTO bronze.uscg_vessel (snapshot, vessel_id, official_number, vessel_name, call_sign, hull_number, hin, service,
               length_ft, breadth_ft, depth_ft, gross_ton, builder, shipyard, build_year, build_state, build_country,
               hailing_port, hailing_port_state, owner_org_name, owner_org_type, endorsements, propulsion_type, hull_shape, hull_material, cod_status) ",
        );
        q.push_values(chunk, |mut b, v| {
            b.push_bind(&snapshot).push_bind(&v.vessel_id).push_bind(&v.official_number).push_bind(&v.vessel_name)
                .push_bind(&v.call_sign).push_bind(&v.hull_number).push_bind(&v.hin).push_bind(&v.service)
                .push_bind(&v.length).push_unseparated("::numeric")
                .push_bind(&v.breadth).push_unseparated("::numeric")
                .push_bind(&v.depth).push_unseparated("::numeric")
                .push_bind(&v.gross_ton).push_unseparated("::numeric")
                .push_bind(&v.builder).push_bind(&v.shipyard).push_bind(v.build_year)
                .push_bind(&v.build_state).push_bind(&v.build_country).push_bind(&v.hailing_port)
                .push_bind(&v.hailing_port_state).push_bind(&v.owner_org_name).push_bind(&v.owner_org_type)
                .push_bind(&v.endorsements).push_bind(&v.propulsion_type).push_bind(&v.hull_shape).push_bind(&v.hull_material).push_bind(&v.cod_status);
        });
        // Rows already there stay as they are; only a missing hull shape is filled in
        q.push(" ON CONFLICT (snapshot, vessel_id) DO UPDATE SET hull_shape = EXCLUDED.hull_shape
                 WHERE bronze.uscg_vessel.hull_shape IS NULL AND EXCLUDED.hull_shape IS NOT NULL");
        q.build().execute(&mut *tx).await?;
    }
    let sail = kept.iter().filter(|v| is_sail(v.propulsion_type.as_deref(), v.hull_shape.as_deref())).count();
    let after: i64 = sqlx::query_scalar("SELECT count(*) FROM bronze.uscg_vessel WHERE snapshot = $1").bind(&snapshot).fetch_one(&mut *tx).await?;
    println!("snapshot {snapshot}: {read} vessels read, {} kept ({sail} sail, {} other boats by tracked builders); rows {before} -> {after} (+{})",
             kept.len(), kept.len() - sail, after - before);
    finish(tx, commit).await
}

/// One Nala hull, as the matcher sees it
struct Hull {
    id: String,
    label: String,
    name: String,
    year: i32,
    builders: Vec<String>,
}

pub async fn matcher(commit: bool) -> Result<()> {
    let mut conn = connect().await?;
    let mut tx = sqlx::Connection::begin(&mut conn).await?;
    let Some(snap) = sqlx::query("SELECT snapshot, source_id FROM bronze.uscg_snapshot ORDER BY snapshot DESC LIMIT 1")
        .fetch_optional(&mut *tx).await?
    else {
        bail!("no USCG snapshot loaded yet: run `uscg load` first");
    };
    let (snapshot, source_id): (String, i64) = (snap.get(0), snap.get(1));

    // Each hull's name and year (proposed or accepted), and its builder with every confirmed alias of that builder
    let rows = sqlx::query(
        "SELECT h.entity_id::text, h.label,
                (SELECT c.value_text FROM core.claim c WHERE c.entity_id = h.entity_id AND c.attribute = 'name'
                    AND c.status <> 'rejected' AND c.recorded_to IS NULL ORDER BY c.status = 'accepted' DESC LIMIT 1),
                (SELECT c.value_num::int FROM core.claim c WHERE c.entity_id = h.entity_id AND c.attribute = 'year_built'
                    AND c.status <> 'rejected' AND c.recorded_to IS NULL ORDER BY c.status = 'accepted' DESC LIMIT 1),
                ARRAY(SELECT DISTINCT x FROM core.relationship r JOIN core.entity b ON b.entity_id = r.to_entity
                        CROSS JOIN LATERAL (SELECT b.label UNION SELECT a.alias FROM ref.name_alias a
                                             WHERE a.kind = 'builder' AND a.status = 'confirmed' AND b.label = ANY(a.canonical)) s(x)
                       WHERE r.from_entity = h.entity_id AND r.rel_type = 'hull_built_by'
                         AND r.status <> 'rejected' AND r.recorded_to IS NULL)
           FROM core.entity h WHERE h.entity_type = 'hull' AND h.merged_into IS NULL ORDER BY h.label",
    )
    .fetch_all(&mut *tx)
    .await?;
    let hulls: Vec<Hull> = rows
        .iter()
        .filter_map(|r| {
            Some(Hull {
                id: r.get(0),
                label: r.get(1),
                name: r.get::<Option<String>, _>(2)?,
                year: r.get::<Option<i32>, _>(3)?,
                builders: r.get::<Vec<String>, _>(4),
            })
        })
        .collect();

    let (mut matched, mut weak, mut claims) = (0, 0, 0);
    let mut report: Vec<String> = Vec::new();
    for h in &hulls {
        let cands = sqlx::query(
            "SELECT vessel_id, official_number, hin, hull_number, call_sign, hailing_port, hailing_port_state,
                    owner_org_name, owner_org_type, coalesce(builder,'') || ' ' || coalesce(shipyard,''), endorsements
               FROM bronze.uscg_vessel
              WHERE snapshot = $1 AND build_year = $2 AND regexp_replace(upper(vessel_name), '[^A-Z0-9]', '', 'g') = $3",
        )
        .bind(&snapshot).bind(h.year).bind(norm(&h.name))
        .fetch_all(&mut *tx)
        .await?;
        if cands.is_empty() {
            continue;
        }
        // Builder check: one of our builder names (or aliases) appears in the USCG builder/shipyard text
        let agrees = |uscg_builder: &str| {
            let u = norm(uscg_builder);
            h.builders.iter().map(|b| norm(b)).any(|b| b.len() >= 4 && u.contains(&b))
        };
        let good: Vec<_> = cands.iter().filter(|c| agrees(&c.get::<String, _>(9))).collect();
        let (pick, how) = if good.len() == 1 {
            (good[0], "name + year + builder")
        } else if good.is_empty() && cands.len() == 1 && (h.builders.is_empty() || c_blank(&cands[0].get::<String, _>(9))) {
            (&cands[0], "name + year only (builder not on file): VERIFY")
        } else {
            report.push(format!(
                "skipped   {} ({} {}): {} USCG vessels share the name and year, {} with the same builder",
                h.label, h.name, h.year, cands.len(), good.len()));
            continue;
        };
        if how.contains("VERIFY") { weak += 1 } else { matched += 1 }
        let vessel_id: String = pick.get(0);
        let note = format!("USCG match ({how}), snapshot {snapshot}");
        let locator = format!("USCG VesselID {vessel_id}");
        let port = match (pick.get::<Option<String>, _>(5), pick.get::<Option<String>, _>(6)) {
            (Some(p), Some(s)) => Some(format!("{p}, {s}")),
            (p, s) => p.or(s),
        };
        let owner_type = pick.get::<Option<String>, _>(8).as_deref().and_then(owner_type);
        let facts: [(&str, Option<String>, bool); 6] = [
            ("official_number", pick.get(1), false),
            ("hin", pick.get(2), false),
            ("hull_no", pick.get(3), false),
            ("call_sign", pick.get(4), false),
            ("home_port", port, true),
            ("owner_type", owner_type, true),
        ];
        for (attr, value, dated) in facts {
            let Some(v) = value else { continue };
            claims += propose(&mut tx, &h.id, attr, json!(v), source_id, dated.then_some(snapshot.as_str()), &locator, &note).await?;
        }
        report.push(format!(
            "matched   {} -> O.N. {} ({how}){}{}",
            h.label,
            pick.get::<Option<String>, _>(1).unwrap_or("?".into()),
            pick.get::<Option<String>, _>(7).map(|o| format!("  owner org: {o}")).unwrap_or_default(),
            pick.get::<Option<String>, _>(10).map(|e| format!("  [{e}]")).unwrap_or_default()));
    }
    for line in &report {
        println!("{line}");
    }
    println!("snapshot {snapshot}: {} hulls checked, {matched} matched, {weak} name+year only (verify), +{claims} proposed claims",
             hulls.len());
    finish(tx, commit).await
}

/// USCG organization type -> Nala owner_type (private | institution | charity | company | syndicate)
pub(crate) fn owner_type(t: &str) -> Option<String> {
    let t = t.to_uppercase();
    let v = if t.contains("TRUST") {
        "private"
    } else if t.contains("LIABILITY") || t.contains("CORPORATION") || t.contains("PARTNERSHIP") {
        "company"
    } else if t.contains("NON-PROFIT") || t.contains("NONPROFIT") {
        "charity"
    } else if t.contains("AGENCY") || t.contains("LABORATORY") {
        "institution"
    } else {
        return None;
    };
    Some(v.to_string())
}

/// Which designs each USCG vessel fits: same builder (any confirmed spelling), registered length within 1 ft and
/// beam within 0.6 ft of the design's profile (registered size of boats already matched, else broker LOA/beam).
/// Skips banned brands and vessels whose official number is already on a Nala hull.
/// Each design's size profile and builders (shared with other registries, e.g. Canada). Needs $1 = USCG snapshot.
pub(crate) const PROFILE_CTE: &str = "
WITH snap AS (SELECT $1::text s),
hull_design AS MATERIALIZED (
  SELECT h.entity_id hull, r.to_entity design FROM core.entity h
    JOIN core.relationship r ON r.from_entity = h.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
   WHERE h.entity_type = 'hull' AND h.merged_into IS NULL),
num AS MATERIALIZED (SELECT entity_id, attribute, value_num FROM core.claim WHERE recorded_to IS NULL AND status <> 'rejected' AND attribute IN ('loa_ft','beam_ft')),
matched AS MATERIALIZED (
  SELECT hd.design, v.length_ft len, v.breadth_ft beam FROM hull_design hd
    JOIN core.claim c ON c.entity_id = hd.hull AND c.attribute = 'official_number' AND c.recorded_to IS NULL AND c.status <> 'rejected'
    JOIN bronze.uscg_vessel v ON v.official_number = c.value_text AND v.snapshot = (SELECT s FROM snap)),
profile_h AS MATERIALIZED (
  SELECT d.entity_id design, d.label,
         coalesce((SELECT percentile_cont(.5) WITHIN GROUP (ORDER BY len)  FROM matched m WHERE m.design = d.entity_id
                    HAVING count(*) >= 2),
                  (SELECT percentile_cont(.5) WITHIN GROUP (ORDER BY value_num) FROM num JOIN hull_design hd ON hd.hull = num.entity_id
                    WHERE hd.design = d.entity_id AND attribute = 'loa_ft')) plen,
         coalesce((SELECT percentile_cont(.5) WITHIN GROUP (ORDER BY beam) FROM matched m WHERE m.design = d.entity_id
                    HAVING count(*) >= 2),
                  (SELECT percentile_cont(.5) WITHIN GROUP (ORDER BY value_num) FROM num JOIN hull_design hd ON hd.hull = num.entity_id
                    WHERE hd.design = d.entity_id AND attribute = 'beam_ft')) pbeam,
         (SELECT array_agg(DISTINCT x) FROM hull_design hd
            JOIN core.relationship b ON b.from_entity = hd.hull AND b.rel_type = 'hull_built_by' AND b.recorded_to IS NULL AND b.status <> 'rejected'
            JOIN core.entity p ON p.entity_id = b.to_entity
            CROSS JOIN LATERAL (SELECT p.label UNION SELECT a.alias FROM ref.name_alias a
                                 WHERE a.kind = 'builder' AND a.status = 'confirmed' AND p.label = ANY(a.canonical)) z(x)
           WHERE hd.design = d.entity_id) builders,
         (SELECT CASE WHEN count(DISTINCT b.to_entity) = 1 THEN min(b.to_entity::text) END FROM hull_design hd
            JOIN core.relationship b ON b.from_entity = hd.hull AND b.rel_type = 'hull_built_by' AND b.recorded_to IS NULL AND b.status <> 'rejected'
           WHERE hd.design = d.entity_id) builder_id,
         -- BJ's catalog year split is a hard limit for every registry boat, also once the class holds hulls (Dec 11 2026:
         -- a second fleet run put 1972-83 and 2000-04 boats on the Tartan 40, 1984-99; a sail Hull Shape skips the yfrom/yto
         -- check below, so without this the split only held on the first run). No split on file: any year, as before.
         coalesce((SELECT min(dc.year_min) FROM ref.design_cluster dc WHERE dc.design_id = d.entity_id AND dc.status IN ('sail', 'power')
                   HAVING bool_or(dc.year_min > 0 OR dc.year_max < 9999)), 0) AS ymin,
         coalesce((SELECT max(dc.year_max) FROM ref.design_cluster dc WHERE dc.design_id = d.entity_id AND dc.status IN ('sail', 'power')
                   HAVING bool_or(dc.year_min > 0 OR dc.year_max < 9999)), 9999) AS ymax,
         -- the design's known build years +/- 3 (5+ dated hulls), used only for registry boats with no propulsion on file:
         -- without it a 2008 power boat of the same builder and length lands on a 1960s sail design (migration 43, Nov 30)
         -- BJ's catalog year split wins when the design has one (Sabre 42 sloop before 2000, Salon Express after)
         coalesce((SELECT min(dc.year_min) FROM ref.design_cluster dc WHERE dc.design_id = d.entity_id AND dc.status IN ('sail', 'power')
                   HAVING bool_or(dc.year_min > 0 OR dc.year_max < 9999)),
         (SELECT CASE WHEN count(*) >= 5 THEN min(y.value_num)::int - 3 END FROM hull_design hd
            JOIN core.claim y ON y.entity_id = hd.hull AND y.attribute = 'year_built' AND y.recorded_to IS NULL AND y.status <> 'rejected'
           WHERE hd.design = d.entity_id)) AS yfrom,
         coalesce((SELECT max(dc.year_max) FROM ref.design_cluster dc WHERE dc.design_id = d.entity_id AND dc.status IN ('sail', 'power')
                   HAVING bool_or(dc.year_min > 0 OR dc.year_max < 9999)),
         (SELECT CASE WHEN count(*) >= 5 THEN max(y.value_num)::int + 3 END FROM hull_design hd
            JOIN core.claim y ON y.entity_id = hd.hull AND y.attribute = 'year_built' AND y.recorded_to IS NULL AND y.status <> 'rejected'
           WHERE hd.design = d.entity_id)) AS yto,
         -- sail or power (migration 43): the design's vessel_type, else its catalog group's status, else sail
         coalesce((SELECT c.value_text FROM core.claim c WHERE c.entity_id = d.entity_id AND c.attribute = 'vessel_type'
                     AND c.recorded_to IS NULL AND c.status <> 'rejected' ORDER BY c.status = 'accepted' DESC LIMIT 1),
                  (SELECT dc.status FROM ref.design_cluster dc WHERE dc.design_id = d.entity_id AND dc.status IN ('sail','power') LIMIT 1),
                  'sail') AS vtype
    FROM core.entity d WHERE d.entity_type = 'design' AND d.merged_into IS NULL),
-- Designs BJ named in the design catalog (decision 57): the cluster's registered size and its builder
profile AS MATERIALIZED (
  SELECT * FROM profile_h
  UNION ALL
  SELECT dc.design_id, d.label, dc.median_len::float8, dc.median_beam::float8,
         (SELECT array_agg(DISTINCT x) FROM (SELECT dc.builder UNION SELECT a.alias FROM ref.name_alias a
                                              WHERE a.kind = 'builder' AND a.status = 'confirmed' AND dc.builder = ANY(a.canonical)) z(x)),
         (SELECT min(p.entity_id::text) FROM core.entity p WHERE p.entity_type = 'party' AND p.label = dc.builder AND p.merged_into IS NULL),
         dc.year_min, dc.year_max, dc.year_min AS yfrom, dc.year_max AS yto, dc.status AS vtype
    FROM ref.design_cluster dc JOIN core.entity d ON d.entity_id = dc.design_id AND d.merged_into IS NULL
   WHERE dc.status IN ('sail', 'power'))   -- power groups join (migration 43)
";

const FLEET_SELECT: &str = "SELECT v.vessel_id, v.official_number, v.vessel_name, v.build_year, v.hin, v.hull_number, v.call_sign,
       v.hailing_port, v.hailing_port_state, v.owner_org_type,
       p.design::text, p.label, p.builder_id,
       (abs(v.length_ft - p.plen) + coalesce(abs(v.breadth_ft - p.pbeam), 0))::float8 AS dist
  FROM bronze.uscg_vessel v, profile p
 WHERE v.snapshot = (SELECT s FROM snap) AND p.plen IS NOT NULL AND p.builders IS NOT NULL AND v.official_number IS NOT NULL
   AND abs(v.length_ft - p.plen) <= 1.0
   -- a registered sailboat only fits a sail design, a motor yacht only a power design; no propulsion on file: either
   -- sail on file = Hull Shape 'Sail (...)' or Propulsion 'Sail' (migration 93); an engine with a sail hull shape is a sailboat
   AND ((v.propulsion_type IS NULL AND v.hull_shape !~* 'sail' IS NOT FALSE)
        OR (p.vtype = 'power') = NOT (coalesce(v.propulsion_type, '') ~* 'sail' OR coalesce(v.hull_shape, '') ~* 'sail'))
   AND (v.propulsion_type IS NOT NULL OR coalesce(v.hull_shape, '') ~* 'sail'
        OR coalesce(v.build_year, 0) BETWEEN coalesce(p.yfrom, 0) AND coalesce(p.yto, 9999))
   -- a boat from a power-only builder (Talaria, Sabreline, Grand Banks …: ref.power_builder, migration 44) is power whatever
   -- the registry's propulsion says; it never lands on a sail design by size alone
   AND (p.vtype = 'power' OR NOT EXISTS (SELECT 1 FROM ref.power_builder pb
          WHERE regexp_replace(upper(coalesce(v.builder, '') || coalesce(v.shipyard, '')), '[^A-Z0-9]', '', 'g')
                LIKE '%' || regexp_replace(upper(pb.spelling::text), '[^A-Z0-9]', '', 'g') || '%'))
   AND coalesce(v.build_year, 0) BETWEEN p.ymin AND p.ymax
   -- the 1999 split (migration 69): a '(2000 on)' twin takes only boats built 2000 on; its classic design only boats
   -- to 1999 (Dec 11 2026: 1969-88 Bertrams with no propulsion on file landed on 'Bertram 36 (2000 on)')
   AND (p.label NOT LIKE '% (2000 on)' OR v.build_year >= 2000)
   AND (v.build_year IS NULL OR v.build_year <= 1999 OR NOT EXISTS (SELECT 1 FROM core.entity t
          WHERE t.entity_type = 'design' AND t.merged_into IS NULL AND t.label = p.label || ' (2000 on)'))
   AND (p.pbeam IS NULL OR v.breadth_ft IS NULL OR abs(v.breadth_ft - p.pbeam) <= 0.6)
   AND EXISTS (SELECT 1 FROM unnest(p.builders) b WHERE length(regexp_replace(upper(b), '[^A-Z0-9]', '', 'g')) >= 4
                AND regexp_replace(upper(coalesce(v.builder,'') || coalesce(v.shipyard,'')), '[^A-Z0-9]', '', 'g')
                    LIKE '%' || regexp_replace(upper(b), '[^A-Z0-9]', '', 'g') || '%')
   AND NOT EXISTS (SELECT 1 FROM ref.banned_brand bb
                    WHERE upper(coalesce(v.builder,'') || ' ' || coalesce(v.shipyard,'')) LIKE '%' || upper(bb.brand::text) || '%')
   AND NOT EXISTS (SELECT 1 FROM ref.power_exclusion pe
                    WHERE upper(coalesce(v.builder,'') || ' ' || coalesce(v.shipyard,'')) ~* ('\\m' || pe.name::text || '\\M')
                      AND NOT EXISTS (SELECT 1 FROM unnest(string_to_array(coalesce(pe.except_when, ''), ',')) w
                                       WHERE trim(w) <> '' AND upper(coalesce(v.builder || ' ' || coalesce(v.shipyard, ''), '')) LIKE '%' || upper(trim(w)) || '%'))
   AND v.official_number NOT IN (SELECT c.value_text FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id AND e.merged_into IS NULL
                                  WHERE c.attribute = 'official_number' AND c.status <> 'rejected' AND c.value_text IS NOT NULL)
 ORDER BY v.vessel_id, p.label";

const FLEET_BY: &str = "extractor:uscg-fleet-v1";

/// Fleet register (decision 55): every documented boat that fits one of our designs becomes a hull (PROPOSED).
/// One design fits -> linked to it. Several versions of one design fit (B-40 / B-40 MKII) -> the base design, note says
/// the version is not set. Several different designs fit -> each is proposed; the curator keeps one.
/// Then every hull with an official number gets uscg_status for this month (documented / not_in_uscg_file).
pub async fn fleet(commit: bool) -> Result<()> {
    let mut conn = connect().await?;
    let mut tx = sqlx::Connection::begin(&mut conn).await?;
    let Some(snap) = sqlx::query("SELECT snapshot, source_id FROM bronze.uscg_snapshot ORDER BY snapshot DESC LIMIT 1")
        .fetch_optional(&mut *tx).await?
    else {
        bail!("no USCG snapshot loaded yet: run `uscg load` first");
    };
    let (snapshot, source_id): (String, i64) = (snap.get(0), snap.get(1));
    let rows = sqlx::query(sqlx::AssertSqlSafe(format!("{PROFILE_CTE}{FLEET_SELECT}"))).bind(&snapshot).fetch_all(&mut *tx).await?;

    // group candidate designs per vessel
    let mut by_vessel: BTreeMap<String, Vec<sqlx::postgres::PgRow>> = BTreeMap::new();
    for r in rows {
        // the same model twice is one candidate, not a choice (BJ Dec 2); keep the row nearest in size
        let cands = by_vessel.entry(r.get::<String, _>(0)).or_default();
        match cands.iter().position(|c| c.get::<String, _>(10) == r.get::<String, _>(10)) {
            Some(i) if r.get::<f64, _>(13) < cands[i].get::<f64, _>(13) => cands[i] = r,
            Some(_) => {}
            None => cands.push(r),
        }
    }
    // New hull ids in one round trip (fresh hulls hold nothing yet, so no "already there" checks are needed)
    let ids: Vec<String> = sqlx::query_scalar("SELECT gen_random_uuid()::text FROM generate_series(1, $1)")
        .bind(by_vessel.len() as i32).fetch_all(&mut *tx).await?;
    let (mut one, mut base, mut choose) = (0u32, 0u32, 0u32);
    let mut per_design: BTreeMap<String, u32> = BTreeMap::new();
    let mut ents: Vec<(String, String)> = Vec::new();                                  // (id, label)
    let mut cls: Vec<(String, &str, Value, String, String, String)> = Vec::new();      // (hull, attr, value, valid, locator, note)
    let mut rls: Vec<(String, String, &str, String, String)> = Vec::new();             // (from, to, rel, locator, note)
    let month = format!("[{snapshot}-01,)");
    for ((vessel_id, cands), hull) in by_vessel.iter().zip(ids) {
        let v = &cands[0];
        let on: String = v.get(1);
        let name: Option<String> = v.get(2);
        let year: Option<i32> = v.get(3);
        let labels: Vec<String> = cands.iter().map(|c| c.get::<String, _>(11)).collect();
        // Which designs to link, and the note to the curator
        let (picked, note): (Vec<&sqlx::postgres::PgRow>, String) = if cands.len() == 1 {
            one += 1;
            (vec![&cands[0]], format!("USCG fleet register: fits {} (builder + size), snapshot {snapshot}", labels[0]))
        } else if let Some(b) = nearest(cands) {
            one += 1;
            let l: String = b.get(11);
            (vec![b], format!("USCG fleet register: {l} (nearest in size of {}), snapshot {snapshot}", labels.join(" / ")))
        } else if let Some(b) = cands.iter().find(|c| {
            let l: String = c.get(11);
            labels.iter().all(|o| o.starts_with(l.as_str()))
        }) {
            base += 1;
            let l: String = b.get(11);
            (vec![b], format!("USCG fleet register: a {l}; version not set (fits {}), snapshot {snapshot}", labels.join(" / ")))
        } else {
            choose += 1;
            (cands.iter().collect(), format!("USCG fleet register: fits {}: keep ONE design, reject the others", labels.join(" or ")))
        };
        for p in &picked {
            *per_design.entry(p.get::<String, _>(11)).or_default() += 1;
        }
        let design_short = if picked.len() == 1 { picked[0].get::<String, _>(11) } else { "design to choose".into() };
        ents.push((hull.clone(), format!("{} ({} {}) [USCG {on}]",
            name.clone().unwrap_or_else(|| "(no name)".into()), design_short, year.map(|y| y.to_string()).unwrap_or("?".into()))));
        let locator = format!("USCG VesselID {vessel_id}");
        let port = match (v.get::<Option<String>, _>(7), v.get::<Option<String>, _>(8)) {
            (Some(p), Some(s)) => Some(format!("{p}, {s}")),
            (p, s) => p.or(s),
        };
        let owner = v.get::<Option<String>, _>(9).as_deref().and_then(owner_type);
        let facts: [(&str, Option<Value>, bool); 8] = [
            ("official_number", Some(json!(on)), false),
            ("name", name.map(|n| json!(n)), true),
            ("year_built", year.map(|y| json!(y)), false),
            ("hin", v.get::<Option<String>, _>(4).map(|x| json!(x)), false),
            ("hull_no", v.get::<Option<String>, _>(5).map(|x| json!(x)), false),
            ("call_sign", v.get::<Option<String>, _>(6).map(|x| json!(x)), false),
            ("home_port", port.map(|x| json!(x)), true),
            ("owner_type", owner.map(|x| json!(x)), true),
        ];
        for (attr, value, dated) in facts {
            let Some(val) = value else { continue };
            cls.push((hull.clone(), attr, val, if dated { month.clone() } else { "(,)".into() }, locator.clone(), note.clone()));
        }
        for p in &picked {
            rls.push((hull.clone(), p.get::<String, _>(10), "instance_of_design", locator.clone(), note.clone()));
            if picked.len() == 1 {
                if let Some(b) = p.get::<Option<String>, _>(12) {
                    rls.push((hull.clone(), b, "hull_built_by", locator.clone(), note.clone()));
                }
            }
        }
    }
    for chunk in ents.chunks(500) {
        let mut q = QueryBuilder::new("INSERT INTO core.entity (entity_id, entity_type, label, created_by) ");
        q.push_values(chunk, |mut b, (id, label)| {
            b.push_bind(id).push_unseparated("::uuid").push_bind("hull").push_bind(label).push_bind(FLEET_BY);
        });
        q.build().execute(&mut *tx).await?;
    }
    for chunk in cls.chunks(500) {
        let mut q = QueryBuilder::new(
            "INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis,
                                     asserted_by, asserted_kind, confidence, note) ");
        q.push_values(chunk, |mut b, (hull, attr, val, valid, loc, note)| {
            b.push_bind(hull).push_unseparated("::uuid").push_bind(*attr).push_bind(val)
                .push_bind(valid).push_unseparated("::daterange").push_bind(source_id).push_bind(loc)
                .push_bind("registry").push_bind("registry").push_bind(FLEET_BY).push_bind("agent")
                .push_bind("single_source").push_bind(note);
        });
        q.build().execute(&mut *tx).await?;
    }
    for chunk in rls.chunks(500) {
        let mut q = QueryBuilder::new(
            "INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, note) ");
        q.push_values(chunk, |mut b, (from, to, rel, loc, note)| {
            b.push_bind(from).push_unseparated("::uuid").push_bind(to).push_unseparated("::uuid").push_bind(*rel)
                .push_bind(source_id).push_bind(loc).push_bind(FLEET_BY).push_bind("agent").push_bind("single_source").push_bind(note);
        });
        q.build().execute(&mut *tx).await?;
    }
    let (hulls, mut claims, rels) = (ents.len() as u64, cls.len() as u64, rls.len() as u64);

    // Survival: every hull with an official number is documented this month, or not (one statement, skips repeats)
    let st = sqlx::query(
        "WITH h AS (
           SELECT DISTINCT ON (c.entity_id) c.entity_id,
                  CASE WHEN EXISTS (SELECT 1 FROM bronze.uscg_vessel v WHERE v.snapshot = $1 AND v.official_number = c.value_text)
                       THEN 'documented' ELSE 'not_in_uscg_file' END AS st
             FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id AND e.merged_into IS NULL
            WHERE c.attribute = 'official_number' AND c.status <> 'rejected' AND c.recorded_to IS NULL)
         INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis,
                                 asserted_by, asserted_kind, confidence, note)
         SELECT h.entity_id, 'uscg_status', to_jsonb(h.st), daterange(($1 || '-01')::date, NULL), $2, 'USCG monthly file',
                'registry', 'registry', $3, 'agent', 'single_source', 'seen in USCG snapshot ' || $1 || ': ' || h.st
           FROM h
          WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = h.entity_id AND x.attribute = 'uscg_status'
                               AND x.source_id = $2 AND x.recorded_to IS NULL)
         RETURNING value_text")
        .bind(&snapshot).bind(source_id).bind(FLEET_BY).fetch_all(&mut *tx).await?;
    let documented = st.iter().filter(|r| r.get::<String, _>(0) == "documented").count();
    let gone = st.len() - documented;
    claims += st.len() as u64;

    for (d, n) in &per_design {
        println!("{n:>4}  {d}");
    }
    println!("snapshot {snapshot}: +{hulls} hulls ({one} one design, {base} base design / version not set, {choose} design to choose), \
              +{claims} claims, +{rels} links; status: {documented} documented, {gone} no longer in the USCG file");
    finish(tx, commit).await
}


/// The design clearly closest in size (length + beam distance at least 0.4 ft better than the next), if any
fn nearest(cands: &[sqlx::postgres::PgRow]) -> Option<&sqlx::postgres::PgRow> {
    let mut by: Vec<(f64, &sqlx::postgres::PgRow)> = cands.iter().map(|c| (c.get::<f64, _>(13), c)).collect();
    by.sort_by(|a, b| a.0.partial_cmp(&b.0).unwrap_or(std::cmp::Ordering::Equal));
    match by.as_slice() {
        [(d0, best), (d1, _), ..] if d1 - d0 >= 0.4 => Some(*best),
        _ => None,
    }
}

/// A sailboat by either USCG column: Hull Shape "Sail (...)" or Propulsion Type "Sail" / "Auxiliary Sail"
fn is_sail(propulsion: Option<&str>, hull_shape: Option<&str>) -> bool {
    [propulsion, hull_shape].iter().flatten().any(|s| s.to_uppercase().contains("SAIL"))
}

fn c_blank(s: &str) -> bool {
    s.trim().is_empty()
}

/// Propose one registry claim unless the same value from the same source is already there. Returns 1 if added.
#[allow(clippy::too_many_arguments)]
async fn propose(tx: &mut PgConnection, entity: &str, attr: &str, value: Value, source_id: i64,
                 as_of: Option<&str>, locator: &str, note: &str) -> Result<u32> {
    propose_by(tx, BY, entity, attr, value, source_id, as_of, locator, note).await
}

#[allow(clippy::too_many_arguments)]
async fn propose_by(tx: &mut PgConnection, by: &str, entity: &str, attr: &str, value: Value, source_id: i64,
                    as_of: Option<&str>, locator: &str, note: &str) -> Result<u32> {
    let exists = sqlx::query(
        "SELECT 1 FROM core.claim WHERE entity_id = $1::uuid AND attribute = $2 AND value = $3 AND source_id = $4 AND recorded_to IS NULL")
        .bind(entity).bind(attr).bind(&value).bind(source_id).fetch_optional(&mut *tx).await?;
    if exists.is_some() {
        return Ok(0);
    }
    sqlx::query(
        "INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis,
                                 asserted_by, asserted_kind, confidence, note)
         VALUES ($1::uuid, $2, $3,
                 CASE WHEN $4::text IS NULL THEN daterange(NULL, NULL) ELSE daterange(($4 || '-01')::date, NULL) END,
                 $5, $6, 'registry', 'registry', $7, 'agent', 'single_source', $8)")
        .bind(entity).bind(attr).bind(&value).bind(as_of).bind(source_id).bind(locator).bind(by).bind(note)
        .execute(&mut *tx).await.with_context(|| format!("claim {attr} = {value}"))?;
    Ok(1)
}

pub(crate) async fn finish(tx: sqlx::Transaction<'_, sqlx::Postgres>, commit: bool) -> Result<()> {
    if commit {
        tx.commit().await?;
        println!("COMMITTED");
    } else {
        tx.rollback().await?;
        println!("DRY RUN: rolled back (add --commit to write)");
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn names_and_months() {
        assert_eq!(norm("Deux-Belles "), norm("DEUX BELLES"));
        assert_eq!(snapshot_from_name("vesdocNov26Rtab.txt").as_deref(), Some("2026-11"));
        assert_eq!(snapshot_from_name("vesdocJan27Rtab.txt").as_deref(), Some("2027-01"));
        assert_eq!(snapshot_from_name("vessels.txt"), None);
        assert_eq!(FIELDS[ENDORSEMENTS.start], "Coastwise Unrestricted");
        assert_eq!(FIELDS[ENDORSEMENTS.end - 1], "Great Lakes");
        assert_eq!(key("Hull_Number"), key("Hull Number"));
        assert_eq!(owner_type("Limited Liability Company").as_deref(), Some("company"));
        assert_eq!(owner_type("Trust").as_deref(), Some("private"));
        assert_eq!(owner_type("U.S. State Agency").as_deref(), Some("institution"));
        assert_eq!(owner_type("Unknown"), None);
        assert!(is_sail(None, Some("Sail (Faired Keel)")));
        assert!(is_sail(Some("Auxiliary Sail"), Some("Ship")));
        assert!(!is_sail(Some("Diesel"), Some("Ship")));
        assert!(!is_sail(None, None));
        assert_eq!(FIELDS[73], "Hull Shape");
    }
}
