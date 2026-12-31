-- Hoek's Truly Classic series and two one-offs (BJ Dec 31 2026: "3"): the Truly Classic 51, 56, 65 and 75 as classes with every hull Hoek Design
-- lists for them; WEATHERLY (ex CHELIACAROCA, Henze 2002) under the 65 as its custom sister; TINTAGEL (Vitters 1994) and BARTELLI II
-- (Dutch Built Yachts 1996) each as a one-off class. All set to modern (Future classics, beside the Hoek Classic 73).
-- Facts and hull lists from the designer's own pages (hoekdesign.com/yacht/...); metres and m2 converted to feet and sq ft.
-- Films: WEATHERLY, LITTLE DRAGON and BARTELLI II (Whites International Yachts), TINTAGEL (Hoek Brokerage), ANNABELLE (YachtFull). No owner names (site rule).
-- Adds only. Safe to repeat. Builders already on file under the same name (any case) are used, not doubled.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Hoek Design' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Hoek Design'; END IF; END $$;

CREATE TEMP TABLE s (tag text, kind text, url text, title text, pub text) ON COMMIT DROP;
INSERT INTO s VALUES
  ('HOEK-TC51', 'designer', 'https://www.hoekdesign.com/yacht/truly-classic-51', 'TC 51 series', 'Hoek Design'),
  ('DEVALK-MILAGRO', 'broker', 'https://www.devalk.nl/en/yachtbrokerage/251751/HOEK-DESIGN-51.html', 'HOEK DESIGN 51', 'De Valk'),
  ('YT-ANNABELLE', 'video', 'https://www.youtube.com/watch?v=LFcsRTri5Co', 'Hoek 51 Centerboard - SOLD by YachtFull International', 'YachtFull International'),
  ('HOEK-TC56', 'designer', 'https://www.hoekdesign.com/yacht/truly-classic-56', 'TC 56 series', 'Hoek Design'),
  ('HOEK-TC65', 'designer', 'https://www.hoekdesign.com/yacht/truly-classic-65', 'TC 65 series', 'Hoek Design'),
  ('HOEK-TC75', 'designer', 'https://www.hoekdesign.com/yacht/braveheart-of-sark', 'TC 75 Braveheart of Sark', 'Hoek Design'),
  ('HOEK-WEATHERLY', 'designer', 'https://www.hoekdesign.com/yacht/65-ft-classic-weatherly', '65'' Weatherly', 'Hoek Design'),
  ('HOEK-TINTAGEL', 'designer', 'https://www.hoekdesign.com/yacht/tintagel', '55'' Tintagel', 'Hoek Design'),
  ('HOEK-BARTELLI', 'designer', 'https://www.hoekdesign.com/yacht/bartelli-ii', '56'' Bartelli II', 'Hoek Design'),
  ('YM-TC65', 'press', 'https://www.yachtingmagazine.com/truly-classic-65-windrose/', 'Truly Classic 65 Windrose', 'Yachting'),
  ('YT-WEATHERLY', 'video', 'https://www.youtube.com/watch?v=hcs0r2CMfnc', '65ft HOEK DESIGN · WEATHERLY', 'Whites International Yachts'),
  ('YT-LITTLE-DRAGON', 'video', 'https://www.youtube.com/watch?v=DAmPc59fk-Q', 'HOEK TRULY CLASSIC 56 · LITTLE DRAGON', 'Whites International Yachts'),
  ('YT-BARTELLI', 'video', 'https://www.youtube.com/watch?v=Py5iaVZvOqY', 'HOEK DESIGN 56ft SLOOP · BARTELLI II', 'Whites International Yachts'),
  ('YT-TINTAGEL', 'video', 'https://www.youtube.com/watch?v=YqrhuNiKiLo', 'Walkthough video TINTAGEL', 'Hoek Brokerage');
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tag, kind, url, title, pub, 'YELLOW_OK', now() FROM s WHERE NOT EXISTS (SELECT 1 FROM bronze.source b WHERE b.url = s.url);
CREATE TEMP TABLE src ON COMMIT DROP AS SELECT s.tag, (SELECT min(source_id) FROM bronze.source b WHERE b.url = s.url) AS id FROM s;

