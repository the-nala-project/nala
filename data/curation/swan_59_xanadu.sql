-- XANADU, 1990 Nautor Swan 59 (ex GULLIVER, ex ALBA BLU), and the broker's film of her (BJ sent it Dec 15 2026).
-- STAGED: needs BJ's word, then mutate.sh. Same form as swan_60_dream_catcher.sql. No owner named.
-- Pending, not loaded: the film's text says "last of 59 built", our Swan 59 page says 21 built; and the 1991-92 Europa rally win as GULLIVER (broker's claim).
-- Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 59' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Nautor Swan 59 class'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one builder'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tg, 'broker', u, ti, 'Berthon International', 'YELLOW_OK', now() FROM (VALUES
  ('BERTHON-XANADU-FILM', 'https://www.youtube.com/watch?v=-9b7sIvk6r8', 'Nautor Swan 59 (XANADU) with Simon Turner'),
  ('BERTHON-XANADU', 'https://www.berthoninternational.com/yacht-sales-brokerage/yachts-for-sale/nautor-swan-59-xanadu/', 'Nautor Swan 59, XANADU')) z(tg, u, ti)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = u);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('hull', 'XANADU (Nautor Swan 59 1990)'), ('listing', 'Nautor Swan 59 1990 [Berthon XANADU]')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'XANADU (Nautor Swan 59 1990)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'listing' AND label = 'Nautor Swan 59 1990 [Berthon XANADU]' AND merged_into IS NULL) AS listing,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 59' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) AS yard,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=-9b7sIvk6r8') AS film,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.berthoninternational.com/yacht-sales-brokerage/yachts-for-sale/nautor-swan-59-xanadu/') AS page;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, p, s, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'XANADU, BJ Dec 15 2026', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (hull, 'name', '"XANADU"'::jsonb, '(,)'::daterange, film, 'Launched as GULLIVER, later ALBA BLU, per the broker'),
    (hull, 'year_built', '1990'::jsonb, '(,)'::daterange, page, NULL::text),
    (hull, 'loa_ft', '58.8'::jsonb, '(,)'::daterange, page, '17.92 m'),
    (hull, 'beam_ft', '16.4'::jsonb, '(,)'::daterange, page, '5.0 m'),
    (hull, 'draft_max_ft', '9.02'::jsonb, '(,)'::daterange, page, '2.75 m; keel changed to a lead bulb in 2008'),
    (hull, 'displacement_lb', '62400'::jsonb, '(,)'::daterange, page, '28,300 kg'),
    (listing, 'listing_status', '"active"'::jsonb, '[2026-12-15,2026-12-16)'::daterange, page, 'On the broker''s page Dec 15 2026'),
    (listing, 'listing_url', '"https://www.berthoninternational.com/yacht-sales-brokerage/yachts-for-sale/nautor-swan-59-xanadu/"'::jsonb, '(,)'::daterange, page, NULL::text)) f(e, a, v, p, s, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, film, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'XANADU, BJ Dec 15 2026'
  FROM b CROSS JOIN LATERAL (VALUES (hull, cls, 'instance_of_design'), (hull, yard, 'hull_built_by'), (listing, hull, 'listing_of')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
SELECT hull, 'https://www.youtube.com/watch?v=-9b7sIvk6r8', 'Berthon International', 'XANADU, a 1990 Swan 59, shown by Simon Turner', DATE '2025-09-05' FROM b
ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, 'https://www.youtube.com/watch?v=-9b7sIvk6r8', 'Berthon International', 'XANADU, a 1990 Swan 59, shown by Simon Turner', (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = cls) FROM b
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = cls AND v.url = 'https://www.youtube.com/watch?v=-9b7sIvk6r8');
SELECT hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts, (SELECT count(*) FROM gold.entity_video WHERE entity_id = cls) AS class_films FROM b;
COMMIT;
