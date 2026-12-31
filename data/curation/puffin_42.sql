-- Puffin 42 class (BJ Dec 31 2026: "yes"; on Dec 16 it was "no class and no builder"). Puffin is Olivier van Meer's brand: he designs, yards
-- build (Scheepsbouw Kroes in the 1990s, VMG Yachtbuilders of Enkhuizen now; about 75 Puffins of all sizes). Class figures are the original
-- steel 42's (De Valk listing of PAPEGAAIDUIKER, 1996). BJ's own 2002 Dover Point boat gets NO hull record (her name, builder and price
-- stay off the site, his Dec 16 call): her Yacht Hunters film goes on the class. Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tag, kind, url, title, pub, 'YELLOW_OK', now() FROM (VALUES
  ('DEVALK-PAPEGAAIDUIKER', 'broker', 'https://www.devalk.nl/en/yachtbrokerage/251389/PUFFIN-42.html', 'PUFFIN 42', 'De Valk'),
  ('YACHT-PUFFIN42-2024', 'press', 'https://www.yacht.de/en/yachts/cruising-yachts/puffin-42-unrivalled-for-individualists-with-vision/', 'Puffin 42: Unrivalled for individualists with vision', 'YACHT'),
  ('YACHT-PUFFIN42-TEST', 'press', 'https://www.yacht.de/en/yachts/cruising-yachts/puffin-42-aluminium-character-and-a-clear-long-distance-sailing-concept-put-to-the-test/', 'Puffin 42: Aluminium, character and a clear long-distance sailing concept put to the test', 'YACHT'),
  ('YT-PUFFIN42-2002', 'video', 'https://www.youtube.com/watch?v=0Ekkl-MvLYc', 'A 2002 Puffin 42', 'Yacht Hunters')) s(tag, kind, url, title, pub)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source b WHERE b.url = s.url);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('party', 'Olivier van Meer'), ('party', 'Scheepsbouw Kroes'), ('party', 'VMG Yachtbuilders'), ('design', 'Puffin 42'),
       ('hull', 'PAPEGAAIDUIKER (Puffin 42 1996)')) v(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = t AND lower(e.label) = lower(l) AND e.merged_into IS NULL);
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND lower(label) = 'olivier van meer' AND merged_into IS NULL ORDER BY created_at LIMIT 1) AS vm,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND lower(label) = 'scheepsbouw kroes' AND merged_into IS NULL ORDER BY created_at LIMIT 1) AS kr,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND lower(label) = 'vmg yachtbuilders' AND merged_into IS NULL ORDER BY created_at LIMIT 1) AS vmg,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND lower(label) = 'puffin 42' AND merged_into IS NULL ORDER BY created_at LIMIT 1) AS c,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'PAPEGAAIDUIKER (Puffin 42 1996)' AND merged_into IS NULL) AS h,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.devalk.nl/en/yachtbrokerage/251389/PUFFIN-42.html') AS dv,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.yacht.de/en/yachts/cruising-yachts/puffin-42-unrivalled-for-individualists-with-vision/') AS y1,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.yacht.de/en/yachts/cruising-yachts/puffin-42-aluminium-character-and-a-clear-long-distance-sailing-concept-put-to-the-test/') AS y2;
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, src, b, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Puffin 42, BJ Dec 31 2026', now(), n
  FROM k CROSS JOIN LATERAL (VALUES
    (vm, 'party_name', '"Olivier van Meer"'::jsonb, y2, 'designed', 'Owner of the Puffin Yachts brand and designer of its models'), (vm, 'party_role', '"naval_architect"', y2, 'designed', NULL),
    (kr, 'party_name', '"Scheepsbouw Kroes"', dv, 'as_built', NULL), (kr, 'party_role', '"builder"', dv, 'as_built', NULL), (kr, 'location', '"Netherlands"', dv, 'as_built', NULL),
    (vmg, 'party_name', '"VMG Yachtbuilders"', y1, 'as_built', NULL), (vmg, 'party_role', '"builder"', y1, 'as_built', NULL), (vmg, 'location', '"Enkhuizen, Netherlands"', y1, 'as_built', NULL),
    (c, 'design_name', '"Puffin 42"', dv, 'designed', NULL), (c, 'brand', '"Puffin"', y2, 'designed', NULL), (c, 'vessel_type', '"sail"', dv, 'designed', NULL),
    (c, 'hull_material', '"Steel"', dv, 'designed', 'Steel; later boats also in aluminium'), (c, 'rig', '"cutter"', y2, 'designed', NULL),
    (c, 'loa_ft', '41.77', dv, 'designed', 'The original 42; the revised VMG boats are longer'), (c, 'lwl_ft', '36.75', dv, 'designed', NULL), (c, 'beam_ft', '13.78', dv, 'designed', NULL),
    (c, 'draft_max_ft', '7.71', dv, 'designed', 'Centreboard down; 3.44 ft up'), (c, 'displacement_lb', '41888', dv, 'designed', '19 tonnes'), (c, 'ballast_lb', '9259', dv, 'designed', '4.2 tonnes of lead'),
    (c, 'keel_type', '"Long keel with centreboard"', dv, 'designed', 'Fixed keel with lead ballast is the newer standard'),
    (h, 'name', '"PAPEGAAIDUIKER"', dv, 'as_built', 'Dutch for puffin'), (h, 'year_built', '1996', dv, 'as_built', NULL), (h, 'vessel_type', '"sail"', dv, 'as_built', NULL),
    (h, 'hull_material', '"Steel"', dv, 'as_built', NULL)) x(e, a, v, src, b, n)
 WHERE x.e IS NOT NULL AND NOT EXISTS (SELECT 1 FROM core.claim z WHERE z.entity_id = x.e AND z.attribute = x.a AND z.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, accepted_at, basis, evidence_type, decision_reason)
SELECT c, 'design_era', '"modern"'::jsonb, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), now(), 'curator_observed', 'text', 'Future classics, BJ Dec 31 2026'
  FROM k WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = k.c AND x.attribute = 'design_era' AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, src, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), n
  FROM k CROSS JOIN LATERAL (VALUES (vm, c, 'designed', y2, 'Puffin 42, Olivier van Meer'), (c, kr, 'built_by', dv, 'Puffin 42, Scheepsbouw Kroes (1990s)'),
       (c, vmg, 'built_by', y1, 'Puffin 42, VMG Yachtbuilders, Enkhuizen (revised design)'),
       (h, c, 'instance_of_design', dv, 'PAPEGAAIDUIKER, Puffin 42'), (h, kr, 'hull_built_by', dv, 'Scheepsbouw Kroes, 1996')) x(f, t, rel, src, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = x.f AND r.to_entity = x.t AND r.rel_type = x.rel AND r.recorded_to IS NULL);
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT c, 'https://www.youtube.com/watch?v=0Ekkl-MvLYc', 'Yacht Hunters', 'A 2002 Puffin 42, Dutch-built in steel', 1 FROM k ON CONFLICT DO NOTHING;
SELECT gold.is_modern(c) AS modern, (SELECT count(*) FROM core.claim WHERE entity_id = c) AS class_facts FROM k;
COMMIT;
