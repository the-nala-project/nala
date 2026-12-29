-- Alden 44, the class, with the film of a 1984 cutter (BJ, Dec 14 2026: definitely a page, this is the first one).
-- Adds only. Safe to repeat. The film boat's name is not shown, so no boat record is made for her. No broker's person named.
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tg, k, u, ti, pb, 'YELLOW_OK', now() FROM (VALUES
  ('YH-ALDEN44', 'broker', 'https://www.youtube.com/watch?v=5CJ7wAdE_18', 'Global cutter rig sailboat: 1984 Alden 44', 'Yacht Hunters'),
  ('SBC-ALDEN44', 'class_data', 'https://www.sailboat-cruising.com/Alden-44-Sailboat-Specs.html', 'The Alden 44 Sailboat', 'Sailboat Cruising'),
  ('MAURIPRO-ALDEN44', 'class_data', 'https://www.mauripro.com/collections/sailboat-data-alden-44', 'Sailboat data: Alden 44', 'MAURIPRO Sailing')) z(tg, k, u, ti, pb)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = u);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('design', 'Alden 44'), ('party', 'Niels Helleberg'), ('party', 'Tillotson-Pearson')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Alden 44' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Tillotson-Pearson' AND merged_into IS NULL) AS yard,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Niels Helleberg' AND merged_into IS NULL) AS hell,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=5CJ7wAdE_18') AS film,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.sailboat-cruising.com/Alden-44-Sailboat-Specs.html') AS sbc,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.mauripro.com/collections/sailboat-data-alden-44') AS mp;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note, multi_valued)
SELECT e, a, v, '(,)'::daterange, s, 'text', bs, 'curator:bj', 'curator', cf, 'accepted', 'curator:bj', now(), 'Alden 44 page, BJ Dec 14 2026', now(), n, a = 'party_role'
  FROM b CROSS JOIN LATERAL (VALUES
    (cls, 'design_name',  '"Alden 44"'::jsonb, film, 'broker_claimed', 'broker_claimed', NULL::text),
    (cls, 'brand',        '"Alden"', film, 'broker_claimed', 'broker_claimed', NULL),
    (cls, 'vessel_type',  '"sail"', film, 'broker_claimed', 'broker_claimed', NULL),
    (cls, 'loa_ft',       '44.2', mp, 'designed', 'multi_source', '44 ft 2 in'),
    (cls, 'lwl_ft',       '34.1', mp, 'designed', 'multi_source', '34 ft 1 in'),
    (cls, 'beam_ft',      '12.5', mp, 'designed', 'multi_source', '12 ft 6 in; Coast Guard records agree'),
    (cls, 'draft_max_ft', '8.75', sbc, 'designed', 'single_source', 'Centerboard down'),
    (cls, 'draft_min_ft', '4.92', sbc, 'designed', 'multi_source', 'Centerboard up'),
    (cls, 'displacement_lb', '24500', mp, 'designed', 'multi_source', NULL),
    (cls, 'ballast_lb',   '10000', mp, 'designed', 'multi_source', NULL),
    (hell, 'party_role',  '"naval_architect"', sbc, NULL, 'multi_source', 'Of the Alden office')) f(e, a, v, s, bs, cf, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, s, 'curator:bj', 'curator', 'multi_source', 'accepted', 'curator:bj', now(), 'Alden 44 page, BJ Dec 14 2026'
  FROM b CROSS JOIN LATERAL (VALUES (cls, yard, 'built_by', mp), (hell, cls, 'designed', sbc)) z(f, t, rel, s)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, 'https://www.youtube.com/watch?v=5CJ7wAdE_18', 'Yacht Hunters', 'A 1984 Alden 44 cutter. See the solid teak and holly cabin sole at 23:50', 1 FROM b
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = cls AND v.url LIKE '%5CJ7wAdE_18%');
SELECT cls, (SELECT count(*) FROM core.claim WHERE entity_id = cls) AS facts FROM b;
COMMIT;
