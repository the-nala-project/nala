-- BJ Dec 12 2026: "here is another load to stage". Bristol Yachts with the 38.8, 39, 40, 41.1, 43.3 and 45.5, and his videos. Adds only; rerunnable.
-- Boats: builder Bristol (or C.J. Pearson dba Bristol) or a BTY hull number, at the size of the class in the Coast Guard file.
-- 39 and 40 are one hull; renamed from the 1972 models (Practical Sailor). Boats of 1970-71 and odd sizes are held: bristol_pending.md.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Ted Hood Design Group' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'Ted Hood Design Group is missing or doubled'; END IF;
END $$;

-- 1. the builder
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'WP-BRISTOL', 'press', 'https://en.wikipedia.org/wiki/Bristol_Yachts', 'Bristol Yachts', 'Wikipedia', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = 'https://en.wikipedia.org/wiki/Bristol_Yachts');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', 'Bristol Yachts', 'curator:bj' WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'party' AND label = 'Bristol Yachts' AND merged_into IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT e.entity_id, a, v, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://en.wikipedia.org/wiki/Bristol_Yachts'),
       'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Bristol Yachts, BJ Dec 12 2026', now()
  FROM core.entity e, (VALUES ('party_name', '"Bristol Yachts"'::jsonb), ('party_role', '"builder"'), ('location', '"Bristol, RI"'),
                              ('party_status', '"defunct"'), ('service_specialty', '"closed 1997"')) f(a, v)
 WHERE e.entity_type = 'party' AND e.label = 'Bristol Yachts' AND e.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e.entity_id AND x.attribute = a AND x.recorded_to IS NULL);

-- 2. the classes
CREATE TEMP TABLE d (label text, url text, pub text) ON COMMIT DROP;
INSERT INTO d VALUES
  ('Bristol 38.8', 'https://goodoldboat.com/saildata/boat/bristol-388/', 'Good Old Boat'), ('Bristol 39', 'https://goodoldboat.com/saildata/boat/bristol-39/', 'Good Old Boat'),
  ('Bristol 40', 'https://goodoldboat.com/saildata/boat/bristol-40/', 'Good Old Boat'),    ('Bristol 41.1', 'https://goodoldboat.com/saildata/boat/bristol-411/', 'Good Old Boat'),
  ('Bristol 43.3', 'https://en.wikipedia.org/wiki/Bristol_Yachts', 'Wikipedia'),           ('Bristol 45.5', 'https://goodoldboat.com/saildata/boat/bristol-455/', 'Good Old Boat');
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'GOB-' || replace(label, 'Bristol ', 'BR'), 'press', url, label || ' sail data', pub, 'YELLOW_OK', now() FROM d
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source s WHERE s.url = d.url);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', label, 'curator:bj' FROM d WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'design' AND e.label = d.label AND e.merged_into IS NULL);
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT d.label, e.entity_id AS c, (SELECT min(source_id) FROM bronze.source s WHERE s.url = d.url) AS src,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Bristol Yachts' AND merged_into IS NULL) AS yard,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Ted Hood Design Group' AND merged_into IS NULL) AS hood
  FROM d JOIN core.entity e ON e.entity_type = 'design' AND e.label = d.label AND e.merged_into IS NULL;
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT c, a, v, src, 'designed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'published figures, Bristol Dec 12 2026', now()
  FROM (SELECT label AS l, a, v FROM d, (VALUES ('vessel_type', '"sail"'::jsonb), ('hull_material', '"Fiberglass"'), ('brand', '"Bristol"')) g(a, v)
        UNION ALL SELECT label, 'design_name', to_jsonb(label) FROM d
        UNION ALL VALUES
    ('Bristol 38.8', 'design_year', '1982'::jsonb), ('Bristol 38.8', 'loa_ft', '38.25'), ('Bristol 38.8', 'lwl_ft', '30.58'), ('Bristol 38.8', 'beam_ft', '12.08'),
    ('Bristol 38.8', 'draft_max_ft', '10.3'), ('Bristol 38.8', 'displacement_lb', '19150'), ('Bristol 38.8', 'keel_type', '"Keel and centerboard"'),
    ('Bristol 39', 'design_year', '1966'), ('Bristol 39', 'loa_ft', '39'), ('Bristol 39', 'lwl_ft', '27.54'), ('Bristol 39', 'beam_ft', '10.75'),
    ('Bristol 39', 'draft_max_ft', '5.4'), ('Bristol 39', 'displacement_lb', '17580'),
    ('Bristol 40', 'loa_ft', '40.17'), ('Bristol 40', 'lwl_ft', '27.54'), ('Bristol 40', 'beam_ft', '10.75'),
    ('Bristol 40', 'draft_max_ft', '5.37'), ('Bristol 40', 'displacement_lb', '17580'),
    ('Bristol 41.1', 'design_year', '1981'), ('Bristol 41.1', 'loa_ft', '41.14'), ('Bristol 41.1', 'lwl_ft', '33.33'), ('Bristol 41.1', 'beam_ft', '12.92'),
    ('Bristol 41.1', 'draft_max_ft', '10'), ('Bristol 41.1', 'displacement_lb', '26530'), ('Bristol 41.1', 'keel_type', '"Keel and centerboard"'),
    ('Bristol 45.5', 'design_year', '1979'), ('Bristol 45.5', 'loa_ft', '45.25'), ('Bristol 45.5', 'lwl_ft', '37.25'), ('Bristol 45.5', 'beam_ft', '13.16'),
    ('Bristol 45.5', 'draft_max_ft', '11'), ('Bristol 45.5', 'displacement_lb', '34660'), ('Bristol 45.5', 'keel_type', '"Keel and centerboard"')) f(l, a, v)
  JOIN k ON k.label = f.l
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = c AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, src, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), label || ', Ted Hood design for Bristol Yachts'
  FROM k CROSS JOIN LATERAL (VALUES (hood, c, 'designed'), (c, yard, 'built_by')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);

