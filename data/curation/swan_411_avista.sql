-- AVISTA, 1977 Nautor Swan 411 (S&S design 2238), hull 10, and Yachting Monthly's film of her (BJ sent it Dec 16 2026).
-- Name, hull number and dates from her page at the Sparkman & Stephens Association. No owner named.
-- Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 411' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Nautor Swan 411 class'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one builder'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tg, kd, u, ti, pb, 'YELLOW_OK', now() FROM (VALUES
  ('YM-AVISTA-FILM', 'https://www.youtube.com/watch?v=Noq3YMwuKJU', 'Yachting Monthly''s Swan 411 video review', 'press', 'Yachting Monthly'),
  ('SSA-AVISTA', 'https://sparkmanstephens.org/cruising/nautor-swan-411-avista', 'Nautor Swan 411 AVISTA', 'press', 'Sparkman & Stephens Association')) z(tg, u, ti, kd, pb)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = u);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'hull', 'AVISTA (Nautor Swan 411 1977)', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'hull' AND label = 'AVISTA (Nautor Swan 411 1977)' AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'AVISTA (Nautor Swan 411 1977)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 411' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) AS yard,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=Noq3YMwuKJU') AS film,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://sparkmanstephens.org/cruising/nautor-swan-411-avista') AS page;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, '(,)'::daterange, s, 'owner_statement', 'curator_observed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'AVISTA, BJ Dec 16 2026', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (hull, 'name', '"AVISTA"'::jsonb, film, NULL::text),
    (hull, 'hull_no', '"10"'::jsonb, page, 'S&S Association page: hull 010'),
    (hull, 'year_built','1977'::jsonb, page, 'S&S Association page: hull built 09/1977, launched 03/1978')) f(e, a, v, s, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, film, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'AVISTA, BJ Dec 16 2026'
  FROM b CROSS JOIN LATERAL (VALUES (hull, cls, 'instance_of_design'), (hull, yard, 'hull_built_by')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
SELECT hull, 'https://www.youtube.com/watch?v=Noq3YMwuKJU', 'Yachting Monthly', 'AVISTA, a 1977 Swan 411, reviewed under sail by Yachting Monthly', DATE '2013-10-10' FROM b
ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, 'https://www.youtube.com/watch?v=Noq3YMwuKJU', 'Yachting Monthly', 'AVISTA, a 1977 Swan 411, reviewed under sail by Yachting Monthly', (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = cls) FROM b
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = cls AND v.url = 'https://www.youtube.com/watch?v=Noq3YMwuKJU');
SELECT hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts, (SELECT count(*) FROM gold.entity_video WHERE entity_id = cls) AS class_films FROM b;
COMMIT;
