#!/bin/bash
# Load BJ's curated class traits (data/curation/design_traits.csv) into ref.design_trait for the Classic Buyer's Guide (/finder).
#   infra/envs/live/load_design_traits.sh           -> staging (nala_stage)
#   LIVE=1 infra/envs/live/load_design_traits.sh    -> live
# A row replaces that class's earlier value for the trait. Unknown class names are listed and skipped. Safe to re-run.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ "${LIVE:-0}" != 1 ] || mutate_guard "$@"   # SOP: backup before and after
cd "$ROOT"
DB=$(admin_url "$([ "${LIVE:-0}" = 1 ] && echo nala || echo nala_stage)")
TMP=$(mktemp -t traits).csv; grep -v '^#' data/curation/design_traits.csv > "$TMP"
psql "$DB" -X -q -v ON_ERROR_STOP=1 <<SQL
BEGIN;
CREATE TEMP TABLE t (design text, trait text, value text, source text);
\copy t FROM '$TMP' WITH (FORMAT csv, HEADER true)
SELECT 'unknown class: ' || t.design AS skipped FROM t LEFT JOIN gold.design_production g ON g.design = t.design WHERE g.design_id IS NULL;
INSERT INTO ref.design_trait (design_id, trait, value, source)
SELECT g.design_id, lower(trim(t.trait)), lower(trim(t.value)), t.source FROM t JOIN gold.design_production g ON g.design = t.design
ON CONFLICT (design_id, trait) DO UPDATE SET value = EXCLUDED.value, source = EXCLUDED.source, decided_by = CURRENT_USER, decided_at = now();
SELECT count(*) AS traits_on_file FROM ref.design_trait;
COMMIT;
SQL
rm -f "$TMP"