-- 3. the boats
CREATE TEMP TABLE nb ON COMMIT DROP AS
SELECT gen_random_uuid() AS hull, k.label AS cls, k.c, k.yard, v.*, s.source_id AS usrc,
       k.label || ' by builder or hull number, size and year in the Coast Guard file, snapshot ' || v.snapshot AS why
  FROM (SELECT u.*, coalesce(nullif(u.hin, ''), u.hull_number, '') AS h FROM bronze.uscg_vessel u) v
  JOIN bronze.uscg_snapshot s ON s.snapshot = v.snapshot
  JOIN k ON k.label = CASE
       WHEN v.h ~ '^BTY455' THEN CASE WHEN v.breadth_ft BETWEEN 13.0 AND 13.2 THEN 'Bristol 45.5' END
       WHEN v.length_ft BETWEEN 38.2 AND 38.4 AND v.breadth_ft BETWEEN 12.0 AND 12.1 THEN 'Bristol 38.8'
       WHEN v.length_ft BETWEEN 39.1 AND 39.2 AND v.breadth_ft BETWEEN 10.7 AND 10.8 AND v.build_year BETWEEN 1966 AND 1969 THEN 'Bristol 39'
       WHEN v.length_ft BETWEEN 39.1 AND 40.2 AND v.breadth_ft BETWEEN 10.7 AND 10.9 AND (v.build_year BETWEEN 1972 AND 1987 OR v.h ~ '^BTY40') THEN 'Bristol 40'
       WHEN v.length_ft BETWEEN 41.0 AND 41.2 AND v.breadth_ft BETWEEN 12.8 AND 13.0 THEN 'Bristol 41.1'
       WHEN v.length_ft BETWEEN 43.0 AND 43.3 AND v.breadth_ft BETWEEN 12.9 AND 13.0 AND coalesce(v.build_year, 1988) >= 1986 THEN 'Bristol 43.3'
       WHEN v.length_ft BETWEEN 45.2 AND 45.5 AND v.breadth_ft BETWEEN 13.1 AND 13.2 THEN 'Bristol 45.5' END
 WHERE v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot) AND v.official_number IS NOT NULL
   AND (v.h ~ '^(BTY|BYT)' OR v.builder ~* '^bristol y|pearson.*bristol')
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.attribute = 'official_number' AND x.value_text = v.official_number AND x.recorded_to IS NULL AND x.status <> 'rejected');
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', coalesce(vessel_name, '(no name)') || ' (' || cls || coalesce(' ' || build_year, '') || ') [USCG ' || official_number || ']', 'curator:bj' FROM nb;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, v, p, usrc, 'USCG VesselID ' || vessel_id, 'registry', 'registry', 'extractor:uscg-fleet-v1', 'agent', 'single_source', 'accepted', 'curator:bj', now(), why
  FROM nb, LATERAL (VALUES
    ('official_number', to_jsonb(official_number), '(,)'::daterange),
    ('name',        to_jsonb(vessel_name), daterange((snapshot || '-01')::date, NULL)),
    ('year_built',  to_jsonb(build_year),  '(,)'::daterange),
    ('hin',         to_jsonb(CASE WHEN h ~ '^BTY' THEN h END), '(,)'::daterange),
    ('hull_no',     to_jsonb(CASE WHEN hull_number ~ '^[0-9]{1,3}$' THEN ltrim(hull_number, '0') END), '(,)'::daterange),
    ('call_sign',   to_jsonb(call_sign),   '(,)'::daterange),
    ('home_port',   to_jsonb(hailing_port || ', ' || hailing_port_state), daterange((snapshot || '-01')::date, NULL)),
    ('uscg_status', to_jsonb('documented'::text), daterange((snapshot || '-01')::date, NULL))) f(a, v, p)
 WHERE v IS NOT NULL;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, usrc, 'USCG VesselID ' || vessel_id, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), why
  FROM nb, LATERAL (VALUES (c, 'instance_of_design'), (yard, 'hull_built_by')) l(t, rel);

