-- The four Ted Hood 51s (curator, Dec 13 2026: "Yes, add them"). One class, Little Harbor 51, also sold as the Ted Hood 51.
--   hull 1 TUMBLEHOME 1995, 2 3/4 TIME 1996, 3 ZEPHYRUS 1996, 4 SIRENA BELLA II 1997 (Coast Guard list, Ted Hood Yacht Builders)
--   TUMBLEHOME's two broker entries become one boat; "Little Harbor 51" and "Little Harbor 51 Pilothouse" become one class,
--   keeping the designer, figures and film. /class/little-harbor-51-pilothouse opens it through RENAMED: release that code first.
-- PATIENCE (her film, 1997) is very likely hull 4 under her old name: not proven, so her film is on the class only.
-- Append-only, nothing deleted. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT 'b1e7eba5-f506-41e3-8b29-247ac974a88f'::uuid cls, '8a9c28a1-a9c7-4c2b-92fb-5632e83b6fbc'::uuid cls_dup,
       '8b382516-e66d-416c-b702-657bbb32ca0a'::uuid tum, 'a7569426-22b8-45e9-b90c-82078b59a04c'::uuid tum_dup,
       'ffa261e6-a5ce-47c2-9d52-afbb68e571dc'::uuid eng, '5b8f6942-8350-4c5c-ab4b-7a93bcc58aa6'::uuid eng_dup,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Little Harbor' AND merged_into IS NULL) yard;
DO $$ BEGIN
  IF (SELECT yard IS NULL FROM k) OR (SELECT count(*) FROM core.entity, k WHERE entity_id IN (cls, cls_dup, tum, tum_dup)) <> 4
     OR EXISTS (SELECT 1 FROM core.entity, k WHERE entity_id IN (cls, tum) AND merged_into IS NOT NULL)
  THEN RAISE EXCEPTION 'a class, a boat or the yard is missing'; END IF;
END $$;

-- 1. one Tumblehome, one class
SELECT core.merge_entity(tum_dup, tum, 'curator:bj', 'the same boat, listed by two brokers') FROM k JOIN core.entity e ON e.entity_id = tum_dup AND e.merged_into IS NULL;
SELECT core.merge_entity(eng_dup, eng, 'curator:bj', 'the same engine, from two brokers') FROM k
  JOIN core.entity e ON e.entity_id = eng_dup AND e.merged_into IS NULL JOIN core.entity s ON s.entity_id = eng AND s.merged_into IS NULL;
SELECT core.merge_entity(cls_dup, cls, 'curator:bj', 'all four 51s are the one pilothouse design') FROM k JOIN core.entity e ON e.entity_id = cls_dup AND e.merged_into IS NULL;
UPDATE core.entity SET label = 'Little Harbor 51' FROM k WHERE entity_id = cls AND label <> 'Little Harbor 51';
UPDATE core.entity SET label = 'Tumblehome (Little Harbor 51 1995) [USCG 1038094]' FROM k WHERE entity_id = tum AND label <> 'Tumblehome (Little Harbor 51 1995) [USCG 1038094]';
UPDATE core.claim c SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = 'curator:bj', decided_at = clock_timestamp(),
       decision_reason = 'one class for all four 51s' FROM k
 WHERE c.entity_id = cls AND c.attribute = 'design_name' AND c.recorded_to IS NULL AND c.value_text = 'Little Harbor 51 Pilothouse';
UPDATE core.claim c SET status = 'accepted', decided_by = 'curator:bj', decided_at = clock_timestamp(), accepted_at = clock_timestamp() FROM k
 WHERE c.entity_id = cls AND c.attribute = 'design_name' AND c.recorded_to IS NULL AND c.value_text = 'Little Harbor 51' AND c.status = 'proposed';
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT cls, yard, 'built_by', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), 'Ted Hood Yacht Builders, the Little Harbor yard' FROM k
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = cls AND x.rel_type = 'built_by' AND x.recorded_to IS NULL);

-- 2. the Coast Guard record of each of the four
CREATE TEMP TABLE four ON COMMIT DROP AS
SELECT v.*, s.source_id AS src, v.official_number = '1038094' AS is_tum,
       coalesce(v.hin, v.hull_number) AS full_hin, NULL::uuid AS hull
  FROM bronze.uscg_vessel v JOIN bronze.uscg_snapshot s ON s.snapshot = v.snapshot
 WHERE v.official_number IN ('1038094', '1041572', '1046212', '1053144') AND v.builder = 'TED HOOD YACHT BUILDERS'
   AND v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot);
