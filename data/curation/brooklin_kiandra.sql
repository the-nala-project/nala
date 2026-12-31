-- Brooklin Boat Yard (Brooklin, Maine; Joel White, 1960) as a builder, and KIANDRA (2025), Mark Fitzgerald's 56-foot cold-molded offshore
-- cruiser, as a one-off class in Future classics (BJ Dec 31 2026: "new builder", "our secret weapon"). Facts from the yard's own pages.
-- The yard is used if it is already on file under its name or a common spelling. No owner names (site rule). Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tag, kind, url, title, pub, 'YELLOW_OK', now() FROM (VALUES
  ('BBY-KIANDRA', 'builder', 'https://www.brooklinboatyard.com/kiandra-2025', 'Kiandra 2025', 'Brooklin Boat Yard'),
  ('BBY-STORY', 'builder', 'https://www.brooklinboatyard.com/our-story-brooklin-boat-yard', 'The Story of Brooklin Boat Yard', 'Brooklin Boat Yard')) s(tag, kind, url, title, pub)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source b WHERE b.url = s.url);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', 'Brooklin Boat Yard', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'party' AND lower(e.label) IN ('brooklin boat yard', 'brooklin boatyard', 'brooklin boat yard inc.') AND e.merged_into IS NULL);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('party', 'Mark Fitzgerald'), ('design', 'Fitzgerald 56 Kiandra'), ('hull', 'KIANDRA (Fitzgerald 56 2025)')) v(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = t AND e.label = l AND e.merged_into IS NULL);
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND lower(label) IN ('brooklin boat yard', 'brooklin boatyard', 'brooklin boat yard inc.') AND merged_into IS NULL ORDER BY (label = 'Brooklin Boat Yard') DESC, created_at LIMIT 1) AS y,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Mark Fitzgerald' AND merged_into IS NULL) AS mf,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Fitzgerald 56 Kiandra' AND merged_into IS NULL) AS c,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'KIANDRA (Fitzgerald 56 2025)' AND merged_into IS NULL) AS h,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.brooklinboatyard.com/kiandra-2025') AS sk,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.brooklinboatyard.com/our-story-brooklin-boat-yard') AS ss;
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT e, a, v, src, b, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Brooklin Boat Yard and KIANDRA, BJ Dec 31 2026', now()
  FROM k CROSS JOIN LATERAL (VALUES
    (y, 'party_name', '"Brooklin Boat Yard"'::jsonb, ss, 'as_built'), (y, 'party_role', '"builder"', ss, 'as_built'), (y, 'party_status', '"active"', ss, 'as_built'),
    (y, 'location', '"Brooklin, Maine"', ss, 'as_built'), (y, 'website', '"https://www.brooklinboatyard.com"', ss, 'as_built'),
    (mf, 'party_name', '"Mark Fitzgerald"', sk, 'designed'), (mf, 'party_role', '"naval_architect"', sk, 'designed'),
    (c, 'design_name', '"Fitzgerald 56 Kiandra"', sk, 'designed'), (c, 'vessel_type', '"sail"', sk, 'designed'), (c, 'hull_material', '"Cold-molded wood"', sk, 'designed'),
    (c, 'loa_ft', '56.0', sk, 'designed'), (c, 'lwl_ft', '42.5', sk, 'designed'), (c, 'beam_ft', '15.72', sk, 'designed'), (c, 'draft_max_ft', '6.82', sk, 'designed'),
    (c, 'displacement_lb', '47500', sk, 'designed'), (c, 'design_year', '2025', sk, 'designed'),
    (h, 'name', '"KIANDRA"', sk, 'as_built'), (h, 'year_built', '2025', sk, 'as_built'), (h, 'vessel_type', '"sail"', sk, 'as_built')) x(e, a, v, src, b)
 WHERE x.e IS NOT NULL AND NOT EXISTS (SELECT 1 FROM core.claim z WHERE z.entity_id = x.e AND z.attribute = x.a AND z.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, accepted_at, basis, evidence_type, decision_reason)
SELECT c, 'design_era', '"modern"'::jsonb, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), now(), 'curator_observed', 'text', 'Future classics, BJ Dec 31 2026'
  FROM k WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = k.c AND x.attribute = 'design_era' AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, sk, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), n
  FROM k CROSS JOIN LATERAL (VALUES (mf, c, 'designed', 'KIANDRA, Mark Fitzgerald'), (c, y, 'built_by', 'Brooklin Boat Yard, Brooklin, Maine'),
       (h, c, 'instance_of_design', 'KIANDRA, launched July 2025'), (h, y, 'hull_built_by', 'Brooklin Boat Yard, 2025')) x(f, t, rel, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = x.f AND r.to_entity = x.t AND r.rel_type = x.rel AND r.recorded_to IS NULL);
SELECT (SELECT label FROM core.entity WHERE entity_id = y) AS yard, gold.is_modern(c) AS modern, (SELECT count(*) FROM core.claim WHERE entity_id = c) AS class_facts FROM k;
COMMIT;