-- builders: use the one on file if there is one
CREATE TEMP TABLE yard (label text, loc text, alias text[] DEFAULT '{}') ON COMMIT DROP;
INSERT INTO yard VALUES ('Holland Jachtbouw', 'Zaandam, Netherlands'), ('McMullen & Wing', 'Auckland, New Zealand'), ('Aluboot', 'Hindeloopen, Netherlands'),
  ('Dutch Built Yachts', 'Netherlands'), ('Metur Yachts', 'Turkey'), ('Henze', 'Germany'), ('Vitters Shipyard', 'Netherlands'), ('Victoire', 'Netherlands');
UPDATE yard SET alias = ARRAY['vitters', 'vitters yachtbouw', 'vitters shipyard b.v.'] WHERE label = 'Vitters Shipyard';
UPDATE yard SET alias = ARRAY['holland jachtbouw b.v.', 'holland jachtbouw bv'] WHERE label = 'Holland Jachtbouw';
UPDATE yard SET alias = ARRAY['mcmullen and wing', 'mcmullen & wing ltd'] WHERE label = 'McMullen & Wing';
UPDATE yard SET alias = ARRAY['henze yachts', 'henze werft'] WHERE label = 'Henze';
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', y.label, 'curator:bj' FROM yard y
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'party' AND (lower(e.label) = lower(y.label) OR lower(e.label) = ANY (y.alias)) AND e.merged_into IS NULL);
CREATE TEMP TABLE p ON COMMIT DROP AS
SELECT y.label, y.loc, (SELECT e.entity_id FROM core.entity e WHERE e.entity_type = 'party' AND (lower(e.label) = lower(y.label) OR lower(e.label) = ANY (y.alias)) AND e.merged_into IS NULL ORDER BY (lower(e.label) = lower(y.label)) DESC, e.created_at LIMIT 1) AS id FROM yard y;
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT p.id, a, v, (SELECT id FROM src WHERE tag = 'HOEK-TC65'), 'as_built', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Hoek Truly Classics, BJ Dec 31 2026', now()
  FROM p CROSS JOIN LATERAL (VALUES ('party_name', to_jsonb(p.label)), ('party_role', '"builder"'::jsonb), ('location', to_jsonb(p.loc))) x(a, v)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim y WHERE y.entity_id = p.id AND y.attribute = x.a AND y.recorded_to IS NULL);

-- classes: label, source tag, LOA, LWL, beam, draft (ft), sail area (sq ft), material
CREATE TEMP TABLE c (label text, tag text, loa numeric, lwl numeric, beam numeric, draft numeric, sa numeric, mat text) ON COMMIT DROP;
INSERT INTO c VALUES
  ('Hoek Truly Classic 51', 'HOEK-TC51', 50.20, 36.42, 13.78, 11.48, 1453, NULL),
  ('Hoek Truly Classic 56', 'HOEK-TC56', 57.41, 39.37, 15.09, 7.87, 1808, NULL),
  ('Hoek Truly Classic 65', 'HOEK-TC65', 63.98, 44.95, 15.75, 9.19, 2400, NULL),
  ('Hoek Truly Classic 75', 'HOEK-TC75', 75.46, 54.13, 18.04, 8.53, 3014, NULL),
  ('Hoek 55 Tintagel', 'HOEK-TINTAGEL', 55.12, 41.34, 15.09, 7.87, 1894, 'Aluminium'),
  ('Hoek 56 Bartelli II', 'HOEK-BARTELLI', 55.45, 37.40, 13.78, 7.55, NULL, 'Cold-moulded composite');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', c.label, 'curator:bj' FROM c
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'design' AND e.label = c.label AND e.merged_into IS NULL);
CREATE TEMP TABLE ci ON COMMIT DROP AS
SELECT c.*, (SELECT entity_id FROM core.entity e WHERE e.entity_type = 'design' AND e.label = c.label AND e.merged_into IS NULL) AS id,
       (SELECT id FROM src WHERE src.tag = c.tag) AS sid FROM c;
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT ci.id, a, v, ci.sid, 'designed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Hoek Truly Classics, BJ Dec 31 2026', now()
  FROM ci CROSS JOIN LATERAL (VALUES ('design_name', to_jsonb(ci.label)), ('brand', '"Hoek"'::jsonb), ('vessel_type', '"sail"'::jsonb),
       ('loa_ft', to_jsonb(ci.loa)), ('lwl_ft', to_jsonb(ci.lwl)), ('beam_ft', to_jsonb(ci.beam)), ('draft_max_ft', to_jsonb(ci.draft)),
       ('sail_area_sqft', to_jsonb(ci.sa)), ('hull_material', to_jsonb(ci.mat))) x(a, v)
 WHERE x.v IS NOT NULL AND x.v <> 'null'::jsonb
   AND NOT EXISTS (SELECT 1 FROM core.claim y WHERE y.entity_id = ci.id AND y.attribute = x.a AND y.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, accepted_at, basis, evidence_type, decision_reason)
