-- BJ Dec 16 2026: "we definitely want the concordias designer builder class." The Concordia 39 and 41, Ray Hunt design for the
-- Concordia Company, built by Casey, Lawley and Abeking & Rasmussen, and the boats. Adds only; rerunnable.
-- Boats: matched by name and year between the Coast Guard file and the owners' directory at concordiaboats.com/yawls, builder
-- Abeking & Rasmussen or Casey. Owner names in the directory are private and are not taken.
-- SNOW FALCON (No. 84): the directory says 41 ft, the Coast Guard 39.8. Her class link goes in as proposed, for BJ.
\set ON_ERROR_STOP on
BEGIN;

-- 1. sources, builders, classes
CREATE TEMP TABLE s (tag text, url text, title text, pub text) ON COMMIT DROP;
INSERT INTO s VALUES
  ('CON-DIRECTORY', 'https://www.concordiaboats.com/yawls', 'Directory: Concordia Yawls & Sloops, No. 1-104', 'Concordia Company'),
  ('WIKI-CONCORDIA', 'https://en.wikipedia.org/wiki/Concordia_yawl', 'Concordia yawl', 'Wikipedia'),
  ('SAIL-CONCORDIA', 'https://sailmagazine.com/cruising/a-phoenix-like-concordia/', 'A Phoenix-like Concordia', 'SAIL'),
  ('ABW-CONCORDIA41', 'https://www.artisanboatworks.com/boat/1964-concordia-41-yawl/', 'Concordia 41 listing, hull 53', 'Artisan Boatworks'),
  ('MYSTIC-CONCORDIA', 'https://research.mysticseaport.org/?p=1783', 'Records of Concordia Company', 'Mystic Seaport Museum');
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tag, 'press', url, title, pub, 'YELLOW_OK', now() FROM s WHERE NOT EXISTS (SELECT 1 FROM bronze.source b WHERE b.url = s.url);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('party', 'Abeking & Rasmussen'), ('party', 'Casey Boat Building'), ('party', 'George Lawley & Son'),
                                       ('design', 'Concordia 39'), ('design', 'Concordia 41')) v(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = t AND e.label = l AND e.merged_into IS NULL);
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Concordia 39' AND merged_into IS NULL) AS c39,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Concordia 41' AND merged_into IS NULL) AS c41,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Abeking & Rasmussen' AND merged_into IS NULL) AS ar,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Casey Boat Building' AND merged_into IS NULL) AS cy,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'George Lawley & Son' AND merged_into IS NULL) AS lw,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'C. Raymond Hunt Associates' AND merged_into IS NULL) AS rh,
       (SELECT min(b.source_id) FROM bronze.source b JOIN s USING (url) WHERE s.tag = 'CON-DIRECTORY') AS dir,
       (SELECT min(b.source_id) FROM bronze.source b JOIN s USING (url) WHERE s.tag = 'WIKI-CONCORDIA') AS wk,
       (SELECT min(b.source_id) FROM bronze.source b JOIN s USING (url) WHERE s.tag = 'ABW-CONCORDIA41') AS abw,
       (SELECT min(b.source_id) FROM bronze.source b JOIN s USING (url) WHERE s.tag = 'SAIL-CONCORDIA') AS sail;
DO $$ BEGIN
  IF (SELECT rh FROM k) IS NULL THEN RAISE EXCEPTION 'C. Raymond Hunt Associates not found'; END IF;
