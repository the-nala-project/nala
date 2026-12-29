-- The early Valiant 40s built by Uniflite, Bellingham, Washington, 1975-82, from the Coast Guard list (curator, Dec 14 2026: "Yes, add them").
-- 28 boats: 27 new, and BRICK HOUSE (574447), already on file from a broker, gets her registry facts instead of a second record.
-- Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Valiant 40' AND merged_into IS NULL) cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Valiant Yachts' AND merged_into IS NULL) yard;
DO $$ BEGIN IF (SELECT count(*) FROM k WHERE cls IS NOT NULL AND yard IS NOT NULL) <> 1 THEN RAISE EXCEPTION 'class or yard is missing'; END IF; END $$;
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT v.*, s.source_id AS src, CASE WHEN v.hin ~ '^UNF.{9}$' THEN v.hin WHEN v.hull_number ~ '^UNF.{9}$' THEN v.hull_number END AS full_hin,
       v.build_year AS yr, NULL::uuid AS hull
  FROM bronze.uscg_vessel v JOIN bronze.uscg_snapshot s ON s.snapshot = v.snapshot
 WHERE v.official_number IN ('570608','572809','571965','579618','584080','621789','574447','592978','590075','586247','586447','589659','590743','592192','592389','594615','596305','610555','611522','637740','631878','674036','635309','1102488','643769','661648','641714','647045')
   AND v.length_ft BETWEEN 39 AND 40.2 AND v.breadth_ft BETWEEN 12.2 AND 12.4 AND (v.builder ILIKE '%uniflite%' OR v.hin ILIKE 'UNF%') AND v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot);
DO $$ BEGIN IF (SELECT count(*) FROM b) <> 28 THEN RAISE EXCEPTION 'expected 28 boats'; END IF; END $$;
UPDATE b SET hull = (SELECT c.entity_id FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id AND e.merged_into IS NULL AND e.entity_type = 'hull'
                      WHERE c.attribute = 'official_number' AND c.value_text = b.official_number AND c.recorded_to IS NULL AND c.status <> 'rejected' LIMIT 1);
UPDATE b SET hull = (SELECT entity_id FROM core.entity WHERE label = 'BRICK HOUSE (Valiant 40 1976) [Curtis Stokes 2848645]' AND entity_type = 'hull' AND merged_into IS NULL) WHERE hull IS NULL AND official_number = '574447';
UPDATE b SET hull = gen_random_uuid() WHERE hull IS NULL;
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', format('%s (Valiant 40 %s) [USCG %s]', vessel_name, yr, official_number), 'curator:bj' FROM b
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_id = hull);
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, v, p, src, 'USCG VesselID ' || vessel_id, 'registry', 'registry', 'extractor:uscg-fleet-v1', 'agent', 'single_source', 'accepted', 'curator:bj', now(), 'Coast Guard record, snapshot ' || snapshot
  FROM b, LATERAL (VALUES
    ('official_number', to_jsonb(official_number), '(,)'::daterange), ('name', to_jsonb(vessel_name), daterange((snapshot || '-01')::date, NULL)),
    ('year_built', to_jsonb(yr), '(,)'::daterange), ('hin', to_jsonb(full_hin), '(,)'::daterange), ('call_sign', to_jsonb(call_sign), '(,)'::daterange),
    ('loa_ft', to_jsonb(length_ft), '(,)'::daterange), ('beam_ft', to_jsonb(breadth_ft), '(,)'::daterange),
    ('home_port', to_jsonb(hailing_port || ', ' || hailing_port_state), daterange((snapshot || '-01')::date, NULL)),
    ('uscg_status', to_jsonb('documented'::text), daterange((snapshot || '-01')::date, NULL))) f(a, v, p)
 WHERE v IS NOT NULL AND v <> 'null'::jsonb
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = hull AND x.attribute = a AND x.recorded_to IS NULL AND x.status = 'accepted');
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, src, 'USCG VesselID ' || vessel_id, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), 'registered about 39.9 ft by 12.3, built by Uniflite of Bellingham, Washington for Valiant: the Valiant 40'
  FROM b, k, LATERAL (VALUES (cls, 'instance_of_design'), (yard, 'hull_built_by')) l(t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = hull AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);

SELECT b.vessel_name, b.yr, b.official_number, e.label FROM b JOIN core.entity e ON e.entity_id = b.hull ORDER BY 2, 1;
SELECT count(*) AS valiant_40s FROM k JOIN core.relationship r ON r.to_entity = cls AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted';
COMMIT;
