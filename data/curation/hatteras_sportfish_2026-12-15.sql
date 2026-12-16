-- Hatteras lengths that are mostly convertibles, marked as sport fishermen (BJ Dec 15 2026). Only adds marks; no boat changes class, nothing is deleted. Safe to run twice.
-- Evidence: the builder's own hull numbers on our boats (36C = 36 Convertible, 53MY = 53 Motor Yacht). At least 3 in 4 of the readable ones are convertibles.
-- Left alone, mixed: 35, 38, 39, 40, 41, 43, 51, 53, 61. Mostly motor yachts and long range cruisers: 48, 49, 58, 59. Too few readable numbers: the rest.
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO core.claim (entity_id,attribute,value,basis,asserted_by,asserted_kind,confidence,status,decided_by,decided_at,decision_reason,accepted_at)
SELECT d.entity_id,'power_style','"sportfisherman"'::jsonb,'curator_observed','curator:bj','curator','curator_observed','accepted','curator:bj',now(),
       'Mostly convertibles by the builder''s hull numbers (BJ Dec 15 2026)',now()
  FROM core.entity d
 WHERE d.entity_type='design' AND d.merged_into IS NULL
   AND d.label IN ('Hatteras 36','Hatteras 37','Hatteras 42','Hatteras 44','Hatteras 45','Hatteras 46','Hatteras 50','Hatteras 52','Hatteras 56')
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id=d.entity_id AND x.attribute='power_style' AND x.recorded_to IS NULL AND x.status='accepted');
SELECT d.label, c.value_text FROM core.entity d JOIN core.claim c ON c.entity_id=d.entity_id AND c.attribute='power_style' AND c.recorded_to IS NULL AND c.status='accepted'
 WHERE d.entity_type='design' AND starts_with(d.label,'Hatteras ') ORDER BY 1;
COMMIT;
