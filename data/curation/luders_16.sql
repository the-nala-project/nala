-- BJ Dec 16 2026: "please make the esception for the luders-16". The Luders 16 class, under the 35 ft rule on his word (as the Tartan 34C),
-- Luders the builder, Bill Luders the designer, and two boats known from their films: TRIES (1947) and FURY (1950s). Adds only; rerunnable.
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO ref.admission_exception (model, reason, added_by, added_on)
SELECT 'Luders 16', 'BJ Dec 16 2026: the Luders 16 only, exempt from the 35 ft rule', 'BJ', DATE '2026-12-16'
 WHERE NOT EXISTS (SELECT 1 FROM ref.admission_exception WHERE model = 'Luders 16');
CREATE TEMP TABLE s (tag text, kind text, url text, title text, pub text) ON COMMIT DROP;
INSERT INTO s VALUES
  ('SND-LUDERS16', 'press', 'https://soundingsonline.com/boats/a-bridge-from-wood-to-glass', 'A bridge from wood to glass', 'Soundings'),
  ('NSHOF-LUDERS', 'press', 'https://thesailingmuseum.org/?p=2314', 'Bill Luders', 'The Sailing Museum'),
  ('FILM-L16-TRIES', 'press', 'https://www.youtube.com/watch?v=12PWgt8K92A', 'TRIES: Another Hundred Years. A Luders 16 Restoration', 'Leif Heimbold'),
  ('FILM-L16-FURY', 'press', 'https://www.youtube.com/watch?v=ItICkSrmDRE', 'Fury -- Launching', 'Kyle Leonard');
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tag, kind, url, title, pub, 'YELLOW_OK', now() FROM s WHERE NOT EXISTS (SELECT 1 FROM bronze.source b WHERE b.url = s.url);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('party', 'Luders Marine Construction'), ('party', 'Bill Luders'), ('design', 'Luders 16'),
                                       ('hull', 'TRIES (Luders 16 1947)'), ('hull', 'FURY (Luders 16)')) v(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = t AND e.label = l AND e.merged_into IS NULL);
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Luders 16' AND merged_into IS NULL) AS c,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Luders Marine Construction' AND merged_into IS NULL) AS y,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Bill Luders' AND merged_into IS NULL) AS d,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'TRIES (Luders 16 1947)' AND merged_into IS NULL) AS tries,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'FURY (Luders 16)' AND merged_into IS NULL) AS fury,
       (SELECT min(source_id) FROM bronze.source WHERE url LIKE '%a-bridge-from-wood-to-glass') AS snd,
       (SELECT min(source_id) FROM bronze.source WHERE url LIKE '%thesailingmuseum.org/?p=2314') AS mus,
       (SELECT min(source_id) FROM bronze.source WHERE url LIKE '%12PWgt8K92A') AS ft,
       (SELECT min(source_id) FROM bronze.source WHERE url LIKE '%ItICkSrmDRE') AS ff;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, '(,)'::daterange, src, b, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Luders 16, BJ Dec 16 2026', now(), n
  FROM k CROSS JOIN LATERAL (VALUES
    (y, 'party_name', '"Luders Marine Construction"'::jsonb, snd, NULL::text, NULL::text), (y, 'party_role', '"builder"', snd, NULL, NULL), (y, 'location', '"Stamford, Connecticut"', snd, NULL, NULL),
    (d, 'party_name', '"Bill Luders"', mus, NULL, NULL), (d, 'party_role', '"naval_architect"', mus, NULL, NULL),
    (c, 'design_name', '"Luders 16"', snd, 'designed', 'The 16 is her waterline'), (c, 'brand', '"Luders"', snd, 'designed', NULL), (c, 'vessel_type', '"sail"', snd, 'designed', NULL),
    (c, 'hull_material', '"Wood"', snd, 'designed', 'Planked in 1934, molded mahogany veneer after the war, later fiberglass'),
    (c, 'loa_ft', '26.33', snd, 'designed', '26 ft 4 in'), (c, 'lwl_ft', '16.33', snd, 'designed', '16 ft 4 in'), (c, 'beam_ft', '5.75', snd, 'designed', '5 ft 9 in'),
    (c, 'draft_max_ft', '4', snd, 'designed', NULL), (c, 'displacement_lb', '2950', snd, 'designed', NULL), (c, 'sail_area_sqft', '207', snd, 'designed', NULL), (c, 'rig', '"sloop"', snd, 'designed', NULL),
    (tries, 'name', '"TRIES"', ft, NULL, NULL), (tries, 'year_built', '1947', ft, NULL, 'Film description'),
    (fury, 'name', '"FURY"', ff, NULL, 'Year not known: the film says 1950s')) f(e, a, v, src, b, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, src, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Luders 16, BJ Dec 16 2026'
  FROM k CROSS JOIN LATERAL (VALUES (d, c, 'designed', snd), (c, y, 'built_by', snd), (tries, c, 'instance_of_design', ft), (tries, y, 'hull_built_by', ft),
                                    (fury, c, 'instance_of_design', ff), (fury, y, 'hull_built_by', ff)) z(f, t, rel, src)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
CREATE TEMP TABLE v ON COMMIT DROP AS
SELECT k.c, z.* FROM k CROSS JOIN LATERAL (VALUES
  (tries, 'https://www.youtube.com/watch?v=12PWgt8K92A', 'Leif Heimbold', 'TRIES, a 1947 Luders 16, brought back to life', DATE '2020-09-02', 1),
  (fury, 'https://www.youtube.com/watch?v=ItICkSrmDRE', 'Kyle Leonard', 'FURY, a 1950s Luders 16, goes in the water', DATE '2025-02-16', 2)) z(boat, url, channel, title, pub, n);
INSERT INTO gold.hull_video (hull_id, url, channel, title, published) SELECT boat, url, channel, title, pub FROM v ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT c, url, channel, title, n FROM v WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video x WHERE x.entity_id = v.c AND x.url = v.url);
-- the third film does not name its boat, so it goes on the class page only
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT c, 'https://www.youtube.com/watch?v=68YMeDTz_hI', 'Kyle Leonard', 'A postwar Luders 16, molded in one piece', 3 FROM k
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video x WHERE x.entity_id = k.c AND x.url = 'https://www.youtube.com/watch?v=68YMeDTz_hI');
SELECT c AS class, (SELECT count(*) FROM core.claim WHERE entity_id = c) AS facts, (SELECT count(*) FROM core.relationship WHERE to_entity = c AND rel_type = 'instance_of_design') AS boats,
       (SELECT count(*) FROM gold.entity_video WHERE entity_id = c) AS films, ref.size_admitted('Luders', 'Luders 16', 26.33) AS admitted FROM k;
COMMIT;
