-- Boats BJ caught under "Other yards" on /sail (Dec 15 2026). Only adds marks; no boat changes class, nothing is deleted. Safe to run twice.
-- 1. Powerboats filed under sail: Back Cove 37 and Grand Banks 64 Aleutian (trawler).
-- 2. Their yards, and Gozzard and Hylas. Only the boats BJ named.
-- 3. The 1999 rule: a class whose every boat is 2000 or later is a post-millennial class.
\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE f(design text, yard text, style text) ON COMMIT DROP;
INSERT INTO f VALUES
 ('Back Cove 37','Back Cove Yachts','downeast'),
 ('Grand Banks 64 Aleutian RP','Grand Banks','trawler'),
 ('Gozzard 37A','Gozzard Yachts',NULL), ('Gozzard 37A (2000 on)','Gozzard Yachts',NULL), ('Gozzard 44','Gozzard Yachts',NULL),
 ('Hylas 46','Hylas',NULL), ('Hylas 49','Hylas',NULL), ('Hylas 49 (2000 on)','Hylas',NULL), ('Hylas 51','Hylas',NULL), ('Hylas 54','Hylas',NULL),
 ('Hylas 54 Center Cockpit','Hylas',NULL), ('Hylas 56','Hylas',NULL), ('Hylas 63','Hylas',NULL), ('Hylas 70','Hylas',NULL), ('Hylas H46','Hylas',NULL);
CREATE TEMP TABLE t ON COMMIT DROP AS
SELECT f.*, d.entity_id AS did, p.entity_id AS pid FROM f
  LEFT JOIN core.entity d ON d.entity_type='design' AND d.merged_into IS NULL AND d.label=f.design
  LEFT JOIN core.entity p ON p.entity_type='party' AND p.merged_into IS NULL AND p.label=f.yard;
SELECT 'NOT ON FILE' AS note, design, yard FROM t WHERE did IS NULL OR pid IS NULL;
INSERT INTO core.claim (entity_id,attribute,value,basis,asserted_by,asserted_kind,confidence,status,decided_by,decided_at,decision_reason,accepted_at)
SELECT t.did, a.attribute, to_jsonb(a.val), 'curator_observed','curator:bj','curator','curator_observed','accepted','curator:bj',now(),
       'Powerboat, was filed under sail (BJ Dec 15 2026)',now()
  FROM t CROSS JOIN LATERAL (VALUES ('vessel_type','power'), ('power_style',t.style)) a(attribute,val)
 WHERE t.style IS NOT NULL AND t.did IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id=t.did AND x.attribute=a.attribute AND x.recorded_to IS NULL AND x.status='accepted');
INSERT INTO core.relationship (from_entity,to_entity,rel_type,asserted_by,asserted_kind,confidence,status,decided_by,decided_at,note)
SELECT did,pid,'built_by','curator:bj','curator','single_source','accepted','curator:bj',now(),'Listed under her yard, not "Other yards" (BJ Dec 15 2026)'
  FROM t WHERE did IS NOT NULL AND pid IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity=t.did AND r.rel_type='built_by' AND r.recorded_to IS NULL AND r.status='accepted');
INSERT INTO core.claim (entity_id,attribute,value,valid_period,basis,asserted_by,asserted_kind,confidence,status,decided_by,decided_at,accepted_at,note)
SELECT t.did,'design_era','"modern"'::jsonb,daterange(current_date,NULL),'curator_observed','rule:1999-split','curator','curator_observed','accepted','curator:bj',now(),now(),
       'every boat on file was built in 2000 or later'
  FROM t WHERE t.design IN ('Back Cove 37','Grand Banks 64 Aleutian RP') AND t.did IS NOT NULL AND NOT gold.is_modern(t.did)
   AND NOT EXISTS (SELECT 1 FROM core.relationship r LEFT JOIN core.claim y ON y.entity_id=r.from_entity AND y.attribute='year_built' AND y.recorded_to IS NULL AND y.status='accepted'
                    WHERE r.to_entity=t.did AND r.rel_type='instance_of_design' AND r.recorded_to IS NULL AND r.status='accepted' AND coalesce(y.value_num,0) < 2000);
SELECT t.design, gold.design_kind(t.did) AS kind, gold.is_modern(t.did) AS from_2000, p.label AS yard
  FROM t JOIN core.relationship r ON r.from_entity=t.did AND r.rel_type='built_by' AND r.recorded_to IS NULL AND r.status='accepted'
  JOIN core.entity p ON p.entity_id=r.to_entity ORDER BY 2,1;
COMMIT;
