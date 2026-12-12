-- BJ Dec 12 2026: "Yes, draft it", then "yes to pac seacraft". Through mutate.sh, after the Seguins. Adds only; rerunnable.
-- New class Pacific Seacraft 37 (W.I.B. Crealock) and its twin "(2000 on)", set aside like every 2000+ class (1999 split).
-- Boats: every Pacific Seacraft in the Coast Guard file 36.1-36.9 ft long and 10.1-10.9 ft wide.
-- Left out on purpose: the four PSE38 hulls (37.5-37.6 x 12.0 ft: another model) and MARIAH II (36.0 x 11.1, hull number FSL36...: another boat).
-- EXCEPTION, this class only (BJ Dec 12 2026: "they are all pac seacraft 37, I vetted them myself ... make it an exception for this one,
-- note the rule"): VALKYRIE, SEA GLASS and SUMMER BREEZE go in on BJ's word with no Coast Guard record; FREYA is USCG 956758.
-- The usual rule stands everywhere else: a boat we cannot find in a registry or listing waits as pending.
-- Videos: Project Atticus is held back (see videos_batch4_2026-12-12.md).
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Pacific Seacraft' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'the builder Pacific Seacraft is missing or doubled'; END IF;
END $$;

-- 1. where the figures come from
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'WIKI-PSC37', 'press', 'https://en.wikipedia.org/wiki/Crealock_37', 'Crealock 37', 'Wikipedia', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = 'https://en.wikipedia.org/wiki/Crealock_37');

-- 2. the class, its 2000-on twin, the designer
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('design', 'Pacific Seacraft 37'), ('design', 'Pacific Seacraft 37 (2000 on)'), ('party', 'W.I.B. Crealock')) v(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = v.t AND e.label = v.l AND e.merged_into IS NULL);
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT max(entity_id::text) FILTER (WHERE entity_type = 'design' AND label = 'Pacific Seacraft 37')::uuid c,
       max(entity_id::text) FILTER (WHERE entity_type = 'design' AND label = 'Pacific Seacraft 37 (2000 on)')::uuid m,
       max(entity_id::text) FILTER (WHERE entity_type = 'party' AND label = 'Pacific Seacraft')::uuid yard,
       max(entity_id::text) FILTER (WHERE entity_type = 'party' AND label = 'W.I.B. Crealock')::uuid wib,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://en.wikipedia.org/wiki/Crealock_37') src
  FROM core.entity WHERE merged_into IS NULL;

INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT d, a, v, src, 'designed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'published figures, Pacific Seacraft 37 draft Dec 12 2026', now()
  FROM k CROSS JOIN LATERAL (VALUES (c), (m)) t(d) CROSS JOIN (VALUES
    ('vessel_type', '"sail"'::jsonb), ('hull_material', '"Fiberglass"'), ('brand', '"Pacific Seacraft"'), ('design_name', '"Pacific Seacraft 37"'),
    ('design_year', '1978'), ('loa_ft', '36.92'), ('lwl_ft', '27.75'), ('beam_ft', '10.82'), ('draft_max_ft', '5.5'), ('draft_min_ft', '4.92'),
    ('displacement_lb', '16200'), ('ballast_lb', '6200'), ('keel_type', '"Fin with rudder on skeg"'), ('fuel_gal', '40'), ('water_gal', '95')) f(a, v)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = d AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, accepted_at, basis, evidence_type)
SELECT e, a, v, 'rule:1999-split', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), now(), 'curator_observed', 'text'
  FROM k CROSS JOIN LATERAL (VALUES (m, 'design_era', '"modern"'::jsonb)) z(e, a, v)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, accepted_at, evidence_type)
SELECT wib, 'party_role', '"naval_architect"'::jsonb, src, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), now(), 'text'
  FROM k WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = wib AND x.attribute = 'party_role' AND x.recorded_to IS NULL);

INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, src, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Pacific Seacraft 37, also called the Crealock 37'
  FROM k CROSS JOIN LATERAL (VALUES (wib, c, 'designed'), (wib, m, 'designed'), (c, yard, 'built_by'), (m, yard, 'built_by')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);

