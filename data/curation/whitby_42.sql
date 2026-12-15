-- BJ Dec 15 2026: new builder and class, Whitby 42, designer Ted Brewer. Whitby Boat Works, Fort Myers Yacht & Shipbuilding, and the boats. Adds only; rerunnable.
-- Boats: a Whitby (ZWB42 / WBW42) or Fort Myers (FMW42, numbers 201 to 233) hull number, or builder Whitby at 42.0 x 13.0, 1972 to 1988, in the Coast Guard file.
-- Fort Myers numbers from about 234 up are the Brewer 12.8 and Brewer 44, classes of their own: not loaded. Held: whitby_42_pending.md.
\set ON_ERROR_STOP on
BEGIN;

-- 1. sources, designer, builders, class
CREATE TEMP TABLE s (tag text, url text, title text, pub text) ON COMMIT DROP;
INSERT INTO s VALUES
  ('CW-WHITBY42', 'https://www.cruisingworld.com/sailboats/roomy-whitby-42', 'Roomy Whitby 42', 'Cruising World'),
  ('GOB-WHITBY42', 'https://goodoldboat.com/the-whitby-42/', 'The Whitby 42', 'Good Old Boat'),
  ('GOB-BREWER', 'https://goodoldboat.com/ted-brewer-sailboat-designer-profile', 'Ted Brewer, sailboat designer profile', 'Good Old Boat');
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tag, 'press', url, title, pub, 'YELLOW_OK', now() FROM s WHERE NOT EXISTS (SELECT 1 FROM bronze.source b WHERE b.url = s.url);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('party', 'Whitby Boat Works'), ('party', 'Fort Myers Yacht & Shipbuilding'), ('party', 'Ted Brewer'), ('design', 'Whitby 42')) v(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = t AND e.label = l AND e.merged_into IS NULL);
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Whitby 42' AND merged_into IS NULL) AS c,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Whitby Boat Works' AND merged_into IS NULL) AS wb,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Fort Myers Yacht & Shipbuilding' AND merged_into IS NULL) AS fm,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Ted Brewer' AND merged_into IS NULL) AS tb,
       (SELECT min(b.source_id) FROM bronze.source b JOIN s USING (url) WHERE s.tag = 'CW-WHITBY42') AS cw,
       (SELECT min(b.source_id) FROM bronze.source b JOIN s USING (url) WHERE s.tag = 'GOB-BREWER') AS gb;
INSERT INTO core.claim (entity_id, attribute, value, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT e, a, v, src, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Whitby 42, BJ Dec 15 2026', now()
  FROM k CROSS JOIN LATERAL (VALUES
       (fm, 'party_name', '"Fort Myers Yacht & Shipbuilding"'::jsonb, cw), (fm, 'party_role', '"builder"', cw), (fm, 'location', '"Fort Myers, Florida"', cw),
       (tb, 'party_name', '"Ted Brewer"', gb), (tb, 'party_role', '"naval_architect"', gb)) f(e, a, v, src)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT c, a, v, cw, 'designed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'published figures and BJ''s sheet, Whitby 42 Dec 15 2026', now()
  FROM k, (VALUES ('design_name', '"Whitby 42"'::jsonb), ('brand', '"Whitby"'), ('vessel_type', '"sail"'), ('hull_material', '"Fiberglass"'),
                  ('design_year', '1971'), ('loa_ft', '42'), ('lwl_ft', '32.67'), ('beam_ft', '13'), ('draft_max_ft', '5'), ('displacement_lb', '23500'),
                  ('ballast_lb', '8000'), ('sail_area_sqft', '875'), ('rig', '"ketch"'), ('keel_type', '"Long keel"')) f(a, v)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = c AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, cw, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Whitby 42, Ted Brewer design for Whitby Boat Works, also built at Fort Myers'
  FROM k CROSS JOIN LATERAL (VALUES (tb, c, 'designed'), (c, wb, 'built_by'), (c, fm, 'built_by')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);

-- 2. the boats
CREATE TEMP TABLE nb ON COMMIT DROP AS
SELECT gen_random_uuid() AS hull, k.c, CASE WHEN v.fl THEN k.fm ELSE k.wb END AS yard, v.*, n.source_id AS usrc,
       'Whitby 42 by hull number, or builder, size and year, in the Coast Guard file, snapshot ' || v.snapshot AS why
  FROM k, (SELECT w.*, (w.h ~ '^FMW422(0[1-9]|[12][0-9]|3[0-3])' OR w.official_number = '627950') AS fl   -- 627950 PEGASUS: hull number given as plain 201
             FROM (SELECT u.*, trim(regexp_replace(u.vessel_name, '\s*\*\s*$', '')) AS boat, coalesce(nullif(u.hin, ''), u.hull_number, '') AS h FROM bronze.uscg_vessel u) w) v
  JOIN bronze.uscg_snapshot n ON n.snapshot = v.snapshot
 WHERE v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot) AND v.official_number IS NOT NULL
   AND (v.fl OR v.h ~ '^(ZWB|ZBW|WBW|BW)42'
        OR (v.builder ~* 'whitby' AND v.length_ft = 42 AND v.breadth_ft = 13 AND (v.build_year BETWEEN 1972 AND 1988 OR v.build_year IS NULL)))
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.attribute = 'official_number' AND x.value_text = v.official_number AND x.recorded_to IS NULL AND x.status <> 'rejected');
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', boat || ' (Whitby 42' || coalesce(' ' || build_year, '') || ') [USCG ' || official_number || ']', 'curator:bj' FROM nb;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, v, p, usrc, 'USCG VesselID ' || vessel_id, 'registry', 'registry', 'extractor:uscg-fleet-v1', 'agent', 'single_source', 'accepted', 'curator:bj', now(), why
  FROM nb, LATERAL (VALUES
    ('official_number', to_jsonb(official_number), '(,)'::daterange),
    ('name',        to_jsonb(boat), daterange((snapshot || '-01')::date, NULL)),
    ('year_built',  to_jsonb(build_year),  '(,)'::daterange),
    ('hin',         to_jsonb(CASE WHEN h ~ '^(ZWB|ZBW|WBW|FMW)42' THEN h END), '(,)'::daterange),
    ('call_sign',   to_jsonb(nullif(call_sign, '')), '(,)'::daterange),
    ('home_port',   to_jsonb(hailing_port || ', ' || hailing_port_state), daterange((snapshot || '-01')::date, NULL)),
    ('uscg_status', to_jsonb('documented'::text), daterange((snapshot || '-01')::date, NULL))) f(a, v, p)
 WHERE v IS NOT NULL;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, usrc, 'USCG VesselID ' || vessel_id, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), why
  FROM nb, LATERAL (VALUES (c, 'instance_of_design'), (yard, 'hull_built_by')) l(t, rel);

SELECT (SELECT count(*) FROM nb) AS added_now, (SELECT count(*) FROM nb WHERE fl) AS fort_myers, count(*) AS boats
  FROM k JOIN core.relationship r ON r.to_entity = k.c AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL;
COMMIT;
