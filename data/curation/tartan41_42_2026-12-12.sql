-- BJ Dec 12 2026: "Yes, build both" (Tartan 41 and Tartan 42). Through mutate.sh. Adds only; rerunnable.
-- 41: the Coast Guard file names Tartan as builder, 1972-1976, 40.5-40.7 ft x 12.2-12.3 ft.
-- 42: a TAR42 hull number, or Tartan as builder, 1980-1984, 42.0 ft x 12.2-12.3 ft.
-- Plus FIDELIS 963370: the FREELANCER of the sale video, by the number on her hull.
-- Held back (tartan41_42_pending.md): same-size boats with no builder named, TRADE WINDS 1060771, the 13.3 ft wide 41s of 1975-77.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label IN ('Tartan Marine', 'Sparkman & Stephens') AND merged_into IS NULL) <> 2
  THEN RAISE EXCEPTION 'Tartan Marine or Sparkman & Stephens is missing or doubled'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Tartan 40' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'Tartan 40 is missing or doubled'; END IF;
END $$;

-- 1. the classes
CREATE TEMP TABLE d (label text, url text, design_no text) ON COMMIT DROP;
INSERT INTO d VALUES ('Tartan 41', 'https://goodoldboat.com/saildata/boat/tartan-41/', '2095'),
                     ('Tartan 42', 'https://goodoldboat.com/saildata/boat/tartan-t42/', '2095.2');
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'GOB-' || replace(label, 'Tartan ', 'T'), 'press', url, label || ' sail data', 'Good Old Boat', 'YELLOW_OK', now() FROM d
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source s WHERE s.url = d.url);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', label, 'curator:bj' FROM d
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'design' AND e.label = d.label AND e.merged_into IS NULL);
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT d.label, d.design_no, e.entity_id AS c,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Tartan Marine' AND merged_into IS NULL) AS yard,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Sparkman & Stephens' AND merged_into IS NULL) AS sns,
       (SELECT min(source_id) FROM bronze.source s WHERE s.url = d.url) AS src
  FROM d JOIN core.entity e ON e.entity_type = 'design' AND e.label = d.label AND e.merged_into IS NULL;
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT c, a, v, src, 'designed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'published figures, Tartan 41 and 42 Dec 12 2026', now()
  FROM (VALUES
    ('Tartan 41', 'vessel_type', '"sail"'::jsonb), ('Tartan 41', 'hull_material', '"Fiberglass"'), ('Tartan 41', 'brand', '"Tartan"'),
    ('Tartan 41', 'design_name', '"Tartan 41"'), ('Tartan 41', 'design_number', '"2095"'), ('Tartan 41', 'design_year', '1972'),
    ('Tartan 41', 'loa_ft', '40.63'), ('Tartan 41', 'lwl_ft', '32.67'), ('Tartan 41', 'beam_ft', '12.25'), ('Tartan 41', 'draft_max_ft', '6.8'),
    ('Tartan 41', 'displacement_lb', '17850'), ('Tartan 41', 'keel_type', '"Fin keel, rudder on a skeg"'),
    ('Tartan 42', 'vessel_type', '"sail"'), ('Tartan 42', 'hull_material', '"Fiberglass"'), ('Tartan 42', 'brand', '"Tartan"'),
    ('Tartan 42', 'design_name', '"Tartan 42"'), ('Tartan 42', 'design_number', '"2095.2"'), ('Tartan 42', 'design_year', '1980'),
    ('Tartan 42', 'loa_ft', '42'), ('Tartan 42', 'lwl_ft', '32'), ('Tartan 42', 'beam_ft', '12.25'), ('Tartan 42', 'draft_max_ft', '6.92'),
    ('Tartan 42', 'displacement_lb', '22000'), ('Tartan 42', 'keel_type', '"Fin keel, rudder on a skeg"'), ('Tartan 42', 'hulls_built', '34')) f(l, a, v)
  JOIN k ON k.label = f.l
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = c AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, src, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), label || ', S&S design ' || design_no
  FROM k CROSS JOIN LATERAL (VALUES (sns, c, 'designed'), (c, yard, 'built_by')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);

