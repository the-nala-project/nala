-- BJ Dec 12 2026: "Carl Alberg needs to join the designer group". Through mutate.sh, on BJ's word. Rerunnable.
-- Designs: only those credited to Alberg by BOTH alberg30.org's list of his designs and the Wikipedia list.
-- Cape Dory 40: the boats on file (hull numbers CPDAA..., 40.2 x 11.7 ft) are Alberg's sailing cutter, not a trawler; this corrects the Dec 2 entry.
-- Held back (alberg_pending.md): Cape Dory 25, 34, 35, 31, the wide power 40s.
\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE al (label text) ON COMMIT DROP;
INSERT INTO al VALUES ('Cape Dory 26'), ('Cape Dory 27'), ('Cape Dory 28'), ('Cape Dory 30'), ('Cape Dory 32'), ('Cape Dory 33'), ('Cape Dory 36'),
  ('Cape Dory 40'), ('Cape Dory 45'), ('Robinhood 36'), ('Robinhood 36 (2000 on)');
DO $$ BEGIN
  IF (SELECT count(*) FROM al JOIN core.entity e ON e.entity_type = 'design' AND e.label = al.label AND e.merged_into IS NULL) <> 11
  THEN RAISE EXCEPTION 'a class is missing or doubled'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Cape Dory Yachts' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'Cape Dory Yachts is missing or doubled'; END IF;
END $$;

-- 1. the designer
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'ALBERG30-DESIGNS', 'press', 'https://alberg30.org/CarlAlberg/designs.html', 'Boats designed by Carl Alberg', 'Alberg 30 Association', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = 'https://alberg30.org/CarlAlberg/designs.html');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', 'Carl Alberg', 'curator:bj' WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'party' AND label = 'Carl Alberg' AND merged_into IS NULL);
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Carl Alberg' AND merged_into IS NULL) AS ca,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Cape Dory 40' AND merged_into IS NULL) AS c40,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Cape Dory Yachts' AND merged_into IS NULL) AS yard,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://alberg30.org/CarlAlberg/designs.html') AS src;
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at)
SELECT ca, a, v, src, 'curator_observed', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now()
  FROM k, (VALUES ('party_name', '"Carl Alberg"'::jsonb), ('party_role', '"naval_architect"')) f(a, v)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = ca AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT ca, e.entity_id, 'designed', src, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), al.label || ': on the Alberg 30 Association and Wikipedia lists of his designs'
  FROM k, al JOIN core.entity e ON e.entity_type = 'design' AND e.label = al.label AND e.merged_into IS NULL
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.to_entity = e.entity_id AND x.rel_type = 'designed' AND x.recorded_to IS NULL);

-- 2. Cape Dory 40 is a sailing cutter
UPDATE core.claim c SET recorded_to = now() FROM k
 WHERE c.entity_id = c40 AND c.recorded_to IS NULL AND c.asserted_by = 'curator:bj'
   AND (c.attribute, c.value_text) IN (('vessel_type', 'power'), ('power_style', 'trawler'), ('hull_form', 'semi-displacement'));
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT c40, a, v, src, 'designed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'published figures, Cape Dory 40 cutter Dec 12 2026', now()
  FROM k, (VALUES ('vessel_type', '"sail"'::jsonb), ('rig', '"Cutter"'), ('lwl_ft', '30'), ('draft_max_ft', '5.67'), ('displacement_lb', '19500')) f(a, v)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = c40 AND x.attribute = a AND x.recorded_to IS NULL);
-- the registry's 40 ft group mixes the cutter with wider power boats: no longer one power design
UPDATE ref.design_cluster g SET status = 'sail', decided_by = 'curator:bj', decided_at = now() FROM k
 WHERE g.builder = 'Cape Dory Yachts' AND g.length_ft = 40 AND g.design_id = c40 AND g.status = 'power';