-- 4. BJ's videos on the class pages
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=' || v.id, v.channel, v.title, v.sort
  FROM (VALUES
    ('Shannon 38', 'oEK98KcG3r8', 'Hold Fast!', 'Great Sailboat - Shannon 38', 4),
    ('Bristol 38.8', 'rXs15S75_fc', 'Jason''s Yachts', 'Bristol 38.8 - Meridian - Video Tour', 1),
    ('Bristol 38.8', 'vDg5GW66pmA', 'Integrity Yacht Sales', 'S/V Rigel, 1985 Bristol 38.8', 2),
    ('Bristol 38.8', 'iQ0w7k5Gn1U', 'Pop Yachts', '1982 Bristol 38.8 in Kittery, Maine - Dreamer', 3),
    ('Bristol 38.8', 'AFxtxsrLWpA', 'Eric Berger (I Rocky)', 'Bristol 38.8', 4),
    ('Bristol 39', 's9dDRl3jGZw', 'East Coast Yacht Sales', 'Signe, 1967 Bristol 39, restored', 1),
    ('Bristol 40', 'K5PNJ-UovBg', 'Practical Sailor', 'Bristol 40 for $40,000 - Can You Make it Work?', 1),
    ('Bristol 40', 'SR6YANb4TW4', 'East Coast Yacht Sales', '1981 Bristol 40 "Whistler" - Walkthrough Tour', 2),
    ('Bristol 40', '_AsUrR5XaOk', 'Little Yacht Sales', '1982 Bristol 40, Kemah Texas - Marquesa', 3),
    ('Bristol 40', '2gIQdsygw-s', 'Martin Bird and Associates', '1970 Bristol 40 Yawl in Annapolis Maryland - Chesapeake', 4),
    ('Bristol 40', '3y9LuSiJZ9k', 'Little Yacht Sales', '1979 Bristol 40, Kemah Texas', 5),
    ('Bristol 41.1', 'Dx6kXPgH0kg', 'David Walters Yachts', '1982 Bristol 41.1 | CIRSIUM - Ted Hood Shoal Draft Center Cockpit Cruiser', 1),
    ('Bristol 41.1', 'h_41GREyN48', 'Jordan Yacht and Ship Company', 'Bristol 41.1 - "Dreamseeker 2", center cockpit, furling boom refit', 2),
    ('Bristol 41.1', 'XDWuxjCfvkI', 'East Coast Yacht Sales', '1985 Bristol 41.1 Aft Cockpit - Orion', 3),
    ('Bristol 41.1', 'LDfrsBbdDNo', 'EZIYACHT', 'Ted Hood Centre Cockpit Classic Yacht - Bristol 41.1 - Takalani', 4),
    ('Bristol 41.1', 'OVjqkDEaes4', 'Horizon Yachts International', 'Bristol 41.1 Centre Cockpit in Grenada - Santiago II', 5),
    ('Bristol 41.1', 'a7qOIqNxzqo', 'boatshedboats', 'Bristol 41.1 Center Cockpit Cutter Sloop - Boatshed', 6),
    ('Bristol 41.1', 'j0604hdz6Xo', 'OnlySails', 'Bristol 41.1. Full walk through and tour - Windover', 7),
    ('Bristol 41.1', 'b36WwYgH2Q8', 'Snug Harbor', '1981 Bristol 41.1 Center Cockpit', 8),
    ('Bristol 41.1', 'LqQAvV6g9SA', 'masalajeff', '1987 Bristol 41.1 Walk-around (no audio)', 9),
    ('Bristol 43.3', 'sqBiXLqP-WI', 'Beth''s Boat Tours', '1986 Bristol 43.3, center cockpit', 1),
    ('Bristol 43.3', 'su52xU1BEDQ', 'Sarah Strauch', 'Bristol 43.3 Center Cockpit, one owner, Ted Hood Design', 2),
    ('Bristol 45.5', '9oO7X65L6Es', 'Martin Bird and Associates', '1990 Bristol 45.5 Aft Cockpit, Oxford Maryland - Egret', 1),
    ('Bristol 45.5', 'XXQpqRknYXc', 'Integrity Yacht Sales', '1983 Bristol 45.5 - Astral', 2),
    ('Bristol 45.5', 'v-MosfTCwu8', 'YaZu Yachting', '1983 Bristol 45.5 - Pearl', 3)) v(l, id, channel, title, sort)
  JOIN core.entity e ON e.entity_type = 'design' AND e.label = v.l AND e.merged_into IS NULL
