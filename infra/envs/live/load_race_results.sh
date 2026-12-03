#!/bin/bash
# Load published race results (CSV) and propose matches to our hulls (migration 57). BJ accepts them on the console's Races tab.
#   infra/envs/live/load_race_results.sh bronze_local/races/bermuda.csv          -> staging
#   LIVE=1 infra/envs/live/load_race_results.sh bronze_local/races/bermuda.csv   -> live (BJ's word)
# CSV columns: race,year,yacht,sail_no,design,division,place_div,place_all,finished,source
# Made from the published results (tools/race_pdf.py turns the bermudarace.com PDFs into this). No skippers or crew.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ "${LIVE:-0}" != 1 ] || mutate_guard "$@"   # SOP: backup before and after
cd "$ROOT"
[ -f "${1:-}" ] || die "usage: load_race_results.sh FILE.csv"
DB=$(admin_url "$([ "${LIVE:-0}" = 1 ] && echo nala || echo nala_stage)")
say "race results $1 -> $([ "${LIVE:-0}" = 1 ] && echo LIVE || echo staging)"
psql "$DB" -X -q -v ON_ERROR_STOP=1 <<SQL
BEGIN;
CREATE TEMP TABLE t (race text, year int, yacht text, sail_no text, design text, division text, place_div int, place_all int, finished boolean, source text);
\copy t FROM '$1' WITH (FORMAT csv, HEADER true, NULL '')
INSERT INTO bronze.race_result (race, year, yacht, sail_no, design, division, place_div, place_all, finished, source)
SELECT race, year, trim(yacht), nullif(trim(sail_no), ''), nullif(trim(design), ''), nullif(trim(division), ''), place_div, place_all, coalesce(finished, true), source FROM t
ON CONFLICT (race, year, yacht, sail_no) DO NOTHING;
SELECT gold.propose_race_matches() AS new_proposals;
SELECT count(*) AS results_on_file FROM bronze.race_result;
COMMIT;
SQL
