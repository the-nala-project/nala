-- Alerion Express 38 and Alerion 41 (BJ Dec 31 2026: "need to add alerion boats just the 38 and 41"). Both classes are already on file
-- (future classics, one hull each, builder Alerion Yachts); this adds their designers and published figures. Adds only. Safe to repeat.
-- 38: Carl Schumacher's underbody with the Pearson design group's deck and cabin, built by Tillotson Pearson (Pearson Composites),
--     Warren RI, first built 1997, with Garry Hoyt's rig ideas. Figures from Cruising World; ballast from SAIL.
-- 41: Alerion Yachts' in-house design group (Pearson Marine Group), first launched 2013 as the 650th Alerion. Figures from SAIL.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Alerion Express 38' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Alerion Express 38 class'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Alerion 41' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Alerion 41 class'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Alerion Yachts' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Alerion Yachts'; END IF;
END $$;
CREATE TEMP TABLE s (tag text, url text, title text, pub text) ON COMMIT DROP;
INSERT INTO s VALUES
  ('CW-ALERION38', 'https://www.cruisingworld.com/?p=43341', 'Alerion Express 38', 'Cruising World'),
  ('SAIL-ALERION38', 'https://sailmagazine.com/boats/alerion-express-38/', 'Alerion Express 38', 'SAIL'),
  ('PS-ALERION38', 'https://www.practical-sailor.com/sailboat-reviews/used_sailboats/alerion-express-38', 'Alerion Express 38', 'Practical Sailor'),
  ('SAIL-ALERION41', 'https://sailmagazine.com/?p=15632', 'Alerion 41', 'SAIL'),
  ('TOT-ALERION41', 'https://tradeonlytoday.com/manufacturers/alerion-yachts-marks-milestone-with-41-footer/', 'Alerion Yachts marks milestone with 41-footer', 'Trade Only Today');
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tag, 'press', url, title, pub, 'YELLOW_OK', now() FROM s WHERE NOT EXISTS (SELECT 1 FROM bronze.source b WHERE b.url = s.url);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', 'Carl Schumacher', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'party' AND label = 'Carl Schumacher' AND merged_into IS NULL);
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Alerion Express 38' AND merged_into IS NULL) AS a38,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Alerion 41' AND merged_into IS NULL) AS a41,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Alerion Yachts' AND merged_into IS NULL) AS ay,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Carl Schumacher' AND merged_into IS NULL) AS cs,
       (SELECT min(b.source_id) FROM bronze.source b JOIN s USING (url) WHERE s.tag = 'CW-ALERION38') AS cw,
       (SELECT min(b.source_id) FROM bronze.source b JOIN s USING (url) WHERE s.tag = 'SAIL-ALERION38') AS sail38,
       (SELECT min(b.source_id) FROM bronze.source b JOIN s USING (url) WHERE s.tag = 'PS-ALERION38') AS ps,
       (SELECT min(b.source_id) FROM bronze.source b JOIN s USING (url) WHERE s.tag = 'SAIL-ALERION41') AS sail41,
       (SELECT min(b.source_id) FROM bronze.source b JOIN s USING (url) WHERE s.tag = 'TOT-ALERION41') AS tot;
INSERT INTO core.claim (entity_id, attribute, value, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT cs, a, v, ps, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Alerion, BJ Dec 31 2026', now()
  FROM k CROSS JOIN LATERAL (VALUES ('party_name', '"Carl Schumacher"'::jsonb), ('location', '"California"'::jsonb)) f(a, v)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = cs AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT e, a, v, src, 'designed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'published figures, Alerion Dec 31 2026', now()
  FROM k CROSS JOIN LATERAL (VALUES
       (a38, 'brand', '"Alerion"'::jsonb, cw), (a38, 'vessel_type', '"sail"', cw), (a38, 'hull_material', '"Fiberglass"', cw), (a38, 'design_year', '1997', ps),
       (a38, 'loa_ft', '38.08', cw), (a38, 'lwl_ft', '30.25', cw), (a38, 'beam_ft', '10.67', cw), (a38, 'draft_max_ft', '5.92', cw),
       (a38, 'displacement_lb', '11800', cw), (a38, 'ballast_lb', '6000', sail38), (a38, 'sail_area_sqft', '711', cw), (a38, 'keel_type', '"Fin with bulb"', ps),
       (a41, 'brand', '"Alerion"', sail41), (a41, 'vessel_type', '"sail"', sail41), (a41, 'hull_material', '"Fiberglass"', sail41), (a41, 'design_year', '2013', tot),
       (a41, 'loa_ft', '40.5', sail41), (a41, 'lwl_ft', '30.5', sail41), (a41, 'beam_ft', '11.5', sail41), (a41, 'draft_max_ft', '5.92', sail41),
       (a41, 'displacement_lb', '16000', sail41), (a41, 'ballast_lb', '6000', sail41), (a41, 'sail_area_sqft', '942', sail41), (a41, 'rig', '"sloop"', sail41)) f(e, a, v, src)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, src, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), n
  FROM k CROSS JOIN LATERAL (VALUES
       (cs, a38, 'designed', ps, 'Underbody by Carl Schumacher; deck and cabin by the Pearson design group'),
       (ay, a41, 'designed', sail41, 'Alerion Yachts'' in-house design group (Pearson Marine Group)')) z(f, t, rel, src, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
SELECT (SELECT count(*) FROM core.claim WHERE entity_id = a38 AND recorded_to IS NULL) AS facts_38, (SELECT count(*) FROM core.claim WHERE entity_id = a41 AND recorded_to IS NULL) AS facts_41 FROM k;
COMMIT;
