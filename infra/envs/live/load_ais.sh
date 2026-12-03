#!/bin/bash
# Load the NOAA AIS vessel list (bronze.ais_vessel, migration 50) and PROPOSE MMSI / beam / draft for the hulls it matches.
#   infra/envs/live/load_ais.sh            -> staging (nala_stage)
#   LIVE=1 infra/envs/live/load_ais.sh     -> live
# Reads every bronze_local/ais/AIS_*.zip (NOAA Marine Cadastre day files, public domain) through tools/ais_distill.py.
# Matching, against each hull's USCG record (official_number claim -> bronze.uscg_vessel, latest snapshot):
#   ais:call_sign    the AIS call sign equals the hull's USCG call sign (near certain)
#   ais:name+length  same name, a sailing/pleasure AIS boat within 15% of the USCG length, and the pair unique on both sides
# Proposed only where the hull has no accepted value yet, and never twice (a rejected value is not proposed again).
# BJ accepts or rejects them on the console's AIS tab. Replaces bronze.ais_vessel each run (one transaction): safe to re-run.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ "${LIVE:-0}" != 1 ] || mutate_guard "$@"   # SOP: backup before and after
cd "$ROOT"
ls bronze_local/ais/AIS_*.zip >/dev/null 2>&1 || die "no NOAA day files in bronze_local/ais (AIS_<yyyy>_<mm>_<dd>.zip)"
DB=$(admin_url "$([ "${LIVE:-0}" = 1 ] && echo nala || echo nala_stage)")
OUT=$(mktemp -t ais).csv
python3 -I tools/ais_distill.py "$OUT" bronze_local/ais/AIS_*.zip
SRC="NOAA Marine Cadastre AIS ($(ls bronze_local/ais/AIS_*.zip | sed -E 's/.*AIS_([0-9_]+)\.zip/\1/' | tr '_' '-' | tr '\n' ' ' | sed 's/ $//'))"
say "AIS vessels -> $([ "${LIVE:-0}" = 1 ] && echo LIVE || echo staging)"
psql "$DB" -X -q -v ON_ERROR_STOP=1 -v src="$SRC" <<SQL
BEGIN;
TRUNCATE bronze.ais_vessel;
\copy bronze.ais_vessel (mmsi, vessel_name, call_sign, imo, vessel_type, length_m, width_m, draft_m, transceiver, days_seen, first_seen, last_seen, last_lat, last_lon, files) FROM '$OUT' WITH (FORMAT csv, NULL '')

CREATE TEMP TABLE hull_uscg AS
SELECT DISTINCT ON (c.entity_id) c.entity_id AS hull, u.vessel_name, nullif(upper(trim(u.call_sign)), '') AS call_sign, u.length_ft
  FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id AND e.entity_type = 'hull' AND e.merged_into IS NULL
  JOIN bronze.uscg_vessel u ON ltrim(u.official_number, '0') = ltrim(c.value_text, '0')
 WHERE c.attribute = 'official_number' AND c.recorded_to IS NULL AND c.status <> 'rejected'
 ORDER BY c.entity_id, u.snapshot DESC;

CREATE TEMP TABLE ais_n AS
SELECT *, upper(regexp_replace(vessel_name, '[^A-Za-z0-9]', '', 'g')) AS nm, nullif(upper(trim(call_sign)), '') AS cs, length_m * 3.28084 AS len_ft
  FROM bronze.ais_vessel;
CREATE TEMP TABLE hull_n AS SELECT *, upper(regexp_replace(vessel_name, '[^A-Za-z0-9]', '', 'g')) AS nm FROM hull_uscg;

CREATE TEMP TABLE ais_match AS
SELECT h.hull, a.mmsi, 'ais:call_sign'::text AS how, a.vessel_name, a.call_sign, a.len_ft, a.width_m, a.draft_m, a.days_seen
  FROM hull_n h JOIN ais_n a ON a.cs = h.call_sign
 WHERE h.call_sign IN (SELECT cs FROM ais_n WHERE cs IS NOT NULL GROUP BY cs HAVING count(*) = 1)
   AND h.call_sign IN (SELECT call_sign FROM hull_n WHERE call_sign IS NOT NULL GROUP BY call_sign HAVING count(*) = 1);
-- name + length: every (hull, AIS) pair with the same name and a length within 25%; kept only when the pair is one-to-one
CREATE TEMP TABLE pair AS
SELECT h.hull, a.mmsi FROM hull_n h JOIN ais_n a ON a.nm = h.nm AND length(h.nm) >= 3
 WHERE a.vessel_type IN (36, 37) AND a.len_ft BETWEEN h.length_ft * 0.85 AND h.length_ft * 1.15;
INSERT INTO ais_match
SELECT p.hull, a.mmsi, 'ais:name+length', a.vessel_name, a.call_sign, a.len_ft, a.width_m, a.draft_m, a.days_seen
  FROM pair p JOIN ais_n a USING (mmsi)
 WHERE p.hull IN (SELECT hull FROM pair GROUP BY hull HAVING count(*) = 1)
   AND p.mmsi IN (SELECT mmsi FROM pair GROUP BY mmsi HAVING count(*) = 1)
   AND p.hull NOT IN (SELECT hull FROM ais_match) AND p.mmsi NOT IN (SELECT mmsi FROM ais_match);

SELECT set_config('nala.ais_src', :'src', false) \\gset
CREATE OR REPLACE FUNCTION pg_temp.propose(e uuid, a text, v jsonb, how text, nt text) RETURNS SETOF int LANGUAGE sql AS \$\$
  INSERT INTO core.claim (entity_id, attribute, value, asserted_by, asserted_kind, confidence, status, locator, note)
  SELECT e, a, v, how, 'agent', 'single_source', 'proposed', current_setting('nala.ais_src'), nt
   WHERE NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = e AND c.attribute = a AND c.recorded_to IS NULL
                      AND (c.status = 'accepted' OR c.value_text = v #>> '{}'))
  RETURNING 1 \$\$;

SELECT count(*) FILTER (WHERE a = 'mmsi') AS mmsi_proposed, count(*) FILTER (WHERE a = 'beam_ft') AS beam_proposed,
       count(*) FILTER (WHERE a = 'draft_max_ft') AS draft_proposed
  FROM (
    SELECT 'mmsi' AS a FROM ais_match m, pg_temp.propose(m.hull, 'mmsi', to_jsonb(m.mmsi), m.how,
           format('AIS: %s, call sign %s, %s ft, seen on %s day(s)', m.vessel_name, coalesce(m.call_sign, 'none'), round(m.len_ft), m.days_seen))
    UNION ALL
    SELECT 'beam_ft' FROM ais_match m, pg_temp.propose(m.hull, 'beam_ft', to_jsonb(round(m.width_m * 3.28084, 1)), m.how,
           format('AIS width %s m, as set in her AIS by owner/installer (MMSI %s)', m.width_m, m.mmsi))
     WHERE m.width_m BETWEEN 1.5 AND 12
    UNION ALL
    SELECT 'draft_max_ft' FROM ais_match m, pg_temp.propose(m.hull, 'draft_max_ft', to_jsonb(round(m.draft_m * 3.28084, 1)), m.how,
           format('AIS draft %s m, as set in her AIS by owner/installer (MMSI %s)', m.draft_m, m.mmsi))
     WHERE m.draft_m BETWEEN 0.5 AND 6
  ) p;
COMMIT;
SELECT count(*) AS ais_boats, count(*) FILTER (WHERE vessel_type IN (36, 37)) AS sail_or_pleasure FROM bronze.ais_vessel;
SQL
rm -f "$OUT"
