-- PATRICIAN TIGER, a one-off S&S 56 ft sloop by Sangermani, Lavagna, 1969: class page, boat, two brokers' films and the zoo's tiger (BJ, Dec 15 2026).
-- 1963 is the S&S drawing number, not her year. Classic Sailboats prints "No.125"; left out. No present owner named. Draft: the deepest given.
-- Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_id = '061a8577-236a-4b1f-aadc-e08c237e24fe' AND entity_type = 'party' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'Sparkman & Stephens not found'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tg, k, u, ti, pb, 'YELLOW_OK', now() FROM (VALUES
  ('CSB-PATRICIAN-TIGER', 'press', 'https://classicsailboats.org/sparkman-stephens-patrician-tiger/', 'Sparkman & Stephens PATRICIAN TIGER', 'Classic Sailboats'),
  ('SSBLOG-1963', 'press', 'https://boattragesser.blogspot.com/2017/01/design-1963-patricia-iii.html', 'Design 1963 - Patricia III', 'Sparkman & Stephens design blog'),
  ('GRABAU-PATRICIAN-TIGER', 'broker', 'https://www.youtube.com/watch?v=QqfXE5rYYpM', '1969 Sangermani S&S 56 Patrician Tiger', 'Grabau International'),
  ('SANDEMAN-PATRICIAN-TIGER', 'broker', 'https://www.youtube.com/watch?v=PA86GEyYLXA', 'PATRICIAN TIGER, Sparkman & Stephens / Sangermani 56 ft Sloop 1969/2022', 'Sandeman Yacht Company')) z(tg, k, u, ti, pb)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = u);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('design', 'Sangermani S&S 56'), ('party', 'Sangermani'), ('hull', 'PATRICIAN TIGER (Sangermani S&S 56 1969)'), ('listing', 'PATRICIAN TIGER (Sangermani S&S 56 1969) [Sandeman 2024]')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Sangermani S&S 56' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Sangermani' AND merged_into IS NULL) AS yard,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'PATRICIAN TIGER (Sangermani S&S 56 1969)' AND merged_into IS NULL) AS boat,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'listing' AND label LIKE '%[Sandeman 2024]' AND merged_into IS NULL) AS listing,
       '061a8577-236a-4b1f-aadc-e08c237e24fe'::uuid AS ss,
       (SELECT min(source_id) FROM bronze.source WHERE url LIKE '%classicsailboats.org/sparkman-stephens-patrician-tiger/') AS csb,
       (SELECT min(source_id) FROM bronze.source WHERE url LIKE '%design-1963-patricia-iii.html') AS blog,
       (SELECT min(source_id) FROM bronze.source WHERE url LIKE '%PA86GEyYLXA') AS film;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, p, s, 'text', bs, 'curator:bj', 'curator', cf, 'accepted', 'curator:bj', now(), 'PATRICIAN TIGER, BJ Dec 15 2026', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (cls, 'design_name',     '"Sangermani S&S 56"'::jsonb, '(,)'::daterange, film, 'broker_claimed', 'multi_source', 'S&S design 1963: the drawing number, not her year'),
    (cls, 'brand',           '"Sangermani"', '(,)', film, 'broker_claimed', 'multi_source', NULL::text),
    (cls, 'vessel_type',     '"sail"', '(,)', film, 'broker_claimed', 'multi_source', NULL),
    (cls, 'hull_material',   '"Wood"', '(,)', csb, 'as_built', 'multi_source', 'Mahogany planking on oak frames'),
    (cls, 'loa_ft',          '55.92', '(,)', csb, 'as_built', 'multi_source', '17.05 m; the S&S drawing gives 55 ft 8 in'),
    (cls, 'lwl_ft',          '41', '(,)', csb, 'as_built', 'multi_source', NULL),
    (cls, 'beam_ft',         '14', '(,)', csb, 'as_built', 'multi_source', '4.26 m; the S&S drawing gives 13 ft 9 in'),
    (cls, 'draft_max_ft',    '9', '(,)', csb, 'as_built', 'multi_source', '2.74 m, the deepest given; the S&S drawing gives 8 ft 6 in'),
    (cls, 'displacement_lb', '40962', '(,)', blog, 'designed', 'multi_source', 'S&S drawing; Classic Sailboats gives 18,550 kg (40,900 lb)'),
    (boat, 'name',           '"PATRICIAN TIGER"', '(,)', csb, 'broker_claimed', 'multi_source', 'Launched as PATRICIA III'),
    (boat, 'year_built',     '1969', '(,)', csb, 'as_built', 'multi_source', NULL),
    (listing, 'listing_status', '"active"', '[2024-08-07,2024-08-08)', film, 'broker_claimed', 'broker_claimed', 'For sale when the film was posted'),
    (listing, 'listing_url',    '"https://www.youtube.com/watch?v=PA86GEyYLXA"', '(,)', film, 'broker_claimed', 'broker_claimed', NULL)) f(e, a, v, p, s, bs, cf, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, csb, 'curator:bj', 'curator', 'multi_source', 'accepted', 'curator:bj', now(), 'PATRICIAN TIGER, BJ Dec 15 2026'
  FROM b CROSS JOIN LATERAL (VALUES (cls, yard, 'built_by'), (ss, cls, 'designed'), (boat, cls, 'instance_of_design'), (boat, yard, 'hull_built_by'), (listing, boat, 'listing_of')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
CREATE TEMP TABLE films ON COMMIT DROP AS SELECT * FROM (VALUES
  ('https://www.youtube.com/watch?v=PA86GEyYLXA', 'Sandeman Yacht Company', 'PATRICIAN TIGER, at home in the water', DATE '2024-08-07', 1),
  ('https://www.youtube.com/watch?v=8Fceop1otcQ', 'San Diego Zoo Global Design', 'A tiger, also at home in the water', DATE '2014-02-05', 2),
  ('https://www.youtube.com/watch?v=QqfXE5rYYpM', 'Grabau International', 'PATRICIAN TIGER, fresh from three years of renovation', DATE '2024-01-12', 3)) v(url, channel, title, published, sort);
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
SELECT boat, url, channel, title, published FROM b, films ORDER BY sort ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, url, channel, title, sort FROM b, films f
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = cls AND v.url = f.url);
SELECT cls, boat, (SELECT count(*) FROM core.claim WHERE entity_id IN (cls, boat, listing)) AS facts, (SELECT count(*) FROM gold.entity_video WHERE entity_id = cls) AS films FROM b;
COMMIT;
