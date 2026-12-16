-- LUCKY STAR, ex CRISTINA: cold-molded S&S 42 by Joh. de Dood & Sohn, Bremen, yard no. 550, about 1973 (BJ, Dec 16 2026).
-- Class page, boat, film, and the film on the Swan builder page. NOT a Nautor hull and not the Ron Holland Swan 42 of 1980:
-- her broker calls her a Swan 42, her builder's plate says De Dood. Yard and number read off the plate in the broker's photo.
-- No owner named. Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_id = '061a8577-236a-4b1f-aadc-e08c237e24fe' AND entity_type = 'party' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'Sparkman & Stephens not found'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Swan builder'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tg, 'broker', u, ti, 'Schlei Yachting', 'YELLOW_OK', now() FROM (VALUES
  ('SCHLEI-LUCKY-STAR', 'https://www.schlei-yachting.de/blog/swan-42-formverleimt-verkauft', 'Swan 42 formverleimt verkauft'),
  ('SCHLEI-LUCKY-STAR-FILM', 'https://www.youtube.com/watch?v=LPodBEHyfrw', 'Swan 42')) z(tg, u, ti)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = u);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('design', 'De Dood S&S 42'), ('party', 'De Dood'), ('hull', 'LUCKY STAR (De Dood S&S 42 1973)')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'De Dood S&S 42' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'De Dood' AND merged_into IS NULL) AS yard,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'LUCKY STAR (De Dood S&S 42 1973)' AND merged_into IS NULL) AS boat,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) AS swan,
       '061a8577-236a-4b1f-aadc-e08c237e24fe'::uuid AS ss,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.schlei-yachting.de/blog/swan-42-formverleimt-verkauft') AS page;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, '(,)'::daterange, page, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'LUCKY STAR, BJ Dec 16 2026', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (cls, 'design_name',     '"De Dood S&S 42"'::jsonb, 'Broker calls her a Swan 42; not a Nautor hull'),
    (cls, 'brand',           '"De Dood"', NULL::text),
    (cls, 'vessel_type',     '"sail"', NULL),
    (cls, 'hull_material',   '"Wood"', 'Cold-molded mahogany, three layers of 9 mm on stringers'),
    (cls, 'loa_ft',          '41.93', '12.78 m'),
    (cls, 'beam_ft',         '12.47', '3.80 m'),
    (cls, 'draft_max_ft',    '7.05', '2.15 m'),
    (cls, 'displacement_lb', '18740', 'About 8,500 kg'),
    (boat, 'name',           '"LUCKY STAR"', 'Ex CRISTINA'),
    (boat, 'hull_no',        '"550"', 'Yard number, read off the builder''s plate'),
    (boat, 'year_built',     '1973', 'Built for the 1973 Admiral''s Cup, says her broker')) f(e, a, v, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, page, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'LUCKY STAR, BJ Dec 16 2026'
  FROM b CROSS JOIN LATERAL (VALUES (cls, yard, 'built_by'), (ss, cls, 'designed'), (boat, cls, 'instance_of_design'), (boat, yard, 'hull_built_by')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
SELECT boat, 'https://www.youtube.com/watch?v=LPodBEHyfrw', 'Schlei Yachting', 'LUCKY STAR: talk about dipping a Steinway into the ocean', DATE '2023-06-26' FROM b ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e, 'https://www.youtube.com/watch?v=LPodBEHyfrw', 'Schlei Yachting', t, (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = e)
  FROM b CROSS JOIN LATERAL (VALUES (cls, 'LUCKY STAR: talk about dipping a Steinway into the ocean'), (swan, 'The next level: LUCKY STAR, the cold-molded S&S 42 from Bremen')) z(e, t)
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = e AND v.url = 'https://www.youtube.com/watch?v=LPodBEHyfrw');
SELECT cls, boat, (SELECT count(*) FROM core.claim WHERE entity_id IN (cls, boat)) AS facts FROM b;
COMMIT;
