-- Nicholson 55, the class, with EAGER (1970, built as LUTINE) and Berthon's film of her (BJ, Dec 14 2026: "new class page for her / euro").
-- European side: to move to the European page when that is built. Adds only. Safe to repeat.
-- Left out: waterline, displacement, ballast and number built (sources disagree or single weak source). No owner or broker's person named.
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tg, k, u, ti, pb, 'YELLOW_OK', now() FROM (VALUES
  ('BERTHON-EAGER', 'broker', 'https://www.youtube.com/watch?v=xTuNN-vGheM', 'Nicholson 55 Custom (EAGER) Walkthrough', 'Berthon International'),
  ('WIKI-LUTINE', 'press', 'https://en.wikipedia.org/wiki/Lutine_(yacht)', 'Lutine (yacht)', 'Wikipedia'),
  ('MAURIPRO-NIC55', 'class_data', 'https://www.mauripro.com/collections/sailboat-data-nicholson-55', 'Sailboat data: Nicholson 55', 'MAURIPRO Sailing')) z(tg, k, u, ti, pb)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = u);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('design', 'Nicholson 55'), ('party', 'Camper & Nicholsons'), ('party', 'Raymond Wall'),
  ('hull', 'EAGER (Nicholson 55 1970)'), ('listing', 'Nicholson 55 1970 [BERTHON EAGER]')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'EAGER (Nicholson 55 1970)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'listing' AND label = 'Nicholson 55 1970 [BERTHON EAGER]' AND merged_into IS NULL) AS listing,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Nicholson 55' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Camper & Nicholsons' AND merged_into IS NULL) AS yard,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Raymond Wall' AND merged_into IS NULL) AS wall,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=xTuNN-vGheM') AS film,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://en.wikipedia.org/wiki/Lutine_(yacht)') AS wiki,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.mauripro.com/collections/sailboat-data-nicholson-55') AS mp;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note, multi_valued)
SELECT e, a, v, p, s, 'text', bs, 'curator:bj', 'curator', cf, 'accepted', 'curator:bj', now(), 'Nicholson 55 and EAGER, BJ Dec 14 2026', now(), n, a = 'party_role'
  FROM b CROSS JOIN LATERAL (VALUES
    (cls, 'design_name',  '"Nicholson 55"'::jsonb, '(,)'::daterange, film, 'broker_claimed', 'broker_claimed', NULL::text),
    (cls, 'brand',        '"Nicholson"', '(,)', film, 'broker_claimed', 'broker_claimed', 'Camper & Nicholsons, England'),
    (cls, 'vessel_type',  '"sail"', '(,)', film, 'broker_claimed', 'broker_claimed', NULL),
    (cls, 'loa_ft',       '53.8', '(,)', wiki, 'designed', 'single_source', 'Listings give 53.5 to 53.8 ft'),
    (cls, 'beam_ft',      '14.3', '(,)', mp, 'designed', 'single_source', NULL),
    (cls, 'draft_max_ft', '8.3', '(,)', wiki, 'designed', 'single_source', 'Deepest figure used; others say 7.9 to 8.2 ft'),
    (yard, 'party_role',  '"builder"', '(,)', wiki, NULL, 'single_source', NULL),
    (wall, 'party_role',  '"naval_architect"', '(,)', wiki, NULL, 'single_source', NULL),
    (hull, 'name',       '"EAGER"', '(,)', film, 'broker_claimed', 'broker_claimed', 'Built as LUTINE; ACCLAIM from 1999; EAGER after the 2006 sale'),
    (hull, 'year_built', '1970', '(,)', wiki, 'designed', 'single_source', 'Built and launched 1970, yard number 1016; first Nicholson 55'),
    (listing, 'listing_status', '"active"', '[2017-09-18,2017-09-19)', film, 'broker_claimed', 'broker_claimed', 'For sale when the film was posted; off the market since'),
    (listing, 'listing_url',  '"https://www.youtube.com/watch?v=xTuNN-vGheM"', '(,)', film, 'broker_claimed', 'broker_claimed', NULL)) f(e, a, v, p, s, bs, cf, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, s, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Nicholson 55 and EAGER, BJ Dec 14 2026'
  FROM b CROSS JOIN LATERAL (VALUES (cls, yard, 'built_by', wiki), (wall, cls, 'designed', wiki), (hull, cls, 'instance_of_design', film), (hull, yard, 'hull_built_by', wiki), (listing, hull, 'listing_of', film)) z(f, t, rel, s)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
SELECT hull, 'https://www.youtube.com/watch?v=xTuNN-vGheM', 'Berthon International', 'EAGER, the first Nicholson 55', DATE '2017-09-18' FROM b
ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, 'https://www.youtube.com/watch?v=xTuNN-vGheM', 'Berthon International', 'EAGER, the first Nicholson 55', 1 FROM b
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = cls AND v.url LIKE '%xTuNN-vGheM%');
SELECT cls, hull, (SELECT count(*) FROM core.claim WHERE entity_id = cls) AS class_facts, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts FROM b;
COMMIT;