END $$;
INSERT INTO core.claim (entity_id, attribute, value, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT e, a, v, src, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Concordia yawls, BJ Dec 16 2026', now()
  FROM k CROSS JOIN LATERAL (VALUES
       (ar, 'party_name', '"Abeking & Rasmussen"'::jsonb, dir), (ar, 'party_role', '"builder"', dir), (ar, 'location', '"Lemwerder, Germany"', wk),
       (cy, 'party_name', '"Casey Boat Building"', dir), (cy, 'party_role', '"builder"', dir),
       (lw, 'party_name', '"George Lawley & Son"', dir), (lw, 'party_role', '"builder"', dir)) f(e, a, v, src)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT e, a, v, src, 'designed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'published figures, Concordia yawls Dec 16 2026', now()
  FROM k CROSS JOIN LATERAL (VALUES
       (c39, 'design_name', '"Concordia 39"'::jsonb, wk), (c39, 'brand', '"Concordia"', wk), (c39, 'vessel_type', '"sail"', wk), (c39, 'hull_material', '"Wood"', wk),
       (c39, 'design_year', '1938', wk), (c39, 'loa_ft', '39.83', wk), (c39, 'lwl_ft', '28.5', wk), (c39, 'beam_ft', '10.25', wk), (c39, 'draft_max_ft', '5.67', wk),
       (c39, 'displacement_lb', '18000', wk), (c39, 'ballast_lb', '7700', wk), (c39, 'sail_area_sqft', '690', wk), (c39, 'rig', '"yawl"', wk), (c39, 'keel_type', '"Long keel"', wk),
       -- the 41: draft is the deeper of the two published, 5 ft 10 in (hull 53); the rest is SAIL's table for hull 82
       (c41, 'design_name', '"Concordia 41"', sail), (c41, 'brand', '"Concordia"', sail), (c41, 'vessel_type', '"sail"', sail), (c41, 'hull_material', '"Wood"', sail),
       (c41, 'loa_ft', '41', sail), (c41, 'lwl_ft', '29', sail), (c41, 'beam_ft', '10.25', sail), (c41, 'draft_max_ft', '5.83', abw),
       (c41, 'displacement_lb', '21450', sail), (c41, 'ballast_lb', '8250', sail), (c41, 'sail_area_sqft', '740', sail), (c41, 'rig', '"yawl"', sail), (c41, 'keel_type', '"Long keel"', sail)) f(e, a, v, src)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, dir, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Concordia yawl: Ray Hunt design for the Concordia Company; Casey and Lawley built the first four, Abeking & Rasmussen the rest'
  FROM k CROSS JOIN LATERAL (VALUES (rh, c39, 'designed'), (rh, c41, 'designed'), (c39, ar, 'built_by'), (c39, cy, 'built_by'), (c39, lw, 'built_by'), (c41, ar, 'built_by')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);

-- 2. the boats: official number, number in the directory, 39 or 41
CREATE TEMP TABLE d (onum text, no text, size int, sure boolean) ON COMMIT DROP;
INSERT INTO d VALUES
  ('567865', '4', 39, true), ('1095990', '12', 39, true), ('549711', '18', 41, true), ('643213', '21', 39, true), ('286026', '23', 39, true),
  ('507556', '26', 39, true), ('620009', '27', 41, true), ('946352', '31', 39, true), ('616910', '44', 39, true), ('515609', '61', 39, true),
  ('507855', '65', 39, true), ('610496', '66', 39, true), ('513995', '69', 39, true), ('657998', '72', 41, true), ('548845', '74', 39, true),
  ('549103', '76', 39, true), ('506126', '77', 39, true), ('569640', '80', 39, true), ('523524', '84', 41, false), ('514349', '85', 41, true),
  ('514304', '87', 39, true), ('515475', '88', 41, true), ('553684', '89', 39, true), ('655004', '91', 39, true), ('516061', '92', 41, true),
  ('523418', '102', 39, true);
CREATE TEMP TABLE nb ON COMMIT DROP AS
SELECT gen_random_uuid() AS hull, CASE WHEN d.size = 41 THEN k.c41 ELSE k.c39 END AS c, CASE WHEN u.builder ~* 'casey' THEN k.cy ELSE k.ar END AS yard, k.dir,
       d.no, d.size, d.sure, u.*, trim(regexp_replace(u.vessel_name, '\s*\*\s*$', '')) AS boat, n.source_id AS usrc,
       'Concordia No. ' || d.no || ' in the owners'' directory, matched by name and year to the Coast Guard file, snapshot ' || u.snapshot AS why
  FROM k, d JOIN bronze.uscg_vessel u ON u.official_number = d.onum JOIN bronze.uscg_snapshot n ON n.snapshot = u.snapshot
 WHERE u.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot)
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.attribute = 'official_number' AND x.value_text = u.official_number AND x.recorded_to IS NULL AND x.status <> 'rejected');
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', boat || ' (Concordia ' || size || coalesce(' ' || build_year, '') || ') [USCG ' || official_number || ']', 'curator:bj' FROM nb;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, v, p, usrc, 'USCG VesselID ' || vessel_id, 'registry', 'registry', 'extractor:uscg-fleet-v1', 'agent', 'single_source', 'accepted', 'curator:bj', now(), why
  FROM nb, LATERAL (VALUES
    ('official_number', to_jsonb(official_number), '(,)'::daterange),
    ('name',        to_jsonb(boat), daterange((snapshot || '-01')::date, NULL)),
    ('year_built',  to_jsonb(build_year),  '(,)'::daterange),
    ('call_sign',   to_jsonb(nullif(call_sign, '')), '(,)'::daterange),
    ('home_port',   to_jsonb(hailing_port || ', ' || hailing_port_state), daterange((snapshot || '-01')::date, NULL)),
    ('uscg_status', to_jsonb('documented'::text), daterange((snapshot || '-01')::date, NULL))) f(a, v, p)
 WHERE v IS NOT NULL;
INSERT INTO core.claim (entity_id, attribute, value, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, 'hull_no', to_jsonb(no), dir, 'No. ' || no, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), why FROM nb;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, yard, 'hull_built_by', usrc, 'USCG VesselID ' || vessel_id, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), why FROM nb;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, c, 'instance_of_design', usrc, 'USCG VesselID ' || vessel_id, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), why FROM nb WHERE sure;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, note)
SELECT hull, c, 'instance_of_design', dir, 'No. ' || no || ': directory 41 ft, Coast Guard 39.8 ft', 'extractor:uscg-fleet-v1', 'agent', 'single_source', 'proposed', why FROM nb WHERE NOT sure;

SELECT (SELECT count(*) FROM nb) AS added_now, (SELECT count(*) FROM nb WHERE size = 41) AS are_41, (SELECT count(*) FROM nb WHERE NOT sure) AS for_bj,
       count(*) FILTER (WHERE r.status = 'accepted') AS boats
  FROM k JOIN core.relationship r ON r.to_entity IN (k.c39, k.c41) AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL;
COMMIT;
