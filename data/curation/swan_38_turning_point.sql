-- TURNING POINT, 1977 Nautor Swan 38 (S&S), hull 99, and the broker's film of her (BJ sent it Dec 15 2026).
-- Year and hull number from her listing as indexed (yachtworld 9793437); the film names her and says sold: no listing loaded. No owner named.
-- Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 38' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Nautor Swan 38 class'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one builder'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tg, 'broker', u, ti, 'eSailing', 'YELLOW_OK', now() FROM (VALUES
  ('ESAILING-TURNING-POINT-FILM', 'https://www.youtube.com/watch?v=tJiXv5DIJTQ', 'Nautor Swan 38 | Walkthrough (Turning Point)'),
  ('ESAILING-TURNING-POINT', 'https://au.yachtworld.com/yacht/1977-nautor-swan-38-9793437', '1977 Nautor Swan 38, TURNING POINT (listing, as indexed)')) z(tg, u, ti)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = u);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'hull', 'TURNING POINT (Nautor Swan 38 1977)', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'hull' AND label = 'TURNING POINT (Nautor Swan 38 1977)' AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'TURNING POINT (Nautor Swan 38 1977)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 38' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) AS yard,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=tJiXv5DIJTQ') AS film,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://au.yachtworld.com/yacht/1977-nautor-swan-38-9793437') AS page;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, '(,)'::daterange, s, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'TURNING POINT, BJ Dec 15 2026', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (hull, 'name', '"TURNING POINT"'::jsonb, film, NULL::text),
    (hull, 'hull_no', '"99"'::jsonb, page, 'Broker listing, as indexed'),
    (hull, 'year_built','1977'::jsonb, page, 'Broker listing, as indexed')) f(e, a, v, s, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, film, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'TURNING POINT, BJ Dec 15 2026'
  FROM b CROSS JOIN LATERAL (VALUES (hull, cls, 'instance_of_design'), (hull, yard, 'hull_built_by')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
SELECT hull, 'https://www.youtube.com/watch?v=tJiXv5DIJTQ', 'eSailing', 'TURNING POINT, a 1977 Swan 38, inside and out', DATE '2025-05-14' FROM b
ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, 'https://www.youtube.com/watch?v=tJiXv5DIJTQ', 'eSailing', 'TURNING POINT, a 1977 Swan 38, inside and out', (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = cls) FROM b
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = cls AND v.url = 'https://www.youtube.com/watch?v=tJiXv5DIJTQ');
SELECT hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts, (SELECT count(*) FROM gold.entity_video WHERE entity_id = cls) AS class_films FROM b;
COMMIT;