-- 3. the boats
CREATE TEMP TABLE nb ON COMMIT DROP AS
SELECT gen_random_uuid() AS hull, v.*, s.source_id AS usrc, coalesce(v.build_year, 0) >= 2000 AS modern,
       CASE WHEN v.hin ~ '^P(CS|SC)37' THEN v.hin WHEN v.hull_number ~ '^P(CS|SC)37' THEN v.hull_number END AS hin37,
       'Pacific Seacraft 37 by builder and size in the Coast Guard file, snapshot ' || v.snapshot AS why
  FROM bronze.uscg_vessel v JOIN bronze.uscg_snapshot s ON s.snapshot = v.snapshot
 WHERE v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot) AND v.official_number IS NOT NULL
   AND v.builder ~* '^pacif(ic)? seacraft' AND v.length_ft BETWEEN 36.05 AND 36.95 AND v.breadth_ft BETWEEN 10.05 AND 10.95
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.attribute = 'official_number' AND x.value_text = v.official_number
                      AND x.recorded_to IS NULL AND x.status <> 'rejected');
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', coalesce(vessel_name, '(no name)') || ' (Pacific Seacraft 37 ' || coalesce(build_year::text, '?') || ') [USCG ' || official_number || ']', 'curator:bj' FROM nb;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, v, p, usrc, 'USCG VesselID ' || vessel_id, 'registry', 'registry', 'extractor:uscg-fleet-v1', 'agent', 'single_source', 'accepted', 'curator:bj', now(), why
  FROM nb, LATERAL (VALUES
    ('official_number', to_jsonb(official_number), '(,)'::daterange),
    ('name',        to_jsonb(vessel_name), daterange((snapshot || '-01')::date, NULL)),
    ('year_built',  to_jsonb(build_year),  '(,)'::daterange),
    ('hin',         to_jsonb(hin37),       '(,)'::daterange),
    ('call_sign',   to_jsonb(call_sign),   '(,)'::daterange),
    ('home_port',   to_jsonb(hailing_port || ', ' || hailing_port_state), daterange((snapshot || '-01')::date, NULL)),
    ('uscg_status', to_jsonb('documented'::text), daterange((snapshot || '-01')::date, NULL))) f(a, v, p)
 WHERE v IS NOT NULL;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, usrc, 'USCG VesselID ' || vessel_id, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), why
  FROM nb, k, LATERAL (VALUES (CASE WHEN modern THEN m ELSE c END, 'instance_of_design'), (yard, 'hull_built_by')) l(t, rel);

-- 3b. BJ's exception: three boats he vetted himself, not in the Coast Guard file as Pacific Seacrafts
CREATE TEMP TABLE bv ON COMMIT DROP AS
SELECT gen_random_uuid() AS hull, v.* FROM (VALUES
  ('VALKYRIE', 1992, NULL::text), ('SEA GLASS', NULL, NULL), ('SUMMER BREEZE', 1998, 'Victoria, BC')) v(nm, yr, port)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'hull' AND e.merged_into IS NULL AND e.label LIKE v.nm || ' (Pacific Seacraft 37%');
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', nm || ' (Pacific Seacraft 37' || coalesce(' ' || yr, '') || ')', 'curator:bj' FROM bv;
INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, accepted_at, note)
SELECT hull, a, v, 'curator_observed', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), now(),
       'BJ Dec 12 2026: vetted by him as a Pacific Seacraft 37 (exception for this class); not found in the Coast Guard file'
  FROM bv, LATERAL (VALUES ('name', to_jsonb(nm)), ('year_built', to_jsonb(yr)), ('home_port', to_jsonb(port))) f(a, v) WHERE v IS NOT NULL;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), 'BJ Dec 12 2026: vetted by him (exception for this class)'
  FROM bv, k, LATERAL (VALUES (c, 'instance_of_design'), (yard, 'hull_built_by')) l(t, rel);

-- 4. the registry's size group, split at 2000, so later Coast Guard files find the class
INSERT INTO ref.design_cluster (builder, length_ft, year_min, year_max, boats, median_len, median_beam, year_from, year_to, source, status, model_name, design_id, decided_by, decided_at)
SELECT 'Pacific Seacraft', 37, z.y0, z.y1, n.boats, 36.9, 10.8, n.yf, n.yt, 'USCG, Pacific Seacraft 37 (Dec 12 2026)', 'sail', z.m, z.d, 'curator:bj', now()
  FROM k CROSS JOIN LATERAL (VALUES (0, 1999, 'Pacific Seacraft 37', c), (2000, 9999, 'Pacific Seacraft 37 (2000 on)', m)) z(y0, y1, m, d)
  CROSS JOIN LATERAL (SELECT count(*)::int boats, min(y.value_num)::int yf, max(y.value_num)::int yt FROM core.relationship r
     JOIN core.claim y ON y.entity_id = r.from_entity AND y.attribute = 'year_built' AND y.recorded_to IS NULL
    WHERE r.to_entity = z.d AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL) n
