-- DREAM SEAKER 2, a Bristol 41.1 (BJ's name for her, Jan 1 2027), with a walk-through film from the I Rocky channel. Year not known.
-- The channel is credited by its handle only (it may be her owner's). Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Bristol 41.1' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Bristol 41.1'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Bristol Yachts' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Bristol Yachts'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'YT-DREAM-SEAKER-2', 'video', 'https://www.youtube.com/watch?v=p5LHbUKzhqQ', 'Bristol 41 1', 'YouTube (I Rocky)', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE tag = 'YT-DREAM-SEAKER-2');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'hull', 'DREAM SEAKER 2 (Bristol 41.1)', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'hull' AND label = 'DREAM SEAKER 2 (Bristol 41.1)' AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Bristol 41.1' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'DREAM SEAKER 2 (Bristol 41.1)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Bristol Yachts' AND merged_into IS NULL) AS yard,
       (SELECT min(source_id) FROM bronze.source WHERE tag = 'YT-DREAM-SEAKER-2') AS src;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT hull, 'name', '"DREAM SEAKER 2"'::jsonb, '(,)'::daterange, src, 'text', 'curator_observed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'BJ Jan 1 2027', now(), 'Her name from the curator, with the film'
  FROM b WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = b.hull AND x.attribute = 'name' AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, src, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'DREAM SEAKER 2, BJ Jan 1 2027'
  FROM b CROSS JOIN LATERAL (VALUES (hull, cls, 'instance_of_design'), (hull, yard, 'hull_built_by')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
SELECT hull, 'https://www.youtube.com/watch?v=p5LHbUKzhqQ', 'I Rocky', 'Bristol 41.1 DREAM SEAKER 2', 'BJ Jan 1 2027'
  FROM b WHERE NOT EXISTS (SELECT 1 FROM gold.hull_video v WHERE v.hull_id = b.hull AND v.url LIKE '%p5LHbUKzhqQ%');
SELECT hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts, (SELECT count(*) FROM core.relationship WHERE from_entity = hull) AS links FROM b;
COMMIT;
