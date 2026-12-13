-- Powerboat classes filed under sail, found Dec 13 2026 after BJ caught the Sabre 53.
-- Only adds the mark "power"; no boat moves class, nothing deleted. Safe to run twice.
-- Every name here is a powerboat by its own model name. Alerion Express 38 is a sailboat and is left alone.
\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE pw ON COMMIT DROP AS
SELECT e.entity_id, e.label FROM core.entity e
 WHERE e.entity_type='design' AND e.merged_into IS NULL AND gold.design_kind(e.entity_id)='sail'
   AND e.label ~ '^(Grand Banks .*Eastbay|Hinckley (Picnic Boat|Runabout|Talaria)|Hunt Yachts .*Flybridge|Palm Beach Motor Yachts|Alden 52 Salon Express|Lyman-Morse 38 Express|Morris 30 Commuter Launch|Nordhavn 35 Coastal Pilot)'
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id=e.entity_id AND x.attribute='vessel_type' AND x.recorded_to IS NULL AND x.status='accepted');
INSERT INTO core.claim (entity_id,attribute,value,basis,asserted_by,asserted_kind,confidence,status,decided_by,decided_at,decision_reason,accepted_at)
SELECT entity_id,'vessel_type','"power"'::jsonb,'curator_observed','curator:bj','curator','curator_observed','accepted','curator:bj',now(),
       'Powerboat by its model name, was filed under sail (Dec 13 2026)',now() FROM pw;
SELECT label, gold.design_kind(entity_id) AS now_kind FROM pw ORDER BY 1;
COMMIT;
