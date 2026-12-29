-- DREAM CATCHER III, 1996 Nautor Swan 60, hull 5, and the broker's film of her (BJ sent it Dec 14 2026).
-- One broker says she was launched as a centerboard version; her keel is now a lead bulb. Not confirmed: kept as a note. No owner named.
-- Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 60' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Nautor Swan 60 class'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one builder'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tg, k, u, ti, pb, 'YELLOW_OK', now() FROM (VALUES
  ('VICSAIL-DREAMCATCHER', 'broker', 'https://www.youtube.com/watch?v=E55D4GIihRc', 'Nautor Swan 60 Dream Catcher III', 'Vicsail'),
  ('YACHTHUB-DREAMCATCHER', 'broker', 'https://yachthub.com/list/yachts-for-sale/used/sail-monohulls/nautor-swan-swan-60/261902', 'Nautor Swan Swan 60', 'Yachthub')) z(tg, k, u, ti, pb)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = u);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('hull', 'DREAM CATCHER III (Nautor Swan 60 1996)'), ('listing', 'Nautor Swan 60 1996 [Vicsail DREAM CATCHER III]')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'DREAM CATCHER III (Nautor Swan 60 1996)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'listing' AND label = 'Nautor Swan 60 1996 [Vicsail DREAM CATCHER III]' AND merged_into IS NULL) AS listing,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 60' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) AS yard,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=E55D4GIihRc') AS film;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, p, s, 'text', bs, 'curator:bj', 'curator', cf, 'accepted', 'curator:bj', now(), 'DREAM CATCHER III, BJ Dec 14 2026', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (hull, 'name', '"DREAM CATCHER III"'::jsonb, '(,)'::daterange, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=E55D4GIihRc'), 'broker_claimed', 'broker_claimed', NULL::text),
    (hull, 'year_built', '1996'::jsonb, '(,)'::daterange, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://yachthub.com/list/yachts-for-sale/used/sail-monohulls/nautor-swan-swan-60/261902'), 'broker_claimed', 'broker_claimed', 'Hull number 5'),
    (hull, 'loa_ft', '60.0'::jsonb, '(,)'::daterange, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://yachthub.com/list/yachts-for-sale/used/sail-monohulls/nautor-swan-swan-60/261902'), 'broker_claimed', 'broker_claimed', '18.29 m; another listing says 18.85 m'),
    (hull, 'beam_ft', '17.52'::jsonb, '(,)'::daterange, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://yachthub.com/list/yachts-for-sale/used/sail-monohulls/nautor-swan-swan-60/261902'), 'broker_claimed', 'broker_claimed', '5.34 m'),
    (hull, 'draft_max_ft', '10.83'::jsonb, '(,)'::daterange, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://yachthub.com/list/yachts-for-sale/used/sail-monohulls/nautor-swan-swan-60/261902'), 'broker_claimed', 'broker_claimed', '3.3 m, lead keel with a bulb. One broker says she was launched as a centerboard version'),
    (hull, 'displacement_lb', '70548'::jsonb, '(,)'::daterange, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://yachthub.com/list/yachts-for-sale/used/sail-monohulls/nautor-swan-swan-60/261902'), 'broker_claimed', 'broker_claimed', '32,000 kg'),
    (listing, 'listing_status', '"active"'::jsonb, '[2021-08-26,2021-08-27)'::daterange, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=E55D4GIihRc'), 'broker_claimed', 'broker_claimed', 'For sale when the film was posted'),
    (listing, 'listing_url', '"https://www.youtube.com/watch?v=E55D4GIihRc"'::jsonb, '(,)'::daterange, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=E55D4GIihRc'), 'broker_claimed', 'broker_claimed', NULL::text)) f(e, a, v, p, s, bs, cf, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, film, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'DREAM CATCHER III, BJ Dec 14 2026'
  FROM b CROSS JOIN LATERAL (VALUES (hull, cls, 'instance_of_design'), (hull, yard, 'hull_built_by'), (listing, hull, 'listing_of')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
SELECT hull, 'https://www.youtube.com/watch?v=E55D4GIihRc', 'Vicsail', 'DREAM CATCHER III, a 1996 Swan 60', DATE '2021-08-26' FROM b
ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, 'https://www.youtube.com/watch?v=E55D4GIihRc', 'Vicsail', 'DREAM CATCHER III, a 1996 Swan 60', (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = cls) FROM b
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = cls AND v.url = 'https://www.youtube.com/watch?v=E55D4GIihRc');
SELECT hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts, (SELECT count(*) FROM core.claim WHERE entity_id = cls) AS class_facts FROM b;
COMMIT;
