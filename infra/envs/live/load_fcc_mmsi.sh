#!/bin/bash
# PROPOSE MMSIs from FCC ship station licenses (public weekly bulk file https://data.fcc.gov/download/pub/uls/complete/l_ship.zip).
#   infra/envs/live/load_fcc_mmsi.sh            -> staging (nala_stage)
#   LIVE=1 infra/envs/live/load_fcc_mmsi.sh     -> live
# Download first:  curl -o bronze_local/fcc/dl/l_ship.zip https://data.fcc.gov/download/pub/uls/complete/l_ship.zip
# Match: the license's USCG official number = the hull's official_number claim (near certain). Per hull: the one MMSI on her
# ACTIVE license(s); with no active license, the MMSI of her latest license (MMSIs stay with the boat after a license lapses).
# Skipped: hulls whose active licenses name two MMSIs, and an MMSI that would go to two hulls.
# Never read: the licensee (a person). Proposed only, never twice; one that DIFFERS from an accepted MMSI says so in its note
# (BJ: accepting it replaces the old value). BJ decides on the console's AIS tab. Safe to re-run.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ "${LIVE:-0}" != 1 ] || mutate_guard "$@"   # SOP: backup before and after
cd "$ROOT"
[ -f bronze_local/fcc/dl/l_ship.zip ] || die "no bronze_local/fcc/dl/l_ship.zip (see the curl line at the top)"
DB=$(admin_url "$([ "${LIVE:-0}" = 1 ] && echo nala || echo nala_stage)")
OUT=$(mktemp -t fcc).csv
python3 -I tools/fcc_ships.py bronze_local/fcc/dl/l_ship.zip "$OUT"
SRC="FCC ULS ship station licenses (l_ship.zip, $(date -r bronze_local/fcc/dl/l_ship.zip +%Y-%m-%d))"
say "FCC MMSIs -> $([ "${LIVE:-0}" = 1 ] && echo LIVE || echo staging)"
psql "$DB" -X -q -v ON_ERROR_STOP=1 -v src="$SRC" <<SQL
BEGIN;
CREATE TEMP TABLE lic (official_number text, mmsi text, call_sign text, vessel_name text, status text,
                       granted date, expires date, uls_id text);
\copy lic FROM '$OUT' WITH (FORMAT csv, NULL '')

CREATE TEMP TABLE cand AS
SELECT DISTINCT c.entity_id AS hull, l.*
  FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id AND e.entity_type = 'hull' AND e.merged_into IS NULL
  JOIN lic l ON l.official_number = ltrim(c.value_text, '0')
 WHERE c.attribute = 'official_number' AND c.recorded_to IS NULL AND c.status <> 'rejected';

-- per hull: the one MMSI of her active license(s), else the MMSI of her latest license
CREATE TEMP TABLE pick AS
SELECT DISTINCT ON (hull) hull, mmsi, call_sign, vessel_name, status, granted, expires
  FROM cand
 WHERE hull NOT IN (SELECT hull FROM cand WHERE status = 'A' GROUP BY hull HAVING count(DISTINCT mmsi) > 1)
 ORDER BY hull, status = 'A' DESC, granted DESC NULLS LAST;
DELETE FROM pick WHERE mmsi IN (SELECT mmsi FROM pick GROUP BY mmsi HAVING count(*) > 1);

SELECT set_config('nala.fcc_src', :'src', false) \\gset
WITH todo AS (
  SELECT p.*, acc.value_text AS acc_mmsi, acc.asserted_by AS acc_by FROM pick p
    LEFT JOIN LATERAL (SELECT value_text, asserted_by FROM core.claim a WHERE a.entity_id = p.hull AND a.attribute = 'mmsi'
                        AND a.status = 'accepted' AND a.recorded_to IS NULL LIMIT 1) acc ON true
   WHERE NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = p.hull AND c.attribute = 'mmsi' AND c.recorded_to IS NULL
                      AND c.value_text = p.mmsi)
), ins AS (
  INSERT INTO core.claim (entity_id, attribute, value, asserted_by, asserted_kind, confidence, status, locator, note)
  SELECT hull, 'mmsi', to_jsonb(mmsi), 'fcc:ship_license', 'agent', 'single_source', 'proposed', current_setting('nala.fcc_src'),
         concat_ws('; ',
           CASE WHEN acc_mmsi IS NOT NULL THEN format('DIFFERS from the accepted %s (%s)', acc_mmsi, acc_by) END,
           format('FCC license %s (vessel %s), %s %s', coalesce(call_sign, '?'), coalesce(vessel_name, '?'),
                  CASE status WHEN 'A' THEN 'active' WHEN 'E' THEN 'expired' WHEN 'C' THEN 'cancelled' WHEN 'T' THEN 'terminated' ELSE status END,
                  CASE WHEN status = 'A' THEN 'to ' || expires ELSE 'granted ' || granted END))
    FROM todo
  RETURNING note
)
SELECT count(*) AS proposed, count(*) FILTER (WHERE note LIKE 'DIFFERS%') AS differs_from_accepted FROM ins;
COMMIT;
SQL
rm -f "$OUT"
