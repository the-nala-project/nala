-- Nautor Swan 56 hull 009, the centerboarder, and the broker's film of her (BJ sent it and said yes Dec 14 2026).
-- Her name is not given. German Frers design. Class figures from Wikipedia. No owner named.
-- Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 56' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Nautor Swan 56 class'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one builder'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tg, k, u, ti, pb, 'YELLOW_OK', now() FROM (VALUES
  ('YACHTFULL-SWAN56CB', 'broker', 'https://www.youtube.com/watch?v=z1TJESrYiGA', 'Swan 56 Centerboard', 'YachtFull International'),
  ('YACHTFOCUS-SWAN56CB', 'broker', 'https://www.yachtfocus.com/en/boat/1999-nautor-swan-56-centerboard----009-6050063/', '1999 Nautor Swan 56 Centerboard 009', 'Yachtfocus'),
  ('WIKI-SWAN56', 'press', 'https://en.wikipedia.org/wiki/Swan_56', 'Swan 56', 'Wikipedia')) z(tg, k, u, ti, pb)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = u);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('hull', '? (Nautor Swan 56 1999) [YachtFull hull 009]'), ('listing', 'Nautor Swan 56 1999 [YachtFull hull 009]')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = '? (Nautor Swan 56 1999) [YachtFull hull 009]' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'listing' AND label = 'Nautor Swan 56 1999 [YachtFull hull 009]' AND merged_into IS NULL) AS listing,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 56' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) AS yard,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=z1TJESrYiGA') AS film;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, p, s, 'text', bs, 'curator:bj', 'curator', cf, 'accepted', 'curator:bj', now(), 'Swan 56 centerboarder, BJ Dec 14 2026', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (hull, 'year_built', '1999'::jsonb, '(,)'::daterange, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.yachtfocus.com/en/boat/1999-nautor-swan-56-centerboard----009-6050063/'), 'broker_claimed', 'broker_claimed', 'Hull number 009'),
    (hull, 'draft_min_ft', '6.46'::jsonb, '(,)'::daterange, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=z1TJESrYiGA'), 'broker_claimed', 'broker_claimed', '1.97 m, board up'),
    (hull, 'draft_max_ft', '13.02'::jsonb, '(,)'::daterange, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=z1TJESrYiGA'), 'broker_claimed', 'broker_claimed', '3.97 m, board down. The only Swan 56 built with a centerboard, says the broker'),
    (listing, 'listing_status', '"active"'::jsonb, '[2022-03-05,2022-03-06)'::daterange, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=z1TJESrYiGA'), 'broker_claimed', 'broker_claimed', 'For sale when the film was posted'),
    (listing, 'listing_url', '"https://www.youtube.com/watch?v=z1TJESrYiGA"'::jsonb, '(,)'::daterange, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=z1TJESrYiGA'), 'broker_claimed', 'broker_claimed', NULL::text),
    (cls, 'loa_ft', '57.51'::jsonb, '(,)'::daterange, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://en.wikipedia.org/wiki/Swan_56'), 'designed', 'single_source', NULL::text),
    (cls, 'lwl_ft', '49.48'::jsonb, '(,)'::daterange, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://en.wikipedia.org/wiki/Swan_56'), 'designed', 'single_source', NULL::text),
    (cls, 'beam_ft', '15.52'::jsonb, '(,)'::daterange, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://en.wikipedia.org/wiki/Swan_56'), 'designed', 'single_source', NULL::text),
    (cls, 'draft_max_ft', '8.86'::jsonb, '(,)'::daterange, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://en.wikipedia.org/wiki/Swan_56'), 'designed', 'single_source', 'Standard fin keel'),
    (cls, 'displacement_lb', '43000'::jsonb, '(,)'::daterange, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://en.wikipedia.org/wiki/Swan_56'), 'designed', 'single_source', NULL::text),
    (cls, 'ballast_lb', '13700'::jsonb, '(,)'::daterange, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://en.wikipedia.org/wiki/Swan_56'), 'designed', 'single_source', NULL::text)) f(e, a, v, p, s, bs, cf, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, film, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'Swan 56 centerboarder, BJ Dec 14 2026'
  FROM b CROSS JOIN LATERAL (VALUES (hull, cls, 'instance_of_design'), (hull, yard, 'hull_built_by'), (listing, hull, 'listing_of')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
SELECT hull, 'https://www.youtube.com/watch?v=z1TJESrYiGA', 'YachtFull International', 'Swan 56 hull 009, the centerboarder', DATE '2022-03-05' FROM b
ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, 'https://www.youtube.com/watch?v=z1TJESrYiGA', 'YachtFull International', 'Swan 56 hull 009, the centerboarder', (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = cls) FROM b
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = cls AND v.url = 'https://www.youtube.com/watch?v=z1TJESrYiGA');
SELECT hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts, (SELECT count(*) FROM core.claim WHERE entity_id = cls) AS class_facts FROM b;
COMMIT;
