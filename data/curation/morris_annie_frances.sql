-- Morris Annie class, five boats moved to it, thirteen added (BJ "Yes, all of it", Dec 13 2026).
--   TMYA in the Morris hull number = Annie. AINE, MOLLYMAWK, KOLIBRI, ACHILLES HEEL and SKUA were filed as Leigh 30.
--   Added from the Coast Guard record: 3 Annies, 4 Morris Frances, 1 Victoria-built Frances, 1 Leigh 30.
--   Added as reported to the curator: FRANCES, OPUS TWO, INYONI, CHARM OF RYE. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
-- 1. the class and the English yard
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('design', 'Morris Annie'), ('party', 'Victoria Marine')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = z.t AND e.label = z.l AND e.merged_into IS NULL);
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT max(entity_id::text) FILTER (WHERE entity_type = 'design' AND label = 'Morris Annie')::uuid annie,
       max(entity_id::text) FILTER (WHERE entity_type = 'design' AND label = 'Morris Frances')::uuid frances,
       max(entity_id::text) FILTER (WHERE entity_type = 'design' AND label = 'Morris Leigh 30')::uuid leigh,
       max(entity_id::text) FILTER (WHERE entity_type = 'party' AND label = 'Morris Yachts')::uuid morris,
       max(entity_id::text) FILTER (WHERE entity_type = 'party' AND label = 'Victoria Marine')::uuid victoria,
       max(entity_id::text) FILTER (WHERE entity_type = 'party' AND label = 'Chuck Paine')::uuid paine
  FROM core.entity WHERE merged_into IS NULL;
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM k WHERE num_nulls(annie, frances, leigh, morris, victoria, paine) > 0) THEN RAISE EXCEPTION 'a class or a party is missing'; END IF;
END $$;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), n
  FROM k, LATERAL (VALUES (paine, annie, 'designed', 'Chuck Paine design; his own sheet: chuckpaine.com/pdf/30ANNIE230.pdf'),
                          (annie, morris, 'built_by', 'built by Morris Yachts')) z(f, t, rel, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT annie, a, v, 'computed', 'class_proxy', 'curator:bj', 'curator', 'proxy', 'accepted', 'curator:bj', now(), 'median of the boats registered with the U.S. Coast Guard'
  FROM k, (VALUES ('loa_ft', to_jsonb(29.5)), ('beam_ft', to_jsonb(9.5))) z(a, v)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = annie AND x.attribute = a AND x.recorded_to IS NULL);

-- 2. the five filed as Leigh 30: the hull number says Annie
CREATE TEMP TABLE mv ON COMMIT DROP AS
SELECT r.rel_id, r.from_entity AS hull FROM k, core.relationship r JOIN core.claim c ON c.entity_id = r.from_entity
 WHERE r.to_entity = k.leigh AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND c.recorded_to IS NULL
   AND c.attribute = 'official_number' AND c.value_text IN ('622888', '977370', '640341', '696176', '973256');
DO $$ BEGIN IF (SELECT count(*) FROM mv) NOT IN (0, 5) THEN RAISE EXCEPTION 'expected five boats to move, or none'; END IF; END $$;
UPDATE core.relationship r SET status = 'superseded', recorded_to = now(), decided_by = 'curator:bj', decided_at = now(),
       decision_reason = 'her hull number begins TMYA: a Morris Annie, not a Leigh 30' FROM mv WHERE r.rel_id = mv.rel_id;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, annie, 'instance_of_design', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), 'her hull number begins TMYA: Morris Annie' FROM mv, k;
UPDATE core.entity e SET label = replace(e.label, '(Morris Leigh 30 ', '(Morris Annie ') FROM mv WHERE e.entity_id = mv.hull;

-- 3. nine boats from the Coast Guard record
CREATE TEMP TABLE nb ON COMMIT DROP AS
SELECT gen_random_uuid() AS hull, w.cls, w.yard, v.*, s.source_id AS src
  FROM k, LATERAL (VALUES ('655643', annie, morris), ('676911', annie, morris), ('680121', annie, morris),
                          ('599111', frances, morris), ('619776', frances, morris), ('646264', frances, morris), ('1044666', frances, morris),
                          ('694949', frances, victoria), ('627491', leigh, morris)) w(num, cls, yard)
  JOIN bronze.uscg_vessel v ON v.official_number = w.num AND v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot)
  JOIN bronze.uscg_snapshot s ON s.snapshot = v.snapshot
 WHERE NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.attribute = 'official_number' AND c.value_text = w.num AND c.recorded_to IS NULL AND c.status <> 'rejected');