ON CONFLICT DO NOTHING;

-- 5. five films go on the boat's own page too: name, model and (where given) year agree with the registry
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
SELECT x.entity_id, 'https://www.youtube.com/watch?v=' || v.id, v.channel, v.title, 'Name and model match USCG ' || v.num
  FROM (VALUES
    ('677940', 'rXs15S75_fc', 'Jason''s Yachts', 'Bristol 38.8 - Meridian - Video Tour'),
    ('644144', 'SR6YANb4TW4', 'East Coast Yacht Sales', '1981 Bristol 40 "Whistler" - Walkthrough Tour'),
    ('695500', 'XDWuxjCfvkI', 'East Coast Yacht Sales', '1985 Bristol 41.1 Aft Cockpit'),
    ('958136', '9oO7X65L6Es', 'Martin Bird and Associates', '1990 Bristol 45.5 Aft Cockpit - Egret'),
    ('666490', 'XXQpqRknYXc', 'Integrity Yacht Sales', '1983 Bristol 45.5 - Astral')) v(num, id, channel, title)
  JOIN core.claim x ON x.attribute = 'official_number' AND x.value_text = v.num AND x.recorded_to IS NULL AND x.status = 'accepted'
ON CONFLICT DO NOTHING;

SELECT k.label, count(r.*) AS boats, (SELECT count(*) FROM gold.entity_video x WHERE x.entity_id = k.c) AS videos
  FROM k LEFT JOIN core.relationship r ON r.to_entity = k.c AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL GROUP BY k.label, k.c ORDER BY 1;
SELECT count(*) AS boat_videos FROM gold.hull_video WHERE note LIKE 'Name and model match USCG%';
COMMIT;
