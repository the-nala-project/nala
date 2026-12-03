#!/bin/bash
# Class figures from what we already hold (BJ Dec 2: "fill in the specs on the dossiers"), for every class that has no
# published figure yet (data/curation/design_specs.csv always wins):
#   beam and length overall  = the median of the boats registered with the U.S. Coast Guard in the class's main size group
#                              (ref.design_cluster, 3+ boats)
#   draft, waterline, displacement, ballast, sail area = the median of her sister hulls' own records (listings), 3+ sisters
#   hull material            = what most sisters' records say (3+ sisters, 60%+ agree)
# Each figure is a claim on the class (asserted_by computed:class_figures), cited in words ("median of 89 registered boats").
# A dossier shows a hull's own figure first, the class figure only when she has none. Safe to re-run (replaces the last run).
#   infra/envs/live/class_figures.sh           -> staging (nala_stage)
#   LIVE=1 infra/envs/live/class_figures.sh    -> live (only on BJ's word)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ "${LIVE:-0}" != 1 ] || mutate_guard "$@"   # SOP: backup before and after
cd "$ROOT"
DB=$(admin_url "$([ "${LIVE:-0}" = 1 ] && echo nala || echo nala_stage)")
psql "$DB" -X -q -v ON_ERROR_STOP=1 <<'SQL'
BEGIN;
UPDATE core.claim SET recorded_to = clock_timestamp(), status = 'superseded'
 WHERE asserted_by = 'computed:class_figures' AND recorded_to IS NULL;

CREATE TEMP TABLE fig (design_id uuid, attr text, val jsonb, src text);

-- 1. USCG size group: beam and length
INSERT INTO fig
SELECT DISTINCT ON (c.design_id, a.attr) c.design_id, a.attr, to_jsonb(round(a.v::numeric, 2)),
       format('median of %s boats registered with the U.S. Coast Guard', c.boats)
  FROM ref.design_cluster c
 CROSS JOIN LATERAL (VALUES ('beam_ft', c.median_beam), ('loa_ft', c.median_len)) a(attr, v)
 WHERE c.design_id IS NOT NULL AND c.boats >= 3 AND a.v IS NOT NULL AND a.v > 0
 ORDER BY c.design_id, a.attr, c.boats DESC;

-- 2. sister hulls' own records
WITH sis AS (
  SELECT r.to_entity design_id, r.from_entity hull FROM core.relationship r
   WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted'),
v AS (
  SELECT s.design_id, c.attribute attr, c.value_num n, c.value_text t FROM sis s
    JOIN core.claim c ON c.entity_id = s.hull AND c.recorded_to IS NULL AND c.status IN ('accepted', 'proposed')
   WHERE c.attribute IN ('draft_max_ft', 'lwl_ft', 'displacement_lb', 'ballast_lb', 'sail_area_sqft', 'hull_material'))
INSERT INTO fig
SELECT design_id, attr, to_jsonb(round((percentile_cont(0.5) WITHIN GROUP (ORDER BY n))::numeric, CASE WHEN attr LIKE '%\_ft' THEN 2 ELSE 0 END)),
       format('median of %s sister boats'' records', count(*))
  FROM v WHERE n IS NOT NULL AND n > 0 AND attr <> 'hull_material' GROUP BY design_id, attr HAVING count(*) >= 3;
INSERT INTO fig
SELECT design_id, 'hull_material', to_jsonb(initcap(t)), format('%s of %s sister boats'' records', k, tot)
  FROM (SELECT design_id, lower(t) t, count(*) k, sum(count(*)) OVER (PARTITION BY design_id) tot,
               row_number() OVER (PARTITION BY design_id ORDER BY count(*) DESC) rk
          FROM (SELECT s.design_id, c.value_text t FROM core.relationship r
                  JOIN core.claim c ON c.entity_id = r.from_entity AND c.attribute = 'hull_material' AND c.recorded_to IS NULL AND c.status IN ('accepted','proposed')
                  CROSS JOIN LATERAL (SELECT r.to_entity design_id) s
                 WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted') x
         GROUP BY design_id, lower(t)) m
 WHERE rk = 1 AND tot >= 3 AND k >= 0.6 * tot;

-- only where the class has no published (or other accepted) figure
INSERT INTO core.claim (entity_id, attribute, value, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at, note)
SELECT f.design_id, f.attr, f.val, f.src, 'computed', 'class_proxy', 'computed:class_figures', 'system', 'proxy', 'accepted',
       'computed:class_figures', now(), 'class figure from our own records (infra/envs/live/class_figures.sh)', now(), f.src
  FROM fig f JOIN core.entity d ON d.entity_id = f.design_id AND d.merged_into IS NULL
 WHERE NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = f.design_id AND c.attribute = f.attr AND c.recorded_to IS NULL AND c.status = 'accepted');

SELECT attribute, count(*) AS classes FROM core.claim WHERE asserted_by = 'computed:class_figures' AND recorded_to IS NULL GROUP BY 1 ORDER BY 2 DESC;
COMMIT;
SQL
