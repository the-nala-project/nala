//! Design catalog from the registries (Claude's file; decision 57).
//!
//! `catalog build` groups the newest USCG file's boats by builder and registered length (to the foot). A boat's
//! builder comes from its HIN code (ref.builder_mic, confirmed) or, for older boats without a HIN, from the builder
//! name (confirmed spellings). Groups of 3+ boats become rows in ref.design_cluster for BJ to name and classify in
//! the console. Re-running refreshes the counts and keeps BJ's decisions. Dry run unless `--commit`.

use crate::uscg::{PROFILE_CTE, connect, finish};
use anyhow::Result;
use sqlx::Row;

const CLUSTERS: &str = "
, tracked AS MATERIALIZED (           -- our builders and every confirmed spelling, normalized
  SELECT DISTINCT p.label AS builder, regexp_replace(upper(x), '[^A-Z0-9]', '', 'g') AS spelling
    FROM core.entity p
    CROSS JOIN LATERAL (SELECT p.label UNION SELECT a.alias FROM ref.name_alias a
                         WHERE a.kind = 'builder' AND a.status = 'confirmed' AND p.label = ANY (a.canonical)) z(x)
   WHERE p.entity_type = 'party' AND p.merged_into IS NULL
     -- a builder of one of our boats, of a model BJ added (e.g. Valiant: built_by on the design),
     -- or a builder BJ tracks by name before any boat of theirs is on file (the power builders, migration 43)
     AND (EXISTS (SELECT 1 FROM core.relationship r WHERE r.to_entity = p.entity_id AND r.rel_type IN ('hull_built_by', 'built_by')
                    AND r.recorded_to IS NULL AND r.status <> 'rejected')
          OR EXISTS (SELECT 1 FROM ref.name_alias a WHERE a.kind = 'builder' AND a.status = 'confirmed' AND p.label = ANY (a.canonical)))
     AND length(regexp_replace(upper(x), '[^A-Z0-9]', '', 'g')) >= 4),
boats AS MATERIALIZED (
  SELECT u.vessel_name, u.length_ft, u.breadth_ft, u.build_year,
         coalesce(bm.builder,
                  (SELECT t.builder FROM tracked t
                    WHERE regexp_replace(upper(coalesce(u.builder, '') || coalesce(u.shipyard, '')), '[^A-Z0-9]', '', 'g')
                          LIKE '%' || t.spelling || '%'
                    ORDER BY length(t.spelling) DESC LIMIT 1)) AS builder
    FROM bronze.uscg_vessel u
    LEFT JOIN ref.builder_mic bm ON bm.status = 'confirmed'
         AND bm.mic = left(upper(regexp_replace(coalesce(u.hin, ''), '[^A-Za-z0-9]', '', 'g')), 3)
   WHERE u.snapshot = (SELECT s FROM snap) AND u.length_ft BETWEEN 20 AND 120
     AND NOT EXISTS (SELECT 1 FROM ref.banned_brand bb
                      WHERE upper(coalesce(u.builder, '') || ' ' || coalesce(u.shipyard, '')) LIKE '%' || upper(bb.brand::text) || '%')
     -- BJ's power list (empty since migration 43: power boats join; the list stays for future exceptions)
     AND NOT EXISTS (SELECT 1 FROM ref.power_exclusion pe
                      WHERE upper(coalesce(u.builder, '') || ' ' || coalesce(u.shipyard, '') || ' ' || coalesce(u.vessel_name, ''))
                            ~* ('\\m' || pe.name::text || '\\M')
                      AND NOT EXISTS (SELECT 1 FROM unnest(string_to_array(coalesce(pe.except_when, ''), ',')) w
                                       WHERE trim(w) <> '' AND upper(coalesce(u.builder || ' ' || coalesce(u.shipyard, '') || ' ' || coalesce(u.vessel_name, ''), '')) LIKE '%' || upper(trim(w)) || '%'))),
-- each boat falls in the era of its group (groups split by year, migration 25); unsplit groups are era 0
era AS MATERIALIZED (
  SELECT b.*, round(b.length_ft)::int AS ft,
         coalesce((SELECT dc.year_min FROM ref.design_cluster dc
                    WHERE dc.builder = b.builder AND dc.length_ft = round(b.length_ft)::int
                      AND coalesce(b.build_year, 0) BETWEEN dc.year_min AND dc.year_max
                    ORDER BY dc.year_min DESC LIMIT 1), 0) AS year_min
    FROM boats b WHERE b.builder IS NOT NULL),