DO $$ BEGIN IF (SELECT count(*) FROM nb) NOT IN (0, 9) THEN RAISE EXCEPTION 'expected nine registry boats, or none'; END IF; END $$;
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', format('%s (%s %s) [USCG %s]', vessel_name, d.label, build_year, official_number), 'curator:bj' FROM nb JOIN core.entity d ON d.entity_id = nb.cls;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, v, p, src, 'USCG VesselID ' || vessel_id, 'registry', 'registry', 'extractor:uscg-fleet-v1', 'agent', 'single_source', 'accepted', 'curator:bj', now(),
       'Coast Guard record, snapshot ' || snapshot
  FROM nb, LATERAL (VALUES
    ('official_number', to_jsonb(official_number), '(,)'::daterange),
    ('name',        to_jsonb(vessel_name), daterange((snapshot || '-01')::date, NULL)),
    ('year_built',  to_jsonb(build_year),  '(,)'::daterange),
    ('hin',         to_jsonb(hin),         '(,)'::daterange),
    ('hull_no',     to_jsonb(hull_number), '(,)'::daterange),
    ('call_sign',   to_jsonb(call_sign),   '(,)'::daterange),
    ('home_port',   to_jsonb(hailing_port || ', ' || hailing_port_state), daterange((snapshot || '-01')::date, NULL)),
    ('uscg_status', to_jsonb('documented'::text), daterange((snapshot || '-01')::date, NULL))) f(a, v, p)
 WHERE v IS NOT NULL AND v <> '""'::jsonb;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, src, 'USCG VesselID ' || vessel_id, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), 'class read from her hull number'
  FROM nb, LATERAL (VALUES (cls, 'instance_of_design'), (yard, 'hull_built_by')) l(t, rel);

-- 4. four boats reported to the curator (no owner, no whereabouts)
CREATE TEMP TABLE ob ON COMMIT DROP AS
SELECT gen_random_uuid() AS hull, z.* FROM k, LATERAL (VALUES
   ('FRANCES',      1976,      morris,   'Built by her designer, Chuck Paine, from a Morris kit in Tom Morris''s shop, Southwest Harbor, Maine, 1976; flush deck. His own account, December 2026'),
   ('OPUS TWO',     NULL::int, morris,   'Finished from a Morris hull kit in Bridgton, Maine, in the mid 1990s; flush deck, cutter rig. Reported to the curator, December 2026'),
   ('INYONI',       1987,      victoria, 'Victoria built; formerly JILL. Reported to the curator, December 2026'),
   ('CHARM OF RYE', NULL,      victoria, 'Victoria built, gaff rig. Reported to the curator, December 2026')) z(name, yr, yard, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship r JOIN core.entity e ON e.entity_id = r.from_entity
                    WHERE r.to_entity = k.frances AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND e.label LIKE z.name || ' (%');
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', name || ' (Morris Frances' || coalesce(' ' || yr, '') || ')', 'curator:bj' FROM ob;
INSERT INTO core.claim (entity_id, attribute, value, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, v, 'owner_statement', 'curator_observed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), n
  FROM ob, LATERAL (VALUES ('name', to_jsonb(name)), ('year_built', to_jsonb(yr))) f(a, v) WHERE v IS NOT NULL;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), n
  FROM ob, k, LATERAL (VALUES (k.frances, 'instance_of_design'), (ob.yard, 'hull_built_by')) l(t, rel);

SELECT d.label AS class, h.label AS boat, p.label AS yard FROM k JOIN core.relationship r ON r.to_entity IN (annie, frances, leigh) AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL
  JOIN core.entity d ON d.entity_id = r.to_entity JOIN core.entity h ON h.entity_id = r.from_entity
  LEFT JOIN core.relationship y ON y.from_entity = h.entity_id AND y.rel_type = 'hull_built_by' AND y.recorded_to IS NULL
  LEFT JOIN core.entity p ON p.entity_id = y.to_entity ORDER BY 1, 2;
COMMIT;
