-- THE HARLEN WOOD, 2010 Shannon 53 HPS, and her HMY listing (BJ sent it Jan 1 2027).
-- HMY: 53 ft 0 in, beam 17 ft 5 in, draft 5 ft 0 in, twin Nanni 135 hp diesels, Saint Augustine FL, asking US$799,550. No hull number, past names or owners given.
-- Owners never named. Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Shannon 53 HPS' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Shannon 53 HPS class'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Shannon Yachts' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Shannon Yachts'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'HMY-HARLEN-WOOD', 'broker', 'https://www.hmy.com/yachts-for-sale/shannon-53-hps-2010-the-harlen-wood-2855686', 'Shannon 53 HPS 2010 The Harlen Wood', 'HMY Yachts', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = 'https://www.hmy.com/yachts-for-sale/shannon-53-hps-2010-the-harlen-wood-2855686');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('hull', 'THE HARLEN WOOD (Shannon 53 HPS 2010)'), ('listing', 'Shannon 53 HPS 2010 [HMY Yachts THE HARLEN WOOD]')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'THE HARLEN WOOD (Shannon 53 HPS 2010)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'listing' AND label = 'Shannon 53 HPS 2010 [HMY Yachts THE HARLEN WOOD]' AND merged_into IS NULL) AS listing,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Shannon 53 HPS' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Shannon Yachts' AND merged_into IS NULL) AS yard,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.hmy.com/yachts-for-sale/shannon-53-hps-2010-the-harlen-wood-2855686') AS src;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, p, src, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'THE HARLEN WOOD, BJ Jan 1 2027', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (hull, 'name',       '"THE HARLEN WOOD"'::jsonb, '(,)'::daterange, 'Her name on the HMY listing'),
    (hull, 'year_built', '2010', '(,)', '2010, says HMY'),
    (hull, 'loa_ft',     '53', '(,)', '53 ft 0 in, beam 17 ft 5 in, draft 5 ft 0 in, says HMY'),
    (listing, 'listing_status', '"active"', '[2027-01-01,)', 'For sale in Saint Augustine, Florida, with twin Nanni 135 hp diesels'),
    (listing, 'ask_price', '{"amount": 799550, "currency": "USD"}', '[2027-01-01,)', 'US$799,550, HMY asking price'),
    (listing, 'location', '"Saint Augustine, Florida"', '[2027-01-01,)', NULL),
    (listing, 'listing_url', '"https://www.hmy.com/yachts-for-sale/shannon-53-hps-2010-the-harlen-wood-2855686"', '(,)', NULL)) f(e, a, v, p, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, src, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'THE HARLEN WOOD, HMY listing, BJ Jan 1 2027'
  FROM b CROSS JOIN LATERAL (VALUES (hull, cls, 'instance_of_design'), (hull, yard, 'hull_built_by'), (listing, hull, 'listing_of')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
SELECT hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts, (SELECT count(*) FROM core.relationship WHERE from_entity = hull) AS links FROM b;
COMMIT;
