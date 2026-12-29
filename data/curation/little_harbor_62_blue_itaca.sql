-- BLUE ITACA, 1981 Little Harbor 62, and the broker's film of her (approved by BJ Dec 14 2026: "Yes, add her").
-- Run AFTER little_harbor_44.sql, which makes the Little Harbor 62 class. Not in the Coast Guard file.
-- Facts: Grabau International's film (Oct 18 2024) and the listing copies of the same date range.
-- Her listing is filed as seen on the film's date only: whether she is still for sale is not known. Price (EUR 215,000, undated) and building yard held.
-- Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Little Harbor 62' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Little Harbor 62 class: load the 44 Little Harbors first'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Little Harbor' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Little Harbor'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Ted Hood Design Group' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Ted Hood Design Group'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'GRABAU-BLUE-ITACA', 'broker', 'https://www.youtube.com/watch?v=77dZTL5qYV8', '1981 Little Harbor 62 CB Blue Itaca', 'Grabau International', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=77dZTL5qYV8');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('hull', 'BLUE ITACA (Little Harbor 62 1981)'), ('listing', 'Little Harbor 62 1981 [Grabau International BLUE ITACA]')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'BLUE ITACA (Little Harbor 62 1981)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'listing' AND label = 'Little Harbor 62 1981 [Grabau International BLUE ITACA]' AND merged_into IS NULL) AS listing,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Little Harbor 62' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Little Harbor' AND merged_into IS NULL) AS yard,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Ted Hood Design Group' AND merged_into IS NULL) AS hood,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=77dZTL5qYV8') AS src;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, p, src, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'BLUE ITACA, BJ Dec 14 2026', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (hull, 'name',            '"BLUE ITACA"'::jsonb, '(,)'::daterange, 'Hull no. 5 of 7, says the broker''s film'),
    (hull, 'year_built',      '1981',   '(,)', NULL), (hull, 'loa_ft',  '62', '(,)', NULL), (hull, 'lwl_ft', '49.5', '(,)', NULL),
    (hull, 'beam_ft',         '16.33',  '(,)', NULL), (hull, 'draft_max_ft', '13.83', '(,)', 'Centerboard down'),
    (hull, 'draft_min_ft',    '5.92',   '(,)', 'Centerboard up'), (hull, 'displacement_lb', '91000', '(,)', '41,277 kg'),
    (hull, 'engine_count',    '2',      '(,)', NULL),
    (cls,  'draft_max_ft',    '13.83',  '(,)', 'Centerboard down, from BLUE ITACA'),
    (cls,  'draft_min_ft',    '5.92',   '(,)', 'Centerboard up, from BLUE ITACA'),
    (listing, 'listing_status', '"active"', '[2024-10-18,2024-10-19)', 'For sale on the date of the film; not known since'),
    (listing, 'listing_url',  '"https://www.youtube.com/watch?v=77dZTL5qYV8"', '(,)', NULL)) f(e, a, v, p, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, src, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'BLUE ITACA, broker''s film, BJ Dec 14 2026'
  FROM b CROSS JOIN LATERAL (VALUES (hull, cls, 'instance_of_design'), (hull, yard, 'hull_built_by'), (listing, hull, 'listing_of'),
                                     (hood, cls, 'designed')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
SELECT hull, 'https://www.youtube.com/watch?v=77dZTL5qYV8', 'Grabau International', 'BLUE ITACA, a 1981 Little Harbor 62', DATE '2024-10-18' FROM b
ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, 'https://www.youtube.com/watch?v=77dZTL5qYV8', 'Grabau International', 'BLUE ITACA, a 1981 Little Harbor 62',
       (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = cls) FROM b
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = cls AND v.url LIKE '%77dZTL5qYV8%');
SELECT hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts, (SELECT count(*) FROM core.relationship WHERE from_entity = hull) AS links,
       (SELECT count(*) FROM gold.entity_video WHERE entity_id = cls) AS class_films FROM b;
COMMIT;
