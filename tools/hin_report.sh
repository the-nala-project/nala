#!/bin/bash
# Hull-number (HIN) decoder report, READ-ONLY: which classes the hull numbers back up, contradict or split.
#   tools/hin_report.sh [nala_stage|nala]     writes research/hin/
set -euo pipefail
cd "$(dirname "$0")/.."
. infra/envs/live/lib.sh
export PGOPTIONS='-c default_transaction_read_only=on -c statement_timeout=240000'
T=$(mktemp); trap 'rm -f "$T"' EXIT
psql "$(admin_url "${1:-nala_stage}")" -X -q --csv -c "
WITH l AS (SELECT r.from_entity AS h, d.label AS cls, (SELECT min(p.label) FROM core.relationship b JOIN core.entity p ON p.entity_id = b.to_entity
             WHERE b.from_entity = d.entity_id AND b.rel_type = 'built_by' AND b.status = 'accepted' AND b.recorded_to IS NULL) AS yard,
             max(v.length_ft::text) AS len, max(v.breadth_ft::text) AS br, max(v.hin) AS rhin, max(v.vessel_name) AS rname
             , max(v.build_year::text) AS ry
      FROM core.relationship r JOIN core.entity d ON d.entity_id = r.to_entity AND d.entity_type = 'design' AND d.merged_into IS NULL
      LEFT JOIN bronze.uscg_vessel v ON r.locator = 'USCG VesselID ' || v.vessel_id
     WHERE r.rel_type = 'instance_of_design' AND r.status = 'accepted' AND r.recorded_to IS NULL GROUP BY 1, 2, d.entity_id)
SELECT l.h AS hull, l.cls, l.yard, l.len, l.br, coalesce(l.rname, (SELECT min(value_text) FROM core.claim c WHERE c.entity_id = l.h AND c.attribute = 'name' AND c.status = 'accepted' AND c.recorded_to IS NULL)) AS name,
  coalesce((SELECT min(value_num)::int::text FROM core.claim c WHERE c.entity_id = l.h AND c.attribute = 'year_built' AND c.status = 'accepted' AND c.recorded_to IS NULL), l.ry) AS year,
  coalesce((SELECT min(value_text) FROM core.claim c WHERE c.entity_id = l.h AND c.attribute = 'hin' AND c.status = 'accepted' AND c.recorded_to IS NULL), l.rhin) AS hin
FROM l" > "$T"
python3 -I tools/hin_report.py "$T" research/hin "${1:-nala_stage}"