DO $$ BEGIN IF (SELECT count(*) FROM four) <> 4 THEN RAISE EXCEPTION 'expected the four Hood 51s'; END IF; END $$;
UPDATE four f SET hull = (SELECT c.entity_id FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id AND e.merged_into IS NULL AND e.entity_type = 'hull'
                           WHERE c.attribute = 'official_number' AND c.value_text = f.official_number AND c.recorded_to IS NULL AND c.status <> 'rejected' LIMIT 1);
UPDATE four SET hull = k.tum FROM k WHERE is_tum AND hull IS NULL;
UPDATE four SET hull = gen_random_uuid() WHERE hull IS NULL;
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', format('%s (Little Harbor 51 %s) [USCG %s]', vessel_name, build_year, official_number), 'curator:bj' FROM four
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_id = hull);
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, v, p, src, 'USCG VesselID ' || vessel_id, 'registry', 'registry', 'extractor:uscg-fleet-v1', 'agent', 'single_source', 'accepted', 'curator:bj', now(),
       'Coast Guard record, snapshot ' || snapshot
  FROM four, LATERAL (VALUES
    ('official_number', to_jsonb(official_number), '(,)'::daterange),
    ('name',        to_jsonb(vessel_name), daterange((snapshot || '-01')::date, NULL)),
    ('year_built',  to_jsonb(build_year),  '(,)'::daterange),
    ('hin',         to_jsonb(full_hin),    '(,)'::daterange),
    ('call_sign',   to_jsonb(call_sign),   '(,)'::daterange),
    ('loa_ft',      to_jsonb(length_ft),   '(,)'::daterange),
    ('beam_ft',     to_jsonb(breadth_ft),  '(,)'::daterange),
    ('home_port',   to_jsonb(hailing_port || ', ' || hailing_port_state), daterange((snapshot || '-01')::date, NULL)),
    ('uscg_status', to_jsonb('documented'::text), daterange((snapshot || '-01')::date, NULL))) f(a, v, p)
 WHERE v IS NOT NULL AND v <> 'null'::jsonb
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = hull AND x.attribute = a AND x.recorded_to IS NULL AND x.status = 'accepted');
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, src, 'USCG VesselID ' || vessel_id, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), 'Ted Hood Yacht Builders, hull ' || full_hin
  FROM four, k, LATERAL (VALUES (cls, 'instance_of_design'), (yard, 'hull_built_by')) l(t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = hull AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
-- a broker rounded Tumblehome to 51 feet; the Coast Guard and the other broker both say 51.9
UPDATE core.claim c SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = 'curator:bj', decided_at = clock_timestamp(),
       decision_reason = 'rounded by the broker; registered length is 51.9' FROM k
 WHERE c.entity_id = tum AND c.attribute = 'loa_ft' AND c.value_num = 51.0 AND c.recorded_to IS NULL;

-- 3. the film, on the class
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, 'https://www.youtube.com/watch?v=CAeLc-ezX6U', 'East Coast Yacht Sales', 'PATIENCE, 1997 Ted Hood 51: a walk through a bluewater cruiser [SOLD]', 0 FROM k
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = cls AND v.url LIKE '%CAeLc-ezX6U%');

-- the film already on the class names its boat: 3/4 TIME, 1996, hull 2. On her own record too.
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
SELECT hull, 'https://www.youtube.com/watch?v=YxhX4F2h4cc', 'East Coast Yacht Sales', 'Ted Hood Designed Bluewater Cruiser For Sale [SOLD]  | 1996 Little Harbor 51 Pilothouse',
       'The film''s own description names 3/4 Time, 1996 Little Harbor 51 (curator, Dec 13 2026)' FROM four
 WHERE official_number = '1041572' AND NOT EXISTS (SELECT 1 FROM gold.hull_video v WHERE v.hull_id = hull AND v.url LIKE '%YxhX4F2h4cc%');

SELECT d.label AS class, h.label AS boat, c.attribute, c.value_text, c.status FROM k JOIN core.entity d ON d.entity_id = cls
  JOIN core.relationship r ON r.to_entity = cls AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL JOIN core.entity h ON h.entity_id = r.from_entity
  JOIN core.claim c ON c.entity_id = h.entity_id AND c.attribute IN ('loa_ft', 'beam_ft', 'hin') AND c.recorded_to IS NULL ORDER BY 2, 3;
COMMIT;
