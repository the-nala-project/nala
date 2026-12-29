-- FOUR WINDS, 1973 Nautor Swan 44 (S&S design 2112), and the broker's film of her (BJ sent it Dec 14 2026).
-- Hull 14 of 76, launched June 1973 as FOUR WINDS II, later MOHAWK (broker's notes). Another listing says hull 25: kept as a note only.
-- Film first posted Jan 15 2024 to sell her; its title now says SOLD. Owners never named. Not in the Coast Guard file.
-- Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 44' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Nautor Swan 44 class'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Nautor''s Swan'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'GRABAU-FOUR-WINDS', 'broker', 'https://www.youtube.com/watch?v=6tUex1McfJg', '[NOW SOLD] 1973 NAUTOR SWAN 44 Four Winds', 'Grabau International', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=6tUex1McfJg');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('hull', 'FOUR WINDS (Nautor Swan 44 1973)'), ('listing', 'Nautor Swan 44 1973 [Grabau International FOUR WINDS]')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'FOUR WINDS (Nautor Swan 44 1973)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'listing' AND label = 'Nautor Swan 44 1973 [Grabau International FOUR WINDS]' AND merged_into IS NULL) AS listing,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 44' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) AS yard,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=6tUex1McfJg') AS src;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, p, src, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'FOUR WINDS, BJ Dec 14 2026', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (hull, 'name',       '"FOUR WINDS"'::jsonb, '(,)'::daterange, 'Hull 14 of 76, says the broker; another listing says 25. Launched as FOUR WINDS II, later MOHAWK'),
    (hull, 'year_built', '1973', '(,)', 'Launched June 1973'),
    (listing, 'listing_status', '"active"', '[2024-01-15,2024-01-16)', 'For sale when the film was posted; sold since'),
    (listing, 'listing_url',  '"https://www.youtube.com/watch?v=6tUex1McfJg"', '(,)', NULL)) f(e, a, v, p, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, src, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'FOUR WINDS, broker''s film, BJ Dec 14 2026'
  FROM b CROSS JOIN LATERAL (VALUES (hull, cls, 'instance_of_design'), (hull, yard, 'hull_built_by'), (listing, hull, 'listing_of')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
SELECT hull, 'https://www.youtube.com/watch?v=6tUex1McfJg', 'Grabau International', 'FOUR WINDS, a 1973 Swan 44', DATE '2024-01-15' FROM b
ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, 'https://www.youtube.com/watch?v=6tUex1McfJg', 'Grabau International', 'FOUR WINDS, a 1973 Swan 44',
       (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = cls) FROM b
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = cls AND v.url LIKE '%6tUex1McfJg%');
SELECT hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts, (SELECT count(*) FROM core.relationship WHERE from_entity = hull) AS links,
       (SELECT count(*) FROM gold.entity_video WHERE entity_id = cls) AS class_films FROM b;
COMMIT;
