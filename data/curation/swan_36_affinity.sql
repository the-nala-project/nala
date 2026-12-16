-- AFFINITY, 1989 Nautor Swan 36 (the German Frers 36), and the broker's film of her (BJ sent it Dec 15 2026).
-- Year from Berthon's listing as indexed (dailyboats 398910); the film names her and shows the boat. Off the market: no listing loaded. No owner named.
-- Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 36 Frers' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Nautor Swan 36 Frers class'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one builder'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tg, 'broker', u, ti, 'Berthon International', 'YELLOW_OK', now() FROM (VALUES
  ('BERTHON-AFFINITY-FILM', 'https://www.youtube.com/watch?v=1G4CVrfv_dM', 'Nautor Swan 36 (AFFINITY), with Harry Lightfoot'),
  ('BERTHON-AFFINITY', 'https://dailyboats.com/boat/398910-buy-nautors-swan-36-for-sale', '1989 Nautor''s Swan 36, AFFINITY (Berthon listing, as indexed)')) z(tg, u, ti)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = u);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'hull', 'AFFINITY (Nautor Swan 36 1989)', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'hull' AND label = 'AFFINITY (Nautor Swan 36 1989)' AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'AFFINITY (Nautor Swan 36 1989)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 36 Frers' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) AS yard,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=1G4CVrfv_dM') AS film,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://dailyboats.com/boat/398910-buy-nautors-swan-36-for-sale') AS page;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, '(,)'::daterange, s, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'AFFINITY, BJ Dec 15 2026', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (hull, 'name', '"AFFINITY"'::jsonb, film, NULL::text),
    (hull, 'year_built', '1989'::jsonb, page, 'Berthon''s listing, as indexed')) f(e, a, v, s, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, film, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'AFFINITY, BJ Dec 15 2026'
  FROM b CROSS JOIN LATERAL (VALUES (hull, cls, 'instance_of_design'), (hull, yard, 'hull_built_by')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
SELECT hull, 'https://www.youtube.com/watch?v=1G4CVrfv_dM', 'Berthon International', 'AFFINITY, a 1989 Swan 36, shown by Harry Lightfoot', DATE '2023-04-13' FROM b
ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, 'https://www.youtube.com/watch?v=1G4CVrfv_dM', 'Berthon International', 'AFFINITY, a 1989 Swan 36, shown by Harry Lightfoot', (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = cls) FROM b
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = cls AND v.url = 'https://www.youtube.com/watch?v=1G4CVrfv_dM');
SELECT hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts, (SELECT count(*) FROM gold.entity_video WHERE entity_id = cls) AS class_films FROM b;
COMMIT;