-- 2. the boats
CREATE TEMP TABLE nb ON COMMIT DROP AS
SELECT gen_random_uuid() AS hull, k.label AS cls, k.c, k.yard, v.*, s.source_id AS usrc,
       CASE WHEN v.official_number = '963370' THEN 'Tartan 41 in the 2021 sale video as FREELANCER, San Diego: number on the hull read by BJ as 9633.. and in the stills as ..370'
       ELSE k.label || CASE WHEN v.hin42 THEN ' by the hull number' ELSE ' by builder, size and year' END || ' in the Coast Guard file, snapshot ' || v.snapshot END AS why
  FROM (SELECT u.*, coalesce(u.hin, '') ~ '^TART?42' OR coalesce(u.hull_number, '') ~ '^TART?42' AS hin42 FROM bronze.uscg_vessel u) v
  JOIN bronze.uscg_snapshot s ON s.snapshot = v.snapshot
  JOIN k ON k.label = CASE
       WHEN v.hin42 THEN 'Tartan 42'
       WHEN v.official_number = '963370' THEN 'Tartan 41'   -- FIDELIS, filmed as FREELANCER
       WHEN v.builder ~* 'tartan' AND v.breadth_ft BETWEEN 12.2 AND 12.3 AND v.length_ft = 42 AND v.build_year BETWEEN 1980 AND 1984 THEN 'Tartan 42'
       WHEN v.builder ~* 'tartan' AND v.breadth_ft BETWEEN 12.2 AND 12.3 AND v.length_ft BETWEEN 40.5 AND 40.7 AND v.build_year BETWEEN 1972 AND 1976 THEN 'Tartan 41' END
 WHERE v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot) AND v.official_number IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.attribute = 'official_number' AND x.value_text = v.official_number
                      AND x.recorded_to IS NULL AND x.status <> 'rejected');
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', coalesce(vessel_name, '(no name)') || ' (' || cls || coalesce(' ' || build_year, '') || ') [USCG ' || official_number || ']', 'curator:bj' FROM nb;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, v, p, usrc, 'USCG VesselID ' || vessel_id, 'registry', 'registry', 'extractor:uscg-fleet-v1', 'agent', 'single_source', 'accepted', 'curator:bj', now(), why
  FROM nb, LATERAL (VALUES
    ('official_number', to_jsonb(official_number), '(,)'::daterange),
    ('name',        to_jsonb(vessel_name), daterange((snapshot || '-01')::date, NULL)),
    ('year_built',  to_jsonb(build_year),  '(,)'::daterange),
    ('hin',         to_jsonb(CASE WHEN hin ~ '^TAR\d{5}' THEN hin WHEN hull_number ~ '^TAR\d{5}' THEN hull_number END), '(,)'::daterange),
    ('hull_no',     to_jsonb(CASE WHEN hull_number ~ '^[0-9]{1,3}$' THEN ltrim(hull_number, '0') END), '(,)'::daterange),
    ('call_sign',   to_jsonb(call_sign),   '(,)'::daterange),
    ('home_port',   to_jsonb(hailing_port || ', ' || hailing_port_state), daterange((snapshot || '-01')::date, NULL)),
    ('uscg_status', to_jsonb('documented'::text), daterange((snapshot || '-01')::date, NULL))) f(a, v, p)
 WHERE v IS NOT NULL;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, usrc, 'USCG VesselID ' || vessel_id, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), why
  FROM nb, LATERAL (VALUES (c, 'instance_of_design'), (yard, 'hull_built_by')) l(t, rel);

-- 3. the registry's size group: only the 42 is one design. The 41 ft group mixes four designs and stays undecided.
UPDATE ref.design_cluster g SET status = 'sail', model_name = 'Tartan 42', design_id = k.c, year_max = 1984, decided_by = 'curator:bj', decided_at = now()
  FROM k WHERE k.label = 'Tartan 42' AND g.builder = 'Tartan Marine' AND g.length_ft = 42 AND g.year_min = 0 AND g.design_id IS NULL;

