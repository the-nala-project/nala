-- BJ Dec 13 2026: "the alberg goes in as a new hull/class". Alberg 37, Whitby Boat Works, Carl Alberg, the boats, and the Practical Sailor film. Adds only; rerunnable.
-- Boats: builder Whitby, or a ZWB37 / WBW37 hull number, at the size and years of the class in the Coast Guard file. Held: alberg_37_pending.md.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Carl Alberg' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'Carl Alberg is missing or doubled'; END IF;
END $$;

-- 1. sources, builder, class
CREATE TEMP TABLE s (tag text, url text, title text, pub text) ON COMMIT DROP;
INSERT INTO s VALUES
  ('PS-ALBERG37', 'https://www.practical-sailor.com/sailboat-reviews/sailboats-36-40ft/alberg-37-used-boat-review/', 'Alberg 37 Used Boat Review', 'Practical Sailor'),
  ('CW-ALBERG37', 'https://www.cruisingworld.com/sailboats/alberg-35-and-alberg-37/', 'Alberg 35 and Alberg 37', 'Cruising World');
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tag, 'press', url, title, pub, 'YELLOW_OK', now() FROM s WHERE NOT EXISTS (SELECT 1 FROM bronze.source b WHERE b.url = s.url);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('party', 'Whitby Boat Works'), ('design', 'Alberg 37')) v(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = t AND e.label = l AND e.merged_into IS NULL);
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Alberg 37' AND merged_into IS NULL) AS c,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Whitby Boat Works' AND merged_into IS NULL) AS yard,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Carl Alberg' AND merged_into IS NULL) AS ca,
       (SELECT min(b.source_id) FROM bronze.source b JOIN s USING (url) WHERE s.tag = 'PS-ALBERG37') AS ps,
       (SELECT min(b.source_id) FROM bronze.source b JOIN s USING (url) WHERE s.tag = 'CW-ALBERG37') AS cw;
INSERT INTO core.claim (entity_id, attribute, value, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT yard, a, v, ps, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Whitby Boat Works, BJ Dec 13 2026', now()
  FROM k, (VALUES ('party_name', '"Whitby Boat Works"'::jsonb), ('party_role', '"builder"'), ('location', '"Ajax, Ontario, Canada"'),
                  ('party_status', '"defunct"'), ('service_specialty', '"closed 1988"')) f(a, v)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = yard AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT c, a, v, CASE WHEN o = 'cw' THEN cw ELSE ps END, 'designed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'published figures, Alberg 37 Dec 13 2026', now()
  FROM k, (VALUES ('design_name', '"Alberg 37"'::jsonb, 'ps'), ('brand', '"Alberg"', 'ps'), ('vessel_type', '"sail"', 'ps'), ('hull_material', '"Fiberglass"', 'ps'),
                  ('design_year', '1967', 'ps'), ('loa_ft', '37.17', 'cw'), ('lwl_ft', '26.5', 'cw'), ('beam_ft', '10.17', 'cw'),
                  ('draft_max_ft', '5.5', 'cw'), ('displacement_lb', '16800', 'cw')) f(a, v, o)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = c AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, ps, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Alberg 37, Carl Alberg design for Whitby Boat Works'
  FROM k CROSS JOIN LATERAL (VALUES (ca, c, 'designed'), (c, yard, 'built_by')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);

-- 2. the boats
CREATE TEMP TABLE nb ON COMMIT DROP AS
SELECT gen_random_uuid() AS hull, k.c, k.yard, v.*, n.source_id AS usrc,
       'Alberg 37 by builder or hull number, size and year in the Coast Guard file, snapshot ' || v.snapshot AS why
  FROM k, (SELECT u.*, coalesce(nullif(u.hin, ''), u.hull_number, '') AS h FROM bronze.uscg_vessel u) v
  JOIN bronze.uscg_snapshot n ON n.snapshot = v.snapshot
 WHERE v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot) AND v.official_number IS NOT NULL
   AND (v.builder ~* 'whitby' OR v.h ~ '^(ZWB|WBW)37')
   AND v.length_ft BETWEEN 36.5 AND 37.6 AND v.breadth_ft BETWEEN 9.7 AND 10.4 AND (v.build_year BETWEEN 1967 AND 1988 OR (v.build_year IS NULL AND v.h ~ '^(ZWB|WBW)37'))
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.attribute = 'official_number' AND x.value_text = v.official_number AND x.recorded_to IS NULL AND x.status <> 'rejected');
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', vessel_name || ' (Alberg 37' || coalesce(' ' || build_year, '') || ') [USCG ' || official_number || ']', 'curator:bj' FROM nb;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, v, p, usrc, 'USCG VesselID ' || vessel_id, 'registry', 'registry', 'extractor:uscg-fleet-v1', 'agent', 'single_source', 'accepted', 'curator:bj', now(), why
  FROM nb, LATERAL (VALUES
    ('official_number', to_jsonb(official_number), '(,)'::daterange),
    ('name',        to_jsonb(vessel_name), daterange((snapshot || '-01')::date, NULL)),
    ('year_built',  to_jsonb(build_year),  '(,)'::daterange),
    ('hin',         to_jsonb(CASE WHEN h ~ '^(ZWB|WBW|ZMB)37' THEN h END), '(,)'::daterange),
    ('call_sign',   to_jsonb(nullif(call_sign, '')), '(,)'::daterange),
    ('home_port',   to_jsonb(hailing_port || ', ' || hailing_port_state), daterange((snapshot || '-01')::date, NULL)),
    ('uscg_status', to_jsonb('documented'::text), daterange((snapshot || '-01')::date, NULL))) f(a, v, p)
 WHERE v IS NOT NULL;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, usrc, 'USCG VesselID ' || vessel_id, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), why
  FROM nb, LATERAL (VALUES (c, 'instance_of_design'), (yard, 'hull_built_by')) l(t, rel);

-- 3. the film
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT c, 'https://www.youtube.com/watch?v=b2Glo5LOnzY', 'Practical Sailor', 'Carl Alberg''s family sailboat for the ocean: a tour of the Alberg 37', 1 FROM k
ON CONFLICT DO NOTHING;

SELECT (SELECT count(*) FROM nb) AS added_now, count(*) AS boats FROM k JOIN core.relationship r ON r.to_entity = k.c AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL;
COMMIT;
