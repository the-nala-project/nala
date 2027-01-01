-- SAVANNAH GIRL, a 1988 Swan 46 Mk I (German Frers), refitted in Sydney; sold through The Yacht Sales Co. (BJ, Jan 1 2027), with
-- their film. New class "Nautor Swan 46" (launched 1983; figures from Berthon's 1988 AEGIR listing). Owners and brokers' people never
-- named. Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Nautor''s Swan'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'German Frers' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one German Frers'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tg, k, u, ti, pb, 'YELLOW_OK', now() FROM (VALUES
  ('TYSC-SAVANNAH-GIRL', 'broker', 'https://au.boats.com/sailing-boats/1988-nautor-swan-46-mk-1-9761515', 'Nautor Swan 46 Mk 1', 'The Yacht Sales Co. (boats.com)'),
  ('BNZ-SAVANNAH-GIRL', 'broker', 'https://www.boatingnz.co.nz/?p=161060', '1988 Swan 46 Mk 1 | Savannah Girl', 'Boating New Zealand'),
  ('BERTHON-AEGIR-46', 'broker', 'https://berthoninternational.com/?p=4006340', 'Nautor Swan 46 AEGIR', 'Berthon International')) z(tg, k, u, ti, pb)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE tag = tg);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('design', 'Nautor Swan 46'), ('hull', 'SAVANNAH GIRL (Nautor Swan 46 1988)'),
       ('listing', 'Nautor Swan 46 1988 [The Yacht Sales Co. SAVANNAH GIRL]')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 46' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'SAVANNAH GIRL (Nautor Swan 46 1988)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'listing' AND label = 'Nautor Swan 46 1988 [The Yacht Sales Co. SAVANNAH GIRL]' AND merged_into IS NULL) AS listing,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) AS yard,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'German Frers' AND merged_into IS NULL) AS gf,
       (SELECT min(source_id) FROM bronze.source WHERE tag = 'TYSC-SAVANNAH-GIRL') AS tysc,
       (SELECT min(source_id) FROM bronze.source WHERE tag = 'BNZ-SAVANNAH-GIRL') AS bnz,
       (SELECT min(source_id) FROM bronze.source WHERE tag = 'BERTHON-AEGIR-46') AS aeg;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, p, s, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'SAVANNAH GIRL, BJ Jan 1 2027', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (cls,  'design_name', '"Nautor Swan 46"'::jsonb, '(,)'::daterange, aeg, 'German Frers design; the Mk I'),
    (cls,  'brand',       '"Nautor''s Swan"', '(,)', aeg, NULL),
    (cls,  'vessel_type', '"sail"', '(,)', aeg, NULL),
    (cls,  'loa_ft',      '46', '(,)', aeg, '14.02 m'),
    (cls,  'lwl_ft',      '37.83', '(,)', aeg, '37 ft 10 in'),
    (cls,  'beam_ft',     '14.5', '(,)', aeg, '14 ft 6 in'),
    (cls,  'displacement_lb', '31000', '(,)', aeg, '14,061 kg'),
    (hull, 'name',        '"SAVANNAH GIRL"', '(,)', tysc, 'Her name on the listing'),
    (hull, 'year_built',  '1988', '(,)', tysc, 'Swan 46 Mk I'),
    (hull, 'loa_ft',      '46.92', '(,)', tysc, '46 ft 11 in (14.30 m) as listed'),
    (listing, 'listing_status', '"sold"', '[2026-01-01,)', bnz, 'Marked sold; she had an extensive professional refit by Sydney specialists; Volvo D2-75, about 600 hours'),
    (listing, 'ask_price', '{"amount": 329000, "currency": "AUD"}', '(,)', tysc, 'AU$329,000, asking'),
    (listing, 'location',  '"Sydney, New South Wales"', '(,)', tysc, NULL),
    (listing, 'listing_url', '"https://au.boats.com/sailing-boats/1988-nautor-swan-46-mk-1-9761515"', '(,)', tysc, NULL)) f(e, a, v, p, s, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, tysc, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'SAVANNAH GIRL, BJ Jan 1 2027'
  FROM b CROSS JOIN LATERAL (VALUES (gf, cls, 'designed'), (cls, yard, 'built_by'), (hull, cls, 'instance_of_design'), (hull, yard, 'hull_built_by'), (listing, hull, 'listing_of')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
SELECT hull, 'https://www.youtube.com/watch?v=t-0VkQhWtY4', 'The Yacht Sales Co.', '1988 Swan 46 SAVANNAH GIRL', 'BJ Jan 1 2027'
  FROM b WHERE NOT EXISTS (SELECT 1 FROM gold.hull_video v WHERE v.hull_id = b.hull AND v.url LIKE '%t-0VkQhWtY4%');
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, 'https://www.youtube.com/watch?v=t-0VkQhWtY4', 'The Yacht Sales Co.', 'SAVANNAH GIRL, a 1988 Swan 46 Mk I, refitted in Sydney', 1
  FROM b WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = b.cls AND v.url LIKE '%t-0VkQhWtY4%');
SELECT hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts, (SELECT count(*) FROM core.relationship WHERE from_entity = hull) AS links FROM b;
COMMIT;
