#!/bin/bash
# Load AIS position history (bronze.ais_position, migration 51) from tools/ais_positions.py output.
#   infra/envs/live/load_ais_positions.sh FILE.csv [more.csv]          -> staging (nala_stage)
#   LIVE=1 infra/envs/live/load_ais_positions.sh FILE.csv [more.csv]   -> live
# Upserts by (mmsi, day): safe to re-run. Then prints how many days / distinct night spots our boats have.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ "${LIVE:-0}" != 1 ] || mutate_guard "$@"   # SOP: backup before and after
cd "$ROOT"
[ $# -ge 1 ] || die "give the CSV file(s) from tools/ais_positions.py"
DB=$(admin_url "$([ "${LIVE:-0}" = 1 ] && echo nala || echo nala_stage)")
say "AIS positions -> $([ "${LIVE:-0}" = 1 ] && echo LIVE || echo staging)"
for f in "$@"; do
psql "$DB" -X -q -v ON_ERROR_STOP=1 <<SQL
BEGIN;
SET LOCAL timezone = 'UTC';   -- NOAA times are UTC
CREATE TEMP TABLE p (LIKE bronze.ais_position) ON COMMIT DROP;
\copy p (mmsi, day, fixes, first_at, first_lat, first_lon, last_at, last_lat, last_lon, night_lat, night_lon, max_sog, ours) FROM '$f' WITH (FORMAT csv)
INSERT INTO bronze.ais_position SELECT * FROM p WHERE mmsi ~ '^[0-9]{9}$'   -- some sets broadcast junk MMSIs
ON CONFLICT (mmsi, day) DO UPDATE SET fixes = EXCLUDED.fixes, first_at = EXCLUDED.first_at, first_lat = EXCLUDED.first_lat,
  first_lon = EXCLUDED.first_lon, last_at = EXCLUDED.last_at, last_lat = EXCLUDED.last_lat, last_lon = EXCLUDED.last_lon,
  night_lat = EXCLUDED.night_lat, night_lon = EXCLUDED.night_lon, max_sog = EXCLUDED.max_sog, ours = EXCLUDED.ours;
COMMIT;
SQL
done
psql "$DB" -X -c "SELECT count(*) AS rows, count(DISTINCT mmsi) AS boats, count(DISTINCT mmsi) FILTER (WHERE ours) AS our_boats,
  min(day), max(day) FROM bronze.ais_position"