SELECT ci.id, 'design_era', '"modern"'::jsonb, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), now(), 'curator_observed', 'text', 'Future classics, BJ Dec 31 2026'
  FROM ci WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = ci.id AND x.attribute = 'design_era' AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Hoek Design' AND merged_into IS NULL), ci.id, 'designed', ci.sid,
       'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), ci.label || ', Hoek Design'
  FROM ci WHERE NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.to_entity = ci.id AND r.rel_type = 'designed' AND r.recorded_to IS NULL);

-- hulls: label, class, name, year, yard, source tag, former names, note, film
CREATE TEMP TABLE h (label text, cls text, name text, yr int, yard text, tag text, ex text[], note text, film text, film_title text, film_ch text) ON COMMIT DROP;
INSERT INTO h VALUES
  ('JOSEPHINE (Hoek Truly Classic 51 1994)', 'Hoek Truly Classic 51', 'JOSEPHINE', 1994, NULL, 'HOEK-TC51', NULL, 'The first Truly Classic 51', NULL, NULL, NULL),
  ('LISA (Hoek Truly Classic 51 1999)', 'Hoek Truly Classic 51', 'LISA', 1999, NULL, 'HOEK-TC51', ARRAY['LISA UIT WARNS'], NULL, NULL, NULL, NULL),
  ('VOYAGER (Hoek Truly Classic 51 1999)', 'Hoek Truly Classic 51', 'VOYAGER', 1999, NULL, 'HOEK-TC51', ARRAY['BACCARAT'], NULL, NULL, NULL, NULL),
  ('STOUTE LOUISE (Hoek Truly Classic 51 2002)', 'Hoek Truly Classic 51', 'STOUTE LOUISE', 2002, NULL, 'HOEK-TC51', ARRAY['KALISTO'], NULL, NULL, NULL, NULL),
  ('MARIANNE (Hoek Truly Classic 51 2004)', 'Hoek Truly Classic 51', 'MARIANNE', 2004, NULL, 'HOEK-TC51', NULL, NULL, NULL, NULL, NULL),
  ('MADRUGADA (Hoek Truly Classic 51 2005)', 'Hoek Truly Classic 51', 'MADRUGADA', 2005, NULL, 'HOEK-TC51', NULL, NULL, NULL, NULL, NULL),
  ('MILAGRO (Hoek Truly Classic 51 2006)', 'Hoek Truly Classic 51', 'MILAGRO', 2006, 'Victoire', 'DEVALK-MILAGRO', NULL, 'GRP; built by Victoire, finished in Makkum; centreboard', NULL, NULL, NULL),
  ('ANNABELLE (Hoek Truly Classic 51 2009)', 'Hoek Truly Classic 51', 'ANNABELLE', 2009, NULL, 'HOEK-TC51', NULL,
     'Wood-composite epoxy, lifting centreboard (draft 1.88 m up, 3.20 m down); her broker gives 2003/2009 and spells her ANNABEL',
     'https://www.youtube.com/watch?v=LFcsRTri5Co', 'ANNABELLE, a centreboard Truly Classic 51: a walk through her', 'YachtFull International'),
  ('ALEXA (Hoek Truly Classic 51 2013)', 'Hoek Truly Classic 51', 'ALEXA', 2013, NULL, 'HOEK-TC51', NULL, 'The ninth Truly Classic 51', NULL, NULL, NULL),
  ('LADY ANN (Hoek Truly Classic 56 1998)', 'Hoek Truly Classic 56', 'LADY ANN', 1998, 'McMullen & Wing', 'HOEK-TC56', ARRAY['EVANGELYNE'], 'Aluminium, built in New Zealand', NULL, NULL, NULL),
  ('LITTLE DRAGON (Hoek Truly Classic 56 1998)', 'Hoek Truly Classic 56', 'LITTLE DRAGON', 1998, 'Holland Jachtbouw', 'HOEK-TC56', ARRAY['BELPHEGOR'], 'Wood/composite, cutter rig',
     'https://www.youtube.com/watch?v=DAmPc59fk-Q', 'LITTLE DRAGON, Truly Classic 56 by Holland Jachtbouw: a walk through her', 'Whites International Yachts'),
  ('PRINCESS OF TIDES (Hoek Truly Classic 56 1999)', 'Hoek Truly Classic 56', 'PRINCESS OF TIDES', 1999, 'Aluboot', 'HOEK-TC56', NULL, NULL, NULL, NULL, NULL),
  ('CORIAN (Hoek Truly Classic 56 2001)', 'Hoek Truly Classic 56', 'CORIAN', 2001, 'Holland Jachtbouw', 'HOEK-TC56', NULL, NULL, NULL, NULL, NULL),
  ('ESPADA (Hoek Truly Classic 65 1994)', 'Hoek Truly Classic 65', 'ESPADA', 1994, 'Dutch Built Yachts', 'HOEK-TC65', ARRAY['ZEPHYR OF FALMOUTH', 'SAVVY'], 'The first Truly Classic 65', NULL, NULL, NULL),
  ('JOY (Hoek Truly Classic 65 1999)', 'Hoek Truly Classic 65', 'JOY', 1999, 'Holland Jachtbouw', 'HOEK-TC65', ARRAY['DUVA', 'MARANATHA', 'RITA'], NULL, NULL, NULL, NULL),
  ('WINDROSE (Hoek Truly Classic 65 2001)', 'Hoek Truly Classic 65', 'WINDROSE', 2001, 'Holland Jachtbouw', 'HOEK-TC65', NULL, 'Yachting magazine''s test boat', NULL, NULL, NULL),
  ('SCHWANENSEE (Hoek Truly Classic 65 2008)', 'Hoek Truly Classic 65', 'SCHWANENSEE', 2008, 'Holland Jachtbouw', 'HOEK-TC65', ARRAY['MOZAIEK'], 'Built by Holland Jachtbouw with Metur Yachts; taller rig than the original TC 65', NULL, NULL, NULL),
  ('WEATHERLY (Hoek 65 custom 2002)', 'Hoek Truly Classic 65', 'WEATHERLY', 2002, 'Henze', 'HOEK-WEATHERLY', ARRAY['CHELIACAROCA'],
     'Custom sister to the Truly Classic 65: shorter overhangs, her own deckhouse; West epoxy, carbon spars, 18 tonnes; drawn for single-handing',
     'https://www.youtube.com/watch?v=hcs0r2CMfnc', 'WEATHERLY, the custom Hoek 65 by Henze: a walk through her', 'Whites International Yachts'),
  ('BRAVEHEART OF SARK (Hoek Truly Classic 75 1998)', 'Hoek Truly Classic 75', 'BRAVEHEART OF SARK', 1998, 'Dutch Built Yachts', 'HOEK-TC75', NULL,
     'The first Truly Classic 75 (some listings give 1997)', NULL, NULL, NULL),
  ('TINTAGEL (Hoek 55 1994)', 'Hoek 55 Tintagel', 'TINTAGEL', 1994, 'Vitters Shipyard', 'HOEK-TINTAGEL', NULL,
     'One-off; aluminium cutter-rigged sloop built to ABS rules; carbon mast, wing keel; twice won the Round Admiralty Island Race, Alaska',
     'https://www.youtube.com/watch?v=YqrhuNiKiLo', 'TINTAGEL, the Vitters-built Hoek 55: a walk through her', 'Hoek Brokerage'),
  ('BARTELLI II (Hoek 56 1996)', 'Hoek 56 Bartelli II', 'BARTELLI II', 1996, 'Dutch Built Yachts', 'HOEK-BARTELLI', NULL,
     'One-off grown from the Hoek 50 classic sloop: straighter lines, longer overhangs, low coach roof, flush decks; cold-moulded',
     'https://www.youtube.com/watch?v=Py5iaVZvOqY', 'BARTELLI II, the Hoek 56 sloop: a walk through her', 'Whites International Yachts');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'hull', h.label, 'curator:bj' FROM h
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'hull' AND e.label = h.label AND e.merged_into IS NULL);
CREATE TEMP TABLE hi ON COMMIT DROP AS
SELECT h.*, (SELECT entity_id FROM core.entity e WHERE e.entity_type = 'hull' AND e.label = h.label AND e.merged_into IS NULL) AS id,
       (SELECT id FROM ci WHERE ci.label = h.cls) AS cid, (SELECT id FROM p WHERE p.label = h.yard) AS yid, (SELECT id FROM src WHERE src.tag = h.tag) AS sid FROM h;
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT hi.id, a, v, hi.sid, 'as_built', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Hoek Truly Classics, BJ Dec 31 2026', now(), n
  FROM hi CROSS JOIN LATERAL (VALUES ('name', to_jsonb(hi.name), NULL::text), ('year_built', to_jsonb(hi.yr), hi.note), ('vessel_type', '"sail"'::jsonb, NULL)) x(a, v, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim y WHERE y.entity_id = hi.id AND y.attribute = x.a AND y.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT hi.id, 'former_name', to_jsonb(f), hi.sid, 'as_built', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Hoek Truly Classics, BJ Dec 31 2026', now()
  FROM hi CROSS JOIN LATERAL unnest(hi.ex) f
 WHERE NOT EXISTS (SELECT 1 FROM core.claim y WHERE y.entity_id = hi.id AND y.attribute = 'former_name' AND y.value = to_jsonb(f) AND y.recorded_to IS NULL);
-- WEATHERLY's own figures (she is not built to the TC 65 lines)
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT hi.id, a, v, hi.sid, 'as_built', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'WEATHERLY, BJ Dec 31 2026', now()
  FROM hi CROSS JOIN LATERAL (VALUES ('loa_ft', '64.96'::jsonb), ('lwl_ft', '45.93'), ('beam_ft', '13.78'), ('draft_max_ft', '9.84'), ('sail_area_sqft', '1765'),
       ('displacement_lb', '39683'), ('hull_material', '"Wood epoxy (West System)"')) x(a, v)
 WHERE hi.name = 'WEATHERLY' AND NOT EXISTS (SELECT 1 FROM core.claim y WHERE y.entity_id = hi.id AND y.attribute = x.a AND y.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, hi.sid, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), nt
  FROM hi CROSS JOIN LATERAL (VALUES (hi.id, hi.cid, 'instance_of_design', hi.name || ', ' || hi.cls || CASE WHEN hi.name = 'WEATHERLY' THEN ' (custom sister)' ELSE '' END),
       (hi.id, hi.yid, 'hull_built_by', hi.yard || ', ' || hi.yr)) x(f, t, rel, nt)
 WHERE x.t IS NOT NULL AND NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = x.f AND r.to_entity = x.t AND r.rel_type = x.rel AND r.recorded_to IS NULL);
