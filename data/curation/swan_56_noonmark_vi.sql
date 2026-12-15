-- NOONMARK VI, 1998 Nautor Swan 56, and the broker's film of her (BJ sent it Dec 15 2026).
-- STAGED: needs BJ's word, then mutate.sh. Same form as swan_59_xanadu.sql. No owner named.
-- 2010 Newport Bermuda Race win: broker's page, confirmed by SailRaceWin June 24 2010. Her other race results are the broker's word only: pending, not loaded.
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
SELECT tg, 'broker', u, ti, 'Berthon International', 'YELLOW_OK', now() FROM (VALUES
  ('BERTHON-NOONMARK-VI-FILM', 'https://www.youtube.com/watch?v=CBzxQXioAHk', 'Nautor Swan 56 NOONMARK VI, tour with Ben Cooper'),
  ('BERTHON-NOONMARK-VI', 'https://www.berthoninternational.com/yacht-sales-brokerage/yachts-for-sale/nautor-swan-56-noonmark-vi/', 'Nautor Swan 56, NOONMARK VI')) z(tg, u, ti)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = u);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('hull', 'NOONMARK VI (Nautor Swan 56 1998)'), ('listing', 'Nautor Swan 56 1998 [Berthon NOONMARK VI]')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'NOONMARK VI (Nautor Swan 56 1998)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'listing' AND label = 'Nautor Swan 56 1998 [Berthon NOONMARK VI]' AND merged_into IS NULL) AS listing,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 56' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) AS yard,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=CBzxQXioAHk') AS film,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.berthoninternational.com/yacht-sales-brokerage/yachts-for-sale/nautor-swan-56-noonmark-vi/') AS page;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, p, s, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'NOONMARK VI, BJ Dec 15 2026', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (hull, 'name', '"NOONMARK VI"'::jsonb, '(,)'::daterange, film, NULL::text),
    (hull, 'year_built', '1998'::jsonb, '(,)'::daterange, page, NULL::text),
    (hull, 'loa_ft', '57.5'::jsonb, '(,)'::daterange, page, '17.53 m'),
    (hull, 'beam_ft', '15.58'::jsonb, '(,)'::daterange, page, '4.74 m'),
    (hull, 'draft_max_ft', '9.83'::jsonb, '(,)'::daterange, page, '3.0 m; deeper than the 8.86 ft standard keel on the class page'),
    (hull, 'displacement_lb', '42990'::jsonb, '(,)'::daterange, page, '19,500 kg'),
    (listing, 'listing_status', '"active"'::jsonb, '[2026-12-15,2026-12-16)'::daterange, page, 'On the broker''s page Dec 15 2026'),
    (listing, 'listing_url', '"https://www.berthoninternational.com/yacht-sales-brokerage/yachts-for-sale/nautor-swan-56-noonmark-vi/"'::jsonb, '(,)'::daterange, page, NULL::text)) f(e, a, v, p, s, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, film, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'NOONMARK VI, BJ Dec 15 2026'
  FROM b CROSS JOIN LATERAL (VALUES (hull, cls, 'instance_of_design'), (hull, yard, 'hull_built_by'), (listing, hull, 'listing_of')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
SELECT hull, 'https://www.youtube.com/watch?v=CBzxQXioAHk', 'Berthon International', 'NOONMARK VI, a 1998 Swan 56, shown by Ben Cooper', DATE '2026-11-24' FROM b
ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, 'https://www.youtube.com/watch?v=CBzxQXioAHk', 'Berthon International', 'NOONMARK VI, a 1998 Swan 56, shown by Ben Cooper', (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = cls) FROM b
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = cls AND v.url = 'https://www.youtube.com/watch?v=CBzxQXioAHk');
INSERT INTO bronze.race_result (race, year, yacht, design, division, place_div, source)
SELECT 'Newport Bermuda Race', 2010, 'Noonmark VI', 'Swan 56', 'Gibbs Hill Lighthouse', 1, 'sailracewin.blogspot.com, June 24 2010; Berthon International'
 WHERE NOT EXISTS (SELECT 1 FROM bronze.race_result WHERE race = 'Newport Bermuda Race' AND year = 2010 AND yacht = 'Noonmark VI');
INSERT INTO gold.hull_race (hull_id, result_id, method, status, decided_at)
SELECT b.hull, r.result_id, 'curator: NOONMARK VI, BJ Dec 15 2026', 'accepted', now() FROM b
  JOIN bronze.race_result r ON r.race = 'Newport Bermuda Race' AND r.year = 2010 AND r.yacht = 'Noonmark VI'
ON CONFLICT (hull_id, result_id) DO NOTHING;
SELECT hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts, (SELECT count(*) FROM gold.entity_video WHERE entity_id = cls) AS class_films FROM b;
COMMIT;