clusters AS (
  SELECT builder, ft AS length_ft, year_min,
         percentile_cont(.5) WITHIN GROUP (ORDER BY length_ft) AS median_len,
         percentile_cont(.5) WITHIN GROUP (ORDER BY breadth_ft) AS median_beam,
         min(build_year) AS year_from, max(build_year) AS year_to, count(*) AS boats,
         (array_agg(vessel_name ORDER BY build_year) FILTER (WHERE vessel_name IS NOT NULL))[1:5] AS examples
    FROM era
   GROUP BY 1, 2, 3 HAVING count(*) >= 3 OR year_min > 0)
SELECT c.builder, c.length_ft, c.year_min, round(c.median_len::numeric, 1)::float8 AS median_len, round(c.median_beam::numeric, 1)::float8 AS median_beam,
       c.year_from, c.year_to, c.boats::int, array_to_string(c.examples, ', ') AS examples,
       (SELECT string_agg(DISTINCT p.label, ' / ') FROM profile_h p
         WHERE c.builder = ANY (p.builders) AND p.plen IS NOT NULL AND abs(p.plen - c.median_len) <= 1.0) AS existing
  FROM clusters c ORDER BY 1, 2, 3";

pub async fn build(commit: bool) -> Result<()> {
    let mut conn = connect().await?;
    let mut tx = sqlx::Connection::begin(&mut conn).await?;
    let snap: String = sqlx::query_scalar("SELECT max(snapshot) FROM bronze.uscg_snapshot").fetch_one(&mut *tx).await?;
    let rows = sqlx::query(sqlx::AssertSqlSafe(format!("{PROFILE_CTE}{CLUSTERS}"))).bind(&snap).fetch_all(&mut *tx).await?;
    let (mut new, mut kept) = (0, 0);
    for r in &rows {
        let inserted: bool = sqlx::query_scalar(
            "INSERT INTO ref.design_cluster (builder, length_ft, median_len, median_beam, year_from, year_to, boats, examples, existing_designs, source, year_min)
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)
             ON CONFLICT (builder, length_ft, year_min) DO UPDATE SET median_len = EXCLUDED.median_len, median_beam = EXCLUDED.median_beam,
                year_from = EXCLUDED.year_from, year_to = EXCLUDED.year_to, boats = EXCLUDED.boats, examples = EXCLUDED.examples,
                existing_designs = EXCLUDED.existing_designs, source = EXCLUDED.source
             RETURNING (xmax = 0)")
            .bind(r.get::<String, _>("builder")).bind(r.get::<i32, _>("length_ft"))
            .bind(r.get::<Option<f64>, _>("median_len")).bind(r.get::<Option<f64>, _>("median_beam"))
            .bind(r.get::<Option<i32>, _>("year_from")).bind(r.get::<Option<i32>, _>("year_to")).bind(r.get::<i32, _>("boats"))
            .bind(r.get::<Option<String>, _>("examples")).bind(r.get::<Option<String>, _>("existing"))
            .bind(format!("USCG {snap}")).bind(r.get::<i32, _>("year_min"))
            .fetch_one(&mut *tx).await?;
        if inserted { new += 1 } else { kept += 1 }
        println!("{:>4} boats  {:<16} {:>3} ft  {}–{}  {}",
                 r.get::<i32, _>("boats"), r.get::<String, _>("builder"), r.get::<i32, _>("length_ft"),
                 r.get::<Option<i32>, _>("year_from").unwrap_or(0), r.get::<Option<i32>, _>("year_to").unwrap_or(0),
                 r.get::<Option<String>, _>("existing").map(|e| format!("(on file: {e})")).unwrap_or_default());
    }
    // the 35 ft rule (migration 28): new groups that fail it are skipped automatically
    let skipped = sqlx::query(
        "UPDATE ref.design_cluster SET status = 'skip', decided_by = 'rule:size', decided_at = now()
          WHERE status = 'new' AND NOT ref.size_admitted(builder, model_name, median_len)")
        .execute(&mut *tx).await?.rows_affected();
    if skipped > 0 {
        println!("{skipped} new groups skipped by the 35 ft rule (Morris rule and BJ's exceptions apply)");
    }
    println!("catalog from USCG {snap}: {} clusters ({new} new, {kept} refreshed; your decisions are kept)", rows.len());
    finish(tx, commit).await
}