ON CONFLICT (builder, length_ft, year_min) DO NOTHING;

-- 5. videos: the class, and each boat's own page
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT k.c, 'https://www.youtube.com/watch?v=' || v.id, v.ch, v.t, v.s FROM k, (VALUES
 ('tfgzCwNm4Ps', 'Sailing Mexico', 'One Of The Worlds BEST BLUEWATER Sailboats Ever Made - 37'' Pacific Seacraft', 1),
 ('qU481iGOYNQ', 'YachtBroker Cox', 'Pacific Seacraft 37 - Full Video Tour', 2),
 ('cLZucjrHIDw', 'Seacraft Yacht Sales', '1992 Pacific Seacraft 37', 3),
 ('ZmbZS_QDhM8', 'Jamey Liddell', 'Pacific Seacraft 37 S/V Sea Glass, Bahamas Sailing 2015', 4),
 ('oPCgBw5YpJU', 'Travis_n_Leslie Opsal', 'Removing the mast and arch - Pacific Seacraft 37 - s/v Freya', 5),
 ('gEgAoBr5p4Y', 'East Coast Yacht Sales', '1997 Pacific Seacraft Crealock 37 For Sale [$139,000] - Walkthrough Tour', 6)) v(id, ch, t, s)
ON CONFLICT DO NOTHING;
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
SELECT c.entity_id, 'https://www.youtube.com/watch?v=' || v.id, v.ch, v.t, 'BJ Dec 12 2026' FROM core.claim c, (VALUES
 ('H9W-jl5i1m8', 'Blue Yonder Yachts', 'Pacific Seacraft Voyager 37'' CILANTRO'),
 ('tfgzCwNm4Ps', 'Sailing Mexico', 'One Of The Worlds BEST BLUEWATER Sailboats Ever Made - 37'' Pacific Seacraft')) v(id, ch, t)
 WHERE c.attribute = 'official_number' AND c.value_text = '1065103' AND c.recorded_to IS NULL AND c.status <> 'rejected'
ON CONFLICT DO NOTHING;
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
SELECT h.entity_id, 'https://www.youtube.com/watch?v=' || v.id, v.ch, v.t, 'BJ Dec 12 2026: vetted by him' FROM core.entity h JOIN (VALUES
 ('FREYA (Pacific Seacraft 37 1989) [USCG 956758]', 'oPCgBw5YpJU', 'Travis_n_Leslie Opsal', 'Removing the mast and arch - Pacific Seacraft 37 - s/v Freya'),
 ('VALKYRIE (Pacific Seacraft 37 1992)', 'cLZucjrHIDw', 'Seacraft Yacht Sales', '1992 Pacific Seacraft 37'),
 ('SEA GLASS (Pacific Seacraft 37)', 'ZmbZS_QDhM8', 'Jamey Liddell', 'Pacific Seacraft 37 S/V Sea Glass, Bahamas Sailing 2015'),
 ('SUMMER BREEZE (Pacific Seacraft 37 1998)', 'qU481iGOYNQ', 'YachtBroker Cox', 'Pacific Seacraft 37 - Full Video Tour')) v(l, id, ch, t) ON h.label = v.l
 WHERE h.entity_type = 'hull' AND h.merged_into IS NULL
ON CONFLICT DO NOTHING;

SELECT d.label, count(*) boats, min(y.value_num) first_year, max(y.value_num) last_year
  FROM k JOIN core.entity d ON d.entity_id IN (k.c, k.m) JOIN core.relationship r ON r.to_entity = d.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL
  LEFT JOIN core.claim y ON y.entity_id = r.from_entity AND y.attribute = 'year_built' AND y.recorded_to IS NULL GROUP BY 1 ORDER BY 1;
SELECT (SELECT count(*) FROM gold.entity_video v, k WHERE v.entity_id = k.c) AS class_videos,
       (SELECT count(*) FROM gold.hull_video v JOIN core.relationship r ON r.from_entity = v.hull_id AND r.rel_type = 'instance_of_design'
          AND r.recorded_to IS NULL, k WHERE r.to_entity = k.c) AS boat_videos;
COMMIT;