-- 4. BJ's videos, on the class pages (no boat is proven yet)
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=' || v.id, v.channel, v.title, v.sort
  FROM (VALUES
    ('Tartan 40', 'wVe2VqPkSdY', 'Martin Bird and Associates', '1989 Tartan 40 *SOLD* Annapolis Maryaland - Algonquin', 4),
    ('Tartan 40', 'SX1BzYsyBoM', 'BestBoatUSA', 'Tartan 40 Sorens Sun Part II', 5),
    ('Tartan 41', 'S1aUQOIFlRM', 'California Yacht Sales', '1973 Tartan T-41 Walkthrough | California Yacht Sales', 1),
    ('Tartan 41', '7rAK1xjWm0c', 'Barrie North', 'Tartan 41 romping through 20kn and 6'' swell', 2),
    ('Tartan 41', 'MW1X0gJlvug', 'Carol Clegg Coaching', 'Khaya Manzi Tartan 41 prepping for launch Boatyard Bonaire', 3),
    ('Tartan 41', 'weizPQ2hkxo', 'Boat Tour Tv', 'BOAT TOUR $129,000 TARTAN 41'' Bluewater Performance Cruising Sailboat. Racing heritage and Speed!', 4),
    ('Tartan 42', 'toyDLnCqusw', 'Pop Yachts', '1981 Tartan 42 in Panama City, Florida', 1),
    ('Tartan 42', 'HC_lDAGypEc', 'Jerry Higgins', 'West Point Sail on a Tartan 42', 2),
    ('Tartan 37', 'qmI5zbLEdMQ', 'Yacht Service Ltd.', 'Tartan 37 Rebuild Intro', 9),
    ('Tartan 37', 'TUIdvUeeQPg', 'Yacht Service Ltd.', 'Tartan 37'' Stripping', 10),
    ('Tartan 37', 'NvbSl9kJ1yc', 'Yacht Service Ltd.', 'Yacht Service Ltd, Amityville NY - Tartan 37 Refit Completion', 11),
    ('Tartan 37', 'CXSgSe2kowc', 'Yacht Service Ltd.', 'Yacht Refitting - The Tartan 37 Project', 12)) v(l, id, channel, title, sort)
  JOIN core.entity e ON e.entity_type = 'design' AND e.label = v.l AND e.merged_into IS NULL
ON CONFLICT DO NOTHING;

-- 5. FIDELIS 963370 is the former FREELANCER: the sale video goes on her own page, and gives the year the registry lacks
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'YT-T41-FREELANCER', 'press', 'https://www.youtube.com/watch?v=S1aUQOIFlRM', '1973 Tartan T-41 Walkthrough | California Yacht Sales', 'California Yacht Sales', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=S1aUQOIFlRM');
CREATE TEMP TABLE f ON COMMIT DROP AS SELECT x.entity_id AS hull FROM core.claim x WHERE x.attribute = 'official_number' AND x.value_text = '963370' AND x.recorded_to IS NULL AND x.status = 'accepted';
INSERT INTO core.claim (entity_id, attribute, value, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, 'year_built', '1973', (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=S1aUQOIFlRM'), 'video', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'Year from the broker''s sale video; she was then FREELANCER'
  FROM f WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = f.hull AND x.attribute = 'year_built' AND x.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
SELECT hull, 'https://www.youtube.com/watch?v=S1aUQOIFlRM', 'California Yacht Sales', '1973 Tartan 41 walkthrough, under her earlier name FREELANCER', 'Number on the hull matches USCG 963370' FROM f
ON CONFLICT DO NOTHING;
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
SELECT hull, 'https://www.youtube.com/watch?v=weizPQ2hkxo', 'Boat Tour Tv', 'Boat tour, 1973 Tartan 41, under her earlier name FREELANCER', 'FREELANCER, San Diego on the transom in the video still; same boat as S1aUQOIFlRM' FROM f
ON CONFLICT DO NOTHING;

SELECT k.label, count(*) AS boats, (SELECT count(*) FROM gold.entity_video x WHERE x.entity_id = k.c) AS videos
  FROM k JOIN core.relationship r ON r.to_entity = k.c AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL GROUP BY k.label, k.c ORDER BY 1;
SELECT split_part(split_part(e.label, '(', 2), ')', 1) AS boat, e.label FROM k JOIN core.relationship r ON r.to_entity = k.c AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL
  JOIN core.entity e ON e.entity_id = r.from_entity ORDER BY 1, 2;
COMMIT;
