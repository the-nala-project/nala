-- A 1940 Chris-Craft 38 Deluxe Sedan Cruiser, British Columbia, sold through Antique Boat America at $84,900 (BJ Jan 2 2027: option 1,
-- her own class page). New class "Chris-Craft 38 Deluxe Sedan Cruiser", power. Her name is not on the listing, so none is given.
-- "Only 20 ever made" is the seller's word and is kept as the seller's word. Owners never named. Adds only. Safe to repeat.
-- The builder: an existing Chris-Craft party is used if there is exactly one; none, and "Chris-Craft" is made; more than one stops.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label ILIKE 'chris%craft%' AND merged_into IS NULL) > 1
  THEN RAISE EXCEPTION 'more than one Chris-Craft party: which one?'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'ABA-27768', 'broker', 'https://www.antiqueboatamerica.com/Boat/27768', '38 ft 1940 Chris Craft Deluxe Sedan Cruiser', 'Antique Boat America', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE tag = 'ABA-27768');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', 'Chris-Craft', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'party' AND label ILIKE 'chris%craft%' AND merged_into IS NULL);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('design', 'Chris-Craft 38 Deluxe Sedan Cruiser'),
       ('hull', 'Chris-Craft 38 Deluxe Sedan Cruiser 1940 (British Columbia)'),
       ('listing', 'Chris-Craft 38 Deluxe Sedan Cruiser 1940 [Antique Boat America 27768]')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Chris-Craft 38 Deluxe Sedan Cruiser' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'Chris-Craft 38 Deluxe Sedan Cruiser 1940 (British Columbia)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'listing' AND label = 'Chris-Craft 38 Deluxe Sedan Cruiser 1940 [Antique Boat America 27768]' AND merged_into IS NULL) AS listing,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label ILIKE 'chris%craft%' AND merged_into IS NULL) AS yard,
       (SELECT min(source_id) FROM bronze.source WHERE tag = 'ABA-27768') AS aba;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, '(,)'::daterange, aba, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'Chris-Craft 38 Deluxe Sedan Cruiser, BJ Jan 2 2027', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (cls,  'design_name', '"Chris-Craft 38 Deluxe Sedan Cruiser"'::jsonb, 'Prewar twin-engine sedan cruiser; the seller says only 20 were ever made'),
    (cls,  'brand',       '"Chris-Craft"', NULL),
    (cls,  'vessel_type', '"power"', NULL),
    (cls,  'loa_ft',      '38', NULL),
    (hull, 'year_built',  '1940', NULL),
    (hull, 'loa_ft',      '38', NULL),
    (hull, 'vessel_type', '"power"', NULL),
    (hull, 'engine_count', '2', NULL),
    (hull, 'engine',      '{"make": "Chrysler", "model": "Crown", "hp": 100, "year": 1947}', 'Twin six-cylinder Chrysler Crowns, 100 hp each, 1947 engines; restored, 0 hours since'),
    (listing, 'listing_status', '"sold"', '"Original condition, prepped for paint"; engines and rear windows restored; oak laid over the original back deck, which needs redoing; original spec sheet and receipts'),
    (listing, 'ask_price', '{"amount": 84900, "currency": "USD"}', 'US$84,900'),
    (listing, 'location',  '"British Columbia"', NULL),
    (listing, 'listing_url', '"https://www.antiqueboatamerica.com/Boat/27768"', NULL)) f(e, a, v, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, aba, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'Chris-Craft 38 Deluxe Sedan Cruiser, BJ Jan 2 2027'
  FROM b CROSS JOIN LATERAL (VALUES (cls, yard, 'built_by'), (hull, cls, 'instance_of_design'), (hull, yard, 'hull_built_by'), (listing, hull, 'listing_of')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
SELECT hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts, (SELECT count(*) FROM core.relationship WHERE from_entity = hull) AS links FROM b;
COMMIT;
