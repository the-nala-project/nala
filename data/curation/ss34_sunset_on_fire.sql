-- SUNSET ON FIRE, a 1978 Sparkman & Stephens 34 built by Swarbrick Yachts, Western Australia, for sale in Fremantle (BJ, Jan 1 2027:
-- "this is a lovely S&S 34"), with West Coast Boat Brokers' film of her. New class "S&S 34": Olin Stephens drew it in 1968.
-- Owners never named; no broker's person named. Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Sparkman & Stephens' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Sparkman & Stephens'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'BOL-SUNSET-ON-FIRE', 'broker', 'https://www.boatsonline.com.au/boats-for-sale/used/sailing-boats/sparkman-stephens-34-professional-interior-fitout-pen-available/344797',
       'Sparkman & Stephens 34 ~ Professional Interior Fitout ~ PEN available', 'West Coast Boat Brokers (boatsonline.com.au)', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE tag = 'BOL-SUNSET-ON-FIRE');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('design', 'S&S 34'), ('party', 'Swarbrick Yachts'), ('hull', 'SUNSET ON FIRE (S&S 34 1978)'),
       ('listing', 'S&S 34 1978 [West Coast Boat Brokers SUNSET ON FIRE]')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'S&S 34' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'SUNSET ON FIRE (S&S 34 1978)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'listing' AND label = 'S&S 34 1978 [West Coast Boat Brokers SUNSET ON FIRE]' AND merged_into IS NULL) AS listing,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Swarbrick Yachts' AND merged_into IS NULL) AS yard,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Sparkman & Stephens' AND merged_into IS NULL) AS ss,
       (SELECT min(source_id) FROM bronze.source WHERE tag = 'BOL-SUNSET-ON-FIRE') AS src;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, p, src, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'SUNSET ON FIRE, BJ Jan 1 2027', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (cls,  'design_name', '"S&S 34"'::jsonb, '(,)'::daterange, 'Designed by Olin Stephens of Sparkman & Stephens in 1968, says the listing'),
    (cls,  'brand',       '"Sparkman & Stephens"', '(,)', NULL),
    (cls,  'vessel_type', '"sail"', '(,)', NULL),
    (hull, 'name',        '"SUNSET ON FIRE"', '(,)', 'Her name on the listing'),
    (hull, 'year_built',  '1978', '(,)', 'Built by Swarbrick Yachts, says the listing'),
    (hull, 'loa_ft',      '33.08', '(,)', '33 ft 1 in (10.08 m), beam 3.08 m, draft 1.8 m, says the listing'),
    (listing, 'listing_status', '"active"', '[2027-01-01,)', 'For sale near Perth, Western Australia; Yanmar 3YM20 on a saildrive, two-blade folding prop; professionally built interior'),
    (listing, 'ask_price', '{"amount": 60000, "currency": "AUD"}', '[2027-01-01,)', 'AU$60,000, asking'),
    (listing, 'location',  '"Fremantle, Western Australia"', '[2027-01-01,)', NULL),
    (listing, 'listing_url', '"https://www.boatsonline.com.au/boats-for-sale/used/sailing-boats/sparkman-stephens-34-professional-interior-fitout-pen-available/344797"', '(,)', NULL)) f(e, a, v, p, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, src, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'SUNSET ON FIRE, BJ Jan 1 2027'
  FROM b CROSS JOIN LATERAL (VALUES (ss, cls, 'designed'), (cls, yard, 'built_by'), (hull, cls, 'instance_of_design'), (hull, yard, 'hull_built_by'), (listing, hull, 'listing_of')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
SELECT hull, 'https://www.youtube.com/watch?v=CL9KPUMvLcY', 'West Coast Boat Brokers', 'S&S 34, Sunset on Fire', 'BJ Jan 1 2027: "a lovely S&S 34"'
  FROM b WHERE NOT EXISTS (SELECT 1 FROM gold.hull_video v WHERE v.hull_id = b.hull AND v.url LIKE '%CL9KPUMvLcY%');
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, 'https://www.youtube.com/watch?v=CL9KPUMvLcY', 'West Coast Boat Brokers', 'SUNSET ON FIRE, a 1978 Swarbrick-built S&S 34, for sale in Fremantle', 1
  FROM b WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = b.cls AND v.url LIKE '%CL9KPUMvLcY%');
SELECT hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts, (SELECT count(*) FROM core.relationship WHERE from_entity = hull) AS links FROM b;
COMMIT;
