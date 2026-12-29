-- TENACIOUS, the Sparkman & Stephens 61, a page of her own (curator, Dec 14 2026: "Yes, use it"; he sees the page before it goes live).
-- Adds only. Safe to repeat. Builder and first owner not confirmed, so left blank. No present owner named. Draft: the deepest given.
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tg, k, u, ti, pb, 'YELLOW_OK', now() FROM (VALUES
  ('SCHEP-TENACIOUS', 'broker', 'https://www.youtube.com/watch?v=y7aRGY5xv7o', 'Sparkman & Stephens 61: Tenacious', 'Jachtmakelaardij Schepenkring Lelystad'),
  ('CYI-WARBABY', 'press', 'https://classicyachtinfo.com/yachts/war-baby-3', 'Yacht: War Baby', 'Classic Yacht Info'),
  ('YACHTADVERT-TENACIOUS', 'broker', 'https://www.yachtadvert.com/pdf-2721-sparkman-et-stephens-61.html', 'Sparkman & Stephens 61, 1972', 'Yachtadvert')) z(tg, k, u, ti, pb)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = u);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('design', 'Sparkman & Stephens 61'), ('hull', 'TENACIOUS (Sparkman & Stephens 61 1972)')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Sparkman & Stephens 61' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'TENACIOUS (Sparkman & Stephens 61 1972)' AND merged_into IS NULL) AS boat,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Sparkman & Stephens' AND merged_into IS NULL) AS ss,
       (SELECT min(source_id) FROM bronze.source WHERE url LIKE '%y7aRGY5xv7o') AS film,
       (SELECT min(source_id) FROM bronze.source WHERE url LIKE '%classicyachtinfo.com/yachts/war-baby-3') AS cyi,
       (SELECT min(source_id) FROM bronze.source WHERE url LIKE '%pdf-2721-sparkman%') AS ad;
DO $$ BEGIN IF (SELECT ss IS NULL FROM b) THEN RAISE EXCEPTION 'S&S is missing'; END IF; END $$;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, '(,)'::daterange, s, 'text', bs, 'curator:bj', 'curator', cf, 'accepted', 'curator:bj', now(), 'TENACIOUS page, curator Dec 14 2026', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (cls,  'design_name',     '"Sparkman & Stephens 61"'::jsonb, film, 'broker_claimed', 'broker_claimed', NULL::text),
    (cls,  'brand',           '"Sparkman & Stephens"', film, 'broker_claimed', 'broker_claimed', NULL),
    (cls,  'vessel_type',     '"sail"', film, 'broker_claimed', 'broker_claimed', NULL),
    (cls,  'design_year',     '1971', cyi, 'designed', 'single_source', 'Launched 1972'),
    (cls,  'hull_material',   '"Aluminum"', ad, 'broker_claimed', 'multi_source', NULL),
    (cls,  'loa_ft',          '61.4', cyi, 'designed', 'multi_source', '61 ft 5 in; the auction listing gives 18.60 m (61.0 ft)'),
    (cls,  'lwl_ft',          '46', cyi, 'designed', 'single_source', NULL),
    (cls,  'beam_ft',         '16.2', ad, 'broker_claimed', 'broker_claimed', '4.95 m; Classic Yacht Info gives 15 ft 8 in'),
    (cls,  'draft_max_ft',    '9.2', ad, 'broker_claimed', 'broker_claimed', '2.80 m, the deepest given; Classic Yacht Info gives 8 ft 11 in'),
    (cls,  'displacement_lb', '46300', ad, 'broker_claimed', 'broker_claimed', 'About 21,000 kg'),
    (boat, 'name',            '"TENACIOUS"', ad, 'broker_claimed', 'multi_source', 'Launched as DORA IV; later WAR BABY; TENACIOUS again'),
    (boat, 'year_built',      '1972', cyi, 'as_built', 'multi_source', NULL)) f(e, a, v, s, bs, cf, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, s, 'curator:bj', 'curator', 'multi_source', 'accepted', 'curator:bj', now(), 'TENACIOUS page, curator Dec 14 2026'
  FROM b CROSS JOIN LATERAL (VALUES (ss, cls, 'designed', cyi), (boat, cls, 'instance_of_design', cyi)) z(f, t, rel, s)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, 'https://www.youtube.com/watch?v=y7aRGY5xv7o', 'Jachtmakelaardij Schepenkring Lelystad', 'TENACIOUS: her story, and how she stands today', 1 FROM b
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = cls AND v.url LIKE '%y7aRGY5xv7o%');
-- seen at auction, May 2026 (lot open to May 18; result not known, so no price): that makes her a known survivor
INSERT INTO core.entity (entity_type, label, created_by) SELECT 'listing', 'TENACIOUS (Sparkman & Stephens 61 1972) [Yachtadvert 2721]', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'listing' AND label LIKE '%[Yachtadvert 2721]' AND merged_into IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, accepted_at, note)
SELECT l.entity_id, a, v, p, ad, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), now(), n
  FROM b JOIN core.entity l ON l.entity_type = 'listing' AND l.label LIKE '%[Yachtadvert 2721]' AND l.merged_into IS NULL CROSS JOIN LATERAL (VALUES
    ('listing_status', '"ended"'::jsonb, '[2026-05-18,)'::daterange, 'Online auction open to May 18 2026; result not known'),
    ('listing_url', '"https://www.yachtadvert.com/pdf-2721-sparkman-et-stephens-61.html"', '(,)', NULL)) f(a, v, p, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = l.entity_id AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT l.entity_id, boat, 'listing_of', ad, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'TENACIOUS page, curator Dec 14 2026'
  FROM b JOIN core.entity l ON l.entity_type = 'listing' AND l.label LIKE '%[Yachtadvert 2721]' AND l.merged_into IS NULL
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = l.entity_id AND x.rel_type = 'listing_of' AND x.recorded_to IS NULL);
SELECT cls, boat FROM b;
COMMIT;
