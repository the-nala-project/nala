-- WHISPERING WIND, ex MACH 2: Sparkman & Stephens design 2232, a 1975 Palmer Johnson aluminium One Ton custom built for the World One
-- Ton Cup in Rhode Island; for sale in Weymouth, England, through the S&S Association (BJ, Jan 1 2027). Her own one-off class,
-- "Palmer Johnson S&S One Ton". Owners and seller never named. Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Sparkman & Stephens' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Sparkman & Stephens'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Palmer Johnson' AND merged_into IS NULL) > 1
  THEN RAISE EXCEPTION 'more than one Palmer Johnson'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'SSA-WHISPERING-WIND', 'broker', 'https://sparkmanstephens.org/news-events/for-sale-whispering-wind', 'For sale: Whispering Wind', 'Sparkman & Stephens Association', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE tag = 'SSA-WHISPERING-WIND');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('design', 'Palmer Johnson S&S One Ton'), ('party', 'Palmer Johnson'), ('hull', 'WHISPERING WIND (Palmer Johnson S&S One Ton 1975)'),
       ('listing', 'Palmer Johnson S&S One Ton 1975 [S&S Association WHISPERING WIND]')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Palmer Johnson S&S One Ton' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'WHISPERING WIND (Palmer Johnson S&S One Ton 1975)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'listing' AND label = 'Palmer Johnson S&S One Ton 1975 [S&S Association WHISPERING WIND]' AND merged_into IS NULL) AS listing,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Palmer Johnson' AND merged_into IS NULL) AS yard,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Sparkman & Stephens' AND merged_into IS NULL) AS ss,
       (SELECT min(source_id) FROM bronze.source WHERE tag = 'SSA-WHISPERING-WIND') AS src;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, p, src, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'WHISPERING WIND, BJ Jan 1 2027', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (cls,  'design_name',  '"Palmer Johnson S&S One Ton"'::jsonb, '(,)'::daterange, 'Sparkman & Stephens design 2232, a One Ton custom'),
    (cls,  'brand',        '"Sparkman & Stephens"', '(,)', NULL),
    (cls,  'vessel_type',  '"sail"', '(,)', NULL),
    (cls,  'loa_ft',       '38.06', '(,)', '11.6 m overall, 11.1 m on deck'),
    (cls,  'lwl_ft',       '27.99', '(,)', '8.53 m'),
    (cls,  'beam_ft',      '11.48', '(,)', '3.5 m'),
    (cls,  'draft_max_ft', '6.66', '(,)', '2.03 m'),
    (cls,  'hull_material','"aluminum"', '(,)', 'Aluminium, fin and bulb lead keel'),
    (hull, 'name',         '"WHISPERING WIND"', '(,)', 'British registration 812664'),
    (hull, 'former_name',  '"MACH 2"', '(,)', 'Her racing name at the 1975 World One Ton Cup, Rhode Island'),
    (hull, 'year_built',   '1975', '(,)', 'Built for the World One Ton Cup in Rhode Island'),
    (hull, 'loa_ft',       '38.06', '(,)', '11.6 m'),
    (hull, 'hull_material','"aluminum"', '(,)', NULL),
    (listing, 'listing_status', '"active"', '[2027-01-01,)', 'For sale in Weymouth, VAT paid; Yanmar 3YM30 (2009), Flexofold two-blade prop'),
    (listing, 'ask_price', '{"amount": 35000, "currency": "GBP"}', '[2027-01-01,)', '£35,000, asking'),
    (listing, 'location',  '"Weymouth, England"', '[2027-01-01,)', NULL),
    (listing, 'listing_url', '"https://sparkmanstephens.org/news-events/for-sale-whispering-wind"', '(,)', NULL)) f(e, a, v, p, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, src, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'WHISPERING WIND, BJ Jan 1 2027'
  FROM b CROSS JOIN LATERAL (VALUES (ss, cls, 'designed'), (cls, yard, 'built_by'), (hull, cls, 'instance_of_design'), (hull, yard, 'hull_built_by'), (listing, hull, 'listing_of')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
SELECT hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts, (SELECT count(*) FROM core.relationship WHERE from_entity = hull) AS links FROM b;
COMMIT;