-- SCHWANENSEE was a combined build: Metur Yachts too
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hi.id, (SELECT id FROM p WHERE label = 'Metur Yachts'), 'hull_built_by', hi.sid, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Metur Yachts, with Holland Jachtbouw, 2008'
  FROM hi WHERE hi.name = 'SCHWANENSEE'
   AND NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = hi.id AND r.to_entity = (SELECT id FROM p WHERE label = 'Metur Yachts') AND r.rel_type = 'hull_built_by' AND r.recorded_to IS NULL);
-- class builders
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT DISTINCT hi.cid, hi.yid, 'built_by', (SELECT sid FROM ci WHERE ci.id = hi.cid), 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), hi.cls || ', ' || hi.yard
  FROM hi WHERE hi.name <> 'WEATHERLY' AND hi.yid IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = hi.cid AND r.to_entity = hi.yid AND r.rel_type = 'built_by' AND r.recorded_to IS NULL);
-- films
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
SELECT id, film, film_ch, film_title, 'BJ Dec 31 2026' FROM hi WHERE film IS NOT NULL ON CONFLICT (hull_id, url) DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cid, film, film_ch, film_title, row_number() OVER (PARTITION BY cid ORDER BY yr) FROM hi WHERE film IS NOT NULL ON CONFLICT DO NOTHING;

SELECT ci.label, gold.is_modern(ci.id) AS modern,
       (SELECT count(*) FROM core.relationship r WHERE r.to_entity = ci.id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL) AS hulls
  FROM ci ORDER BY 1;
COMMIT;
