-- Four Swan 411s (KISWALA, ALBIREO, RED BEAUTY, BACCHUS) and the Swan 42 PHACO, each with a film (BJ's batch, Dec 16 2026).
-- Names, years and hull numbers from the films and their descriptions; PHACO's year from her Marseille broker's listing.
-- RED BEAUTY's build year is not given anywhere we could read: left out. No owner named. Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label IN ('Nautor Swan 411', 'Nautor Swan 42') AND merged_into IS NULL) <> 2
  THEN RAISE EXCEPTION 'expected the two Swan classes'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one builder'; END IF;
END $$;
CREATE TEMP TABLE f ON COMMIT DROP AS SELECT * FROM (VALUES
  (1, 'KISWALA', 'KISWALA (Nautor Swan 411 1977)', 'Nautor Swan 411', 1977, NULL::text, 'https://www.youtube.com/watch?v=ttjYOPwG0UI', 'Berthon International', DATE '2023-02-02', 'KISWALA, a 1977 Swan 411, with new rod rigging and instruments in 2021', 'broker'),
  (2, 'ALBIREO', 'ALBIREO (Nautor Swan 411 1978)', 'Nautor Swan 411', 1978, '15', 'https://www.youtube.com/watch?v=Z-lJcVvFnYw', 'Classicswan- S&S Swan Association', DATE '2022-02-21', 'ALBIREO, a 1978 Swan 411, 38 years in the same hands', 'press'),
  (3, 'RED BEAUTY', 'RED BEAUTY (Nautor Swan 411 hull 13)', 'Nautor Swan 411', NULL::int, '13', 'https://www.youtube.com/watch?v=uqMH6u-x2FA', 'Vortec Marine Brokerage', DATE '2020-08-11', 'RED BEAUTY, Swan 411 hull 13', 'broker'),
  (4, 'BACCHUS', 'BACCHUS (Nautor Swan 411 1979)', 'Nautor Swan 411', 1979, NULL, 'https://www.youtube.com/watch?v=Z6RxrJBFp4c', 'Kuusimetsä', DATE '2020-05-28', 'BACCHUS, a 1979 Swan 411, cruising the Finnish archipelago', 'press'),
  (5, 'PHACO', 'PHACO (Nautor Swan 42 1982)', 'Nautor Swan 42', 1982, NULL, 'https://www.youtube.com/watch?v=yaayT-hYPGE', 'PLH Yachting', DATE '2020-10-09', 'PHACO, a 1982 Swan 42 by Ron Holland, with her teak deck redone', 'broker')
) z(n, name, label, class, yr, hull_no, url, channel, published, title, kind);
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT replace(name, ' ', '-') || '-FILM', kind, url, title, channel, 'YELLOW_OK', now() FROM f
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source s WHERE s.url = f.url);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'hull', label, 'curator:bj' FROM f
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'hull' AND e.label = f.label AND e.merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT f.*, h.entity_id AS hull, c.entity_id AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) AS yard,
       (SELECT min(source_id) FROM bronze.source s WHERE s.url = f.url) AS film
  FROM f JOIN core.entity h ON h.entity_type = 'hull' AND h.label = f.label AND h.merged_into IS NULL
         JOIN core.entity c ON c.entity_type = 'design' AND c.label = f.class AND c.merged_into IS NULL;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT hull, a, v, '(,)'::daterange, film, 'video', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'Swan film batch, BJ Dec 16 2026', now()
  FROM b CROSS JOIN LATERAL (VALUES ('name', to_jsonb(name)), ('year_built', to_jsonb(yr)), ('hull_no', to_jsonb(hull_no))) z(a, v)
 WHERE v IS NOT NULL AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = hull AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, film, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'Swan film batch, BJ Dec 16 2026'
  FROM b CROSS JOIN LATERAL (VALUES (cls, 'instance_of_design'), (yard, 'hull_built_by')) z(t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = hull AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
SELECT hull, url, channel, title, published FROM b ORDER BY n ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, url, channel, title, (SELECT coalesce(max(sort), 0) FROM gold.entity_video v WHERE v.entity_id = cls) + n FROM b
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = cls AND v.url = b.url);
SELECT name, hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts, (SELECT count(*) FROM gold.entity_video WHERE entity_id = cls) AS class_films FROM b ORDER BY n;
COMMIT;
