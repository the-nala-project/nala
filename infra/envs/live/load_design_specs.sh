#!/bin/bash
# Load published CLASS specs (data/curation/design_specs.csv) as accepted claims on the class (basis 'designed', source cited).
# A hull's dossier shows its own figure when it has one, else the class figure, marked "class figure".
#   infra/envs/live/load_design_specs.sh           -> staging (nala_stage)
#   LIVE=1 infra/envs/live/load_design_specs.sh    -> live (only on BJ's word)
# A row retires that class's earlier loaded value for the spec. Unknown class names are listed and skipped. Safe to re-run.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ "${LIVE:-0}" != 1 ] || mutate_guard "$@"   # SOP: backup before and after
cd "$ROOT"
DB=$(admin_url "$([ "${LIVE:-0}" = 1 ] && echo nala || echo nala_stage)")
TMP=$(mktemp -t specs).csv; grep -v '^#' data/curation/design_specs.csv > "$TMP"
psql "$DB" -X -q -v ON_ERROR_STOP=1 <<SQL
BEGIN;
CREATE TEMP TABLE t (design text, attribute text, value text, source text);
\copy t FROM '$TMP' WITH (FORMAT csv, HEADER true)
SELECT 'unknown class: ' || t.design AS skipped FROM t
 WHERE NOT EXISTS (SELECT 1 FROM core.entity d WHERE d.entity_type = 'design' AND d.label = t.design AND d.merged_into IS NULL);
CREATE TEMP TABLE n AS
SELECT d.entity_id, trim(t.attribute) attr,
       CASE WHEN trim(t.value) ~ '^[0-9]+(\.[0-9]+)?$' THEN to_jsonb(trim(t.value)::numeric) ELSE to_jsonb(trim(t.value)) END val, t.source
  FROM t JOIN core.entity d ON d.entity_type = 'design' AND d.label = t.design AND d.merged_into IS NULL;
-- retire the earlier class figure only when it changed
UPDATE core.claim c SET recorded_to = clock_timestamp(), status = 'superseded'
  FROM n WHERE c.entity_id = n.entity_id AND c.attribute = n.attr AND c.recorded_to IS NULL AND c.asserted_by = 'curation:design_specs'
   AND (c.value <> n.val OR coalesce(c.locator, '') <> n.source);
INSERT INTO core.claim (entity_id, attribute, value, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at, note)
SELECT n.entity_id, n.attr, n.val, n.source, 'text', 'designed', 'curation:design_specs', 'curator', 'single_source', 'accepted',
       'curation:design_specs', now(), 'published class spec (data/curation/design_specs.csv)', now(), 'class figure: ' || n.source
  FROM n WHERE NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = n.entity_id AND c.attribute = n.attr AND c.recorded_to IS NULL
                              AND c.status = 'accepted');
SELECT count(*) AS class_specs_on_file FROM core.claim WHERE asserted_by = 'curation:design_specs' AND recorded_to IS NULL;
COMMIT;
SQL
rm -f "$TMP"