-- 3. COMO NO 689150: hull number CPDAA008D586, the same series
CREATE TEMP TABLE nb ON COMMIT DROP AS
SELECT gen_random_uuid() AS hull, k.c40, k.yard, v.*, s.source_id AS usrc, 'Cape Dory 40 by the hull number series CPDAA in the Coast Guard file, snapshot ' || v.snapshot AS why
  FROM k, bronze.uscg_vessel v JOIN bronze.uscg_snapshot s ON s.snapshot = v.snapshot
 WHERE v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot) AND v.official_number = '689150' AND v.hin = 'CPDAA008D586'
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.attribute = 'official_number' AND x.value_text = v.official_number AND x.recorded_to IS NULL AND x.status <> 'rejected');
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', vessel_name || ' (Cape Dory 40 ' || build_year || ') [USCG ' || official_number || ']', 'curator:bj' FROM nb;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, v, p, usrc, 'USCG VesselID ' || vessel_id, 'registry', 'registry', 'extractor:uscg-fleet-v1', 'agent', 'single_source', 'accepted', 'curator:bj', now(), why
  FROM nb, LATERAL (VALUES
    ('official_number', to_jsonb(official_number), '(,)'::daterange),
    ('name',        to_jsonb(vessel_name), daterange((snapshot || '-01')::date, NULL)),
    ('year_built',  to_jsonb(build_year),  '(,)'::daterange),
    ('hin',         to_jsonb(hin),         '(,)'::daterange),
    ('call_sign',   to_jsonb(call_sign),   '(,)'::daterange),
    ('home_port',   to_jsonb(hailing_port || ', ' || hailing_port_state), daterange((snapshot || '-01')::date, NULL)),
    ('uscg_status', to_jsonb('documented'::text), daterange((snapshot || '-01')::date, NULL))) f(a, v, p)
 WHERE v IS NOT NULL;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, usrc, 'USCG VesselID ' || vessel_id, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), why
  FROM nb, LATERAL (VALUES (c40, 'instance_of_design'), (yard, 'hull_built_by')) l(t, rel);

-- 4. BJ Dec 12 2026: the yard's own 1980s sales film for the 330 (the updated Cape Dory 33): builder page first, then the class and Alberg
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=bdQkMi5HiwY', 'SoCalFlorian', 'Cape Dory 330 cutter: the builder''s sales film, late 1980s', 1
  FROM core.entity e WHERE e.merged_into IS NULL AND (e.entity_type, e.label) IN (('party', 'Cape Dory Yachts'), ('party', 'Carl Alberg'), ('design', 'Cape Dory 33'))
ON CONFLICT DO NOTHING;

-- 5. BJ Dec 12 2026: "German frers needs to be added he did some swans and baltics". He is on file with 18 Swans; these four big ones had no designer.
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'German Frers' AND merged_into IS NULL) <> 1 THEN RAISE EXCEPTION 'German Frers is missing or doubled'; END IF;
END $$;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f.entity_id, e.entity_id, 'designed', v.url, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'German Frers design'
  FROM (VALUES ('Nautor Swan Swan 80', 'https://en.wikipedia.org/wiki/Swan_80'), ('Nautor Swan Swan 98', 'https://germanfrers.net/portfolio/nautor-swan/'),
               ('Nautor Swan Swan 100 RS', 'https://en.wikipedia.org/wiki/Swan_100'), ('Nautor Swan Swan 112', 'https://en.wikipedia.org/wiki/Swan_112_RS')) v(l, url)
  JOIN core.entity e ON e.entity_type = 'design' AND e.label = v.l AND e.merged_into IS NULL
  JOIN core.entity f ON f.entity_type = 'party' AND f.label = 'German Frers' AND f.merged_into IS NULL
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.to_entity = e.entity_id AND x.rel_type = 'designed' AND x.recorded_to IS NULL);

SELECT e.label, (SELECT count(*) FROM core.relationship h WHERE h.to_entity = e.entity_id AND h.rel_type = 'instance_of_design' AND h.recorded_to IS NULL) AS boats
  FROM k JOIN core.relationship r ON r.from_entity = ca AND r.rel_type = 'designed' AND r.recorded_to IS NULL JOIN core.entity e ON e.entity_id = r.to_entity ORDER BY 1;
COMMIT;
