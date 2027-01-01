-- EL TIBURON, 1973 Nautor Swan 44 (S&S design 2112), hull 44/037, and the broker's film of her (BJ sent it Jan 1 2027).
-- Her owners' listing: third owners; first the French boat MOANA II based in Nice, then FAVONA, now EL TIBURON. Year 1973 (YATCO).
-- Film: Vortec Marine Brokerage, "SWAN 44-037 | FOR SALE | COWES, ISLE OF WIGHT". Owners never named. Not in the Coast Guard file.
-- Film about six years old (BJ). Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 44' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Nautor Swan 44 class'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Nautor''s Swan'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'VORTEC-EL-TIBURON', 'broker', 'https://www.youtube.com/watch?v=cEdS8xnyTv4', 'SWAN 44-037 | FOR SALE | COWES, ISLE OF WIGHT', 'Vortec Marine Brokerage', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=cEdS8xnyTv4');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('hull', 'EL TIBURON (Nautor Swan 44 1973)'), ('listing', 'Nautor Swan 44 1973 [Vortec Marine Brokerage EL TIBURON]')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'EL TIBURON (Nautor Swan 44 1973)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'listing' AND label = 'Nautor Swan 44 1973 [Vortec Marine Brokerage EL TIBURON]' AND merged_into IS NULL) AS listing,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 44' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) AS yard,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=cEdS8xnyTv4') AS src;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, p, src, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'EL TIBURON, BJ Jan 1 2027', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (hull, 'name',       '"EL TIBURON"'::jsonb, '(,)'::daterange, 'Hull 44/037. First MOANA II (French, based in Nice), then FAVONA, now EL TIBURON; her third owners, says their listing'),
    (hull, 'year_built', '1973', '(,)', '1973, says YATCO'),
    (listing, 'listing_status', '"active"', '[2021-01-01,2022-01-01)', 'For sale in Cowes, Isle of Wight, when the film was posted, about 2021 (BJ: a six year old video)'),
    (listing, 'listing_url',  '"https://www.youtube.com/watch?v=cEdS8xnyTv4"', '(,)', NULL)) f(e, a, v, p, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, src, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'EL TIBURON, broker''s film, BJ Jan 1 2027'
  FROM b CROSS JOIN LATERAL (VALUES (hull, cls, 'instance_of_design'), (hull, yard, 'hull_built_by'), (listing, hull, 'listing_of')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
SELECT hull, 'https://www.youtube.com/watch?v=cEdS8xnyTv4', 'Vortec Marine Brokerage', 'EL TIBURON, Swan 44 hull 037', NULL::date FROM b
ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, 'https://www.youtube.com/watch?v=cEdS8xnyTv4', 'Vortec Marine Brokerage', 'EL TIBURON, Swan 44 hull 037',
       (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = cls) FROM b
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = cls AND v.url LIKE '%cEdS8xnyTv4%');
SELECT hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts, (SELECT count(*) FROM core.relationship WHERE from_entity = hull) AS links,
       (SELECT count(*) FROM gold.entity_video WHERE entity_id = cls) AS class_films FROM b;
COMMIT;
