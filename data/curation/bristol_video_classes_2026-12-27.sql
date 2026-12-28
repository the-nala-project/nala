-- BJ Dec 27 2026 ("do 2 3 4 5 6"): the video classes still waiting from videos_next_release_2026-12-12.md.
-- New classes Bristol 35, Bristol 47.7 and Bristol 54.4, each with its films; the Bristol 35.5 refit film on the Bristol Yachts
-- builder page; the two Bristol 38.8 films from mason_43_44.sql (MANITOU IV, GOSSAMER) so they don't wait on the Mason load.
-- Classes and films only: no boats moved or added. Adds only, rerunnable (every insert checks first). No owner names.
-- Titles and channels from YouTube oEmbed, Dec 27 2026. Sizes from Good Old Boat sail data; built counts disagree between sources: left out.
\set ON_ERROR_STOP on
BEGIN;
-- staging can be older than live: add the builder there if it is missing (live has it since Dec 2026)
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', 'Bristol Yachts', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'party' AND label = 'Bristol Yachts' AND merged_into IS NULL);
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Bristol Yachts' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'Bristol Yachts is doubled'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Bristol 38.8' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'Bristol 38.8 is missing or doubled'; END IF;
END $$;

-- 1. the classes
CREATE TEMP TABLE d (label text, url text, designer text) ON COMMIT DROP;
INSERT INTO d VALUES
  ('Bristol 35',   'https://goodoldboat.com/saildata/boat/bristol-35/',  'John G. Alden'),
  ('Bristol 47.7', 'https://goodoldboat.com/saildata/boat/bristol-477/', 'Ted Hood Design Group'),
  ('Bristol 54.4', 'https://goodoldboat.com/saildata/boat/bristol-544/', 'Dieter Empacher');
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'GOB-' || replace(label, 'Bristol ', 'BR'), 'press', url, label || ' sail data', 'Good Old Boat', 'YELLOW_OK', now() FROM d
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source s WHERE s.url = d.url);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', label, 'curator:bj' FROM d
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'design' AND e.label = d.label AND e.merged_into IS NULL);
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT d.label, e.entity_id AS c, (SELECT min(source_id) FROM bronze.source s WHERE s.url = d.url) AS src,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Bristol Yachts' AND merged_into IS NULL) AS yard,
       (SELECT min(entity_id::text)::uuid FROM core.entity WHERE entity_type = 'party' AND merged_into IS NULL
         AND label ILIKE d.designer || '%') AS des   -- designer only when the site already has him: no new people made here
  FROM d JOIN core.entity e ON e.entity_type = 'design' AND e.label = d.label AND e.merged_into IS NULL;
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT c, a, v, src, 'designed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'published figures, Bristol video classes Dec 27 2026', now()
  FROM (SELECT label AS l, a, v FROM d, (VALUES ('vessel_type', '"sail"'::jsonb), ('hull_material', '"Fiberglass"'), ('brand', '"Bristol"')) g(a, v)
        UNION ALL SELECT label, 'design_name', to_jsonb(label) FROM d
        UNION ALL VALUES
    ('Bristol 35', 'loa_ft', '34.65'::jsonb), ('Bristol 35', 'lwl_ft', '23.75'), ('Bristol 35', 'beam_ft', '10'),
    ('Bristol 35', 'draft_max_ft', '5'), ('Bristol 35', 'displacement_lb', '12500'),
    ('Bristol 47.7', 'loa_ft', '47'), ('Bristol 47.7', 'lwl_ft', '37.25'), ('Bristol 47.7', 'beam_ft', '13.17'),
    ('Bristol 47.7', 'draft_max_ft', '11'), ('Bristol 47.7', 'displacement_lb', '34660'), ('Bristol 47.7', 'keel_type', '"Keel and centerboard"'),
    ('Bristol 54.4', 'design_year', '1985')) f(l, a, v)
  JOIN k ON k.label = f.l
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = c AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, src, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), label || ', Bristol Yachts'
  FROM k CROSS JOIN LATERAL (VALUES (des, c, 'designed'), (c, yard, 'built_by')) z(f, t, rel)
 WHERE f IS NOT NULL AND t IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);

-- 2. the films
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=' || v.id, v.channel, v.title, v.sort
  FROM (VALUES
    ('design', 'Bristol 35',     '86iePtpAuiA', 'MATT RANCOURT', 'Trails End, a 1976 Bristol 35', 1),
    ('design', 'Bristol 35',     'MK89IJiAlww', 'Pop Yachts', 'A 1973 Bristol 35, Green Cove Springs, Florida', 2),
    ('design', 'Bristol 35',     'aAaBB0Xqhbw', 'Pop Yachts', 'A 1966 Bristol 35, Green Cove Springs, Florida', 3),
    ('design', 'Bristol 47.7',   'S2AoP30zt-U', 'Arne with the boats', 'Bristol 47.7 walkthrough', 1),
    ('design', 'Bristol 47.7',   'PxmIyoF-TZ8', 'Eric Berger (I Rocky)', 'Bristol 47.7', 2),
    ('design', 'Bristol 54.4',   'VW11zjkF5nI', 'Sunshine Cruising Yachts', 'Ocean Queen, a 1985 Bristol 54', 1),
    ('design', 'Bristol 38.8',   't86vRajutEA', 'YaZu Yachting', 'Manitou IV, a 1986 Bristol 38.8', 5),
    ('design', 'Bristol 38.8',   'ytSnBj-j1Mo', 'EZIYACHT', 'Gossamer, a 1983 Bristol 38.8 in Brisbane, Australia', 6),
    ('party',  'Bristol Yachts', '_tYJjVxQSZM', 'Anchor in Positivity', 'Haul-out: a Bristol 35.5 refit, episode 10', 9)
  ) v(kind, label, id, channel, title, sort)
  JOIN core.entity e ON e.entity_type = v.kind AND e.label = v.label AND e.merged_into IS NULL
ON CONFLICT (entity_id, url) DO NOTHING;

SELECT e.label, count(*) AS films FROM gold.entity_video ev JOIN core.entity e ON e.entity_id = ev.entity_id
 WHERE e.label IN ('Bristol 35', 'Bristol 47.7', 'Bristol 54.4', 'Bristol 38.8', 'Bristol Yachts') AND e.merged_into IS NULL GROUP BY 1 ORDER BY 1;
SELECT k.label, (SELECT label FROM core.entity WHERE entity_id = k.des) AS designer_linked FROM k ORDER BY 1;
COMMIT;
