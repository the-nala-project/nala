-- ARGYLL, the 1948 Sparkman & Stephens 57 ft yawl (design 381), built by Simms Brothers, Marshfield, Massachusetts (BJ, Jan 1 2027:
-- "look at the vintage 'coffee grinder' winch on the stern, that is cool!"). Her own one-off class, "Simms S&S 57 Yawl", so she gets a page.
-- Not the 1974 Hinckley ARGYLL already on file (USCG 561096): a different boat. Owners never named. Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Sparkman & Stephens' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Sparkman & Stephens'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tg, k, u, ti, pb, 'YELLOW_OK', now() FROM (VALUES
  ('CSB-ARGYLL', 'registry', 'https://classicsailboats.org/?p=31106', 'Olin Stephens ARGYLL', 'Classic Sailboats'),
  ('PVC-ARGYLL', 'press', 'https://mail.puigvelaclassica.com/?p=2002', 'Argyll', 'Puig Vela Clàssica Barcelona'),
  ('CYI-ARGYLL', 'registry', 'https://classicyachtinfo.com/yachts/argyll-2', 'Argyll', 'Classic Yacht Info')) z(tg, k, u, ti, pb)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = u);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('design', 'Simms S&S 57 Yawl'), ('party', 'Simms Brothers'), ('hull', 'ARGYLL (Simms S&S 57 Yawl 1948)')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Simms S&S 57 Yawl' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'ARGYLL (Simms S&S 57 Yawl 1948)' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Simms Brothers' AND merged_into IS NULL) AS yard,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Sparkman & Stephens' AND merged_into IS NULL) AS ss,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://classicsailboats.org/?p=31106') AS csb,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://mail.puigvelaclassica.com/?p=2002') AS pvc;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, '(,)'::daterange, s, 'text', 'designed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'ARGYLL, BJ Jan 1 2027', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (cls,  'design_name',     '"Simms S&S 57 Yawl"'::jsonb, csb, 'Sparkman & Stephens design number 381, drawn in 1946'),
    (cls,  'brand',           '"Sparkman & Stephens"', csb, NULL),
    (cls,  'vessel_type',     '"sail"', csb, NULL),
    (cls,  'loa_ft',          '57.42', csb, '57 ft 5 in'),
    (cls,  'lwl_ft',          '40', csb, '40 ft 0 in'),
    (cls,  'beam_ft',         '12.75', csb, '12 ft 9 in'),
    (cls,  'draft_max_ft',    '8.17', csb, '8 ft 2 in'),
    (cls,  'ballast_lb',      '17857', csb, '8,100 kg'),
    (cls,  'hull_material',   '"wood"', csb, 'Double-planked mahogany on laminated cedar frames'),
    (hull, 'name',            '"ARGYLL"', csb, 'Sail number 125'),
    (hull, 'year_built',      '1948', csb, 'Launched 1948'),
    (hull, 'loa_ft',          '57.42', csb, '57 ft 5 in'),
    (hull, 'hull_material',   '"wood"', csb, 'Double-planked mahogany on laminated cedar frames')) f(e, a, v, s, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, csb, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'ARGYLL, BJ Jan 1 2027'
  FROM b CROSS JOIN LATERAL (VALUES (cls, yard, 'built_by'), (ss, cls, 'designed'), (hull, cls, 'instance_of_design'), (hull, yard, 'hull_built_by')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
SELECT hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts, (SELECT count(*) FROM core.relationship WHERE from_entity = hull) AS links FROM b;
COMMIT;
