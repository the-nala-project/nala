-- S&S 47, the 1973 Admiral's Cup class (BJ Dec 30 2026: "3 47's will make a class"), with her three: LOVE & WAR (Australia, cold moulded
-- Oregon by Quilkey), SAUDADE (Germany, aluminium, 1973 Admiral's Cup top scorer) and PROSPECT OF WHITBY (UK, 1973; the fourth of Arthur
-- Slater's PROSPECTs). The museum record says LOVE & WAR was "almost identical" to the other two, a refinement of them.
-- Class figures: S&S design 2149 (PROSPECT OF WHITBY IV) as the classic-boat blog gives them; LOA and beam agree with the race's own records.
-- Two more boats are said to be design 2149 sisters (BATTLECRY, STRUNTJE V): one source only, so named in the class note, not added as hulls.
-- Owners named only from 1973 published records (over 50 years back). No later owners. Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_id = '061a8577-236a-4b1f-aadc-e08c237e24fe' AND entity_type = 'party' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'Sparkman & Stephens not found'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tg, k, u, ti, pb, 'YELLOW_OK', now() FROM (VALUES
  ('ARHV-LOVEWAR', 'press', 'https://arhv.sea.museum/objects/188052/love--war', 'Love & War (HV000572)', 'Australian Register of Historic Vessels'),
  ('RSHYR-1973-LOVEWAR', 'press', 'https://rolexsydneyhobart.com/race/1973/yachts/love-war/', 'Love & War, 1973', 'Rolex Sydney Hobart Yacht Race'),
  ('RSHYR-1973-PROSPECT', 'press', 'https://rolexsydneyhobart.com/race/1973/yachts/prospect-of-whitby', 'Prospect of Whitby, 1973', 'Rolex Sydney Hobart Yacht Race'),
  ('CWB-SS2149', 'class_data', 'https://classicwoodboat.blogspot.com/2017/04/design-2149-prospect-of-whitby-iv.html', 'Design 2149 Prospect of Whitby IV', 'classicwoodboat'),
  ('YACHTDE-SAUDADE', 'press', 'https://www.yacht.de/en/yachts/cruising-yachts/saudade-the-red-sow-in-retirement/', '"Saudade": The "red sow" in retirement', 'YACHT'),
  ('YACHTDE-AC1973', 'press', 'https://www.yacht.de/en/races/admiral-s-cup-albert-buell-on-the-first-german-victory-50-years-ago/', 'Albert Büll on the first German victory 50 years ago', 'YACHT')) z(tg, k, u, ti, pb)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = u);
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('design', 'S&S 47'), ('party', 'Quilkey Bros.'),
  ('hull', 'LOVE & WAR (S&S 47 1973)'), ('hull', 'SAUDADE (S&S 47 1973)'), ('hull', 'PROSPECT OF WHITBY (S&S 47 1973)')) z(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = t AND label = l AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'S&S 47' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Quilkey Bros.' AND merged_into IS NULL) AS quilkey,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'LOVE & WAR (S&S 47 1973)' AND merged_into IS NULL) AS lw,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'SAUDADE (S&S 47 1973)' AND merged_into IS NULL) AS sau,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'PROSPECT OF WHITBY (S&S 47 1973)' AND merged_into IS NULL) AS pow,
       '061a8577-236a-4b1f-aadc-e08c237e24fe'::uuid AS ss,
       (SELECT min(source_id) FROM bronze.source WHERE tag = 'ARHV-LOVEWAR') AS arhv,
       (SELECT min(source_id) FROM bronze.source WHERE tag = 'RSHYR-1973-LOVEWAR') AS rlw,
       (SELECT min(source_id) FROM bronze.source WHERE tag = 'RSHYR-1973-PROSPECT') AS rpow,
       (SELECT min(source_id) FROM bronze.source WHERE tag = 'CWB-SS2149') AS cwb,
       (SELECT min(source_id) FROM bronze.source WHERE tag = 'YACHTDE-SAUDADE') AS ysau,
       (SELECT min(source_id) FROM bronze.source WHERE tag = 'YACHTDE-AC1973') AS yac;
DO $$ BEGIN IF (SELECT cls IS NULL OR lw IS NULL OR sau IS NULL OR pow IS NULL OR arhv IS NULL OR cwb IS NULL FROM b) THEN RAISE EXCEPTION 'S&S 47: an entity or source is missing'; END IF; END $$;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, '(,)'::daterange, s, 'text', bs, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'S&S 47 class, BJ Dec 30 2026', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (cls, 'design_name',     '"S&S 47"'::jsonb, arhv, 'designed', NULL::text),
    (cls, 'brand',           '"S&S"', arhv, 'designed', 'The 1973 Admiral''s Cup 47s: one-offs in wood and aluminium, near sisters. Design 2149 (PROSPECT OF WHITBY IV) is said to have two more sisters, BATTLECRY and STRUNTJE V'),
    (cls, 'vessel_type',     '"sail"', arhv, 'designed', NULL),
    (cls, 'design_era',      '"classic"', arhv, 'designed', NULL),
    (cls, 'loa_ft',          '47.0', cwb, 'designed', '47 ft 0 in (design 2149); 14.33 m in the race records'),
    (cls, 'lwl_ft',          '34.58', cwb, 'designed', '34 ft 7 in (design 2149)'),
    (cls, 'beam_ft',         '13.42', cwb, 'designed', '13 ft 5 in (design 2149); LOVE & WAR 4.09 m'),
    (cls, 'draft_max_ft',    '7.58', cwb, 'designed', '7 ft 7 in (design 2149); LOVE & WAR 2.24 m'),
    (cls, 'displacement_lb', '28195', cwb, 'designed', 'design 2149'),
    (lw,  'name',            '"LOVE & WAR"', arhv, 'registry', NULL),
    (lw,  'year_built',      '1973', rlw, 'registry', 'Launched August 1973, Quilkey, Taren Point NSW'),
    (lw,  'hull_material',   '"Wood"', arhv, 'registry', 'Cold moulded, four layers of Oregon'),
    (lw,  'loa_ft',          '47.01', rlw, 'registry', '14.33 m'),
    (lw,  'beam_ft',         '13.42', rlw, 'registry', '4.09 m'),
    (lw,  'draft_max_ft',    '7.35', rlw, 'registry', '2.24 m'),
    (sau, 'name',            '"SAUDADE"', ysau, 'as_built', NULL),
    (sau, 'year_built',      '1973', yac, 'as_built', 'Albert Büll''s first Admiral''s Cup yacht; top scorer of the winning German team, 1973. "The red sow", for her colour'),
    (sau, 'hull_material',   '"Aluminum"', ysau, 'as_built', 'Aluminium, as listed for sale in the Netherlands'),
    (pow, 'name',            '"PROSPECT OF WHITBY"', rpow, 'registry', 'The fourth of Arthur Slater''s PROSPECT OF WHITBYs, design 2149'),
    (pow, 'year_built',      '1973', rpow, 'registry', 'UK Southern Cross Cup team, 1973'),
    (pow, 'loa_ft',          '47.01', rpow, 'registry', '14.33 m'),
    (pow, 'beam_ft',         '13.25', rpow, 'registry', '4.04 m'),
    (pow, 'draft_max_ft',    '7.25', rpow, 'registry', '2.21 m')) f(e, a, v, s, bs, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, s, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'S&S 47 class, BJ Dec 30 2026'
  FROM b CROSS JOIN LATERAL (VALUES (ss, cls, 'designed', arhv), (lw, cls, 'instance_of_design', arhv), (sau, cls, 'instance_of_design', arhv),
                                    (pow, cls, 'instance_of_design', rpow), (lw, quilkey, 'hull_built_by', rlw)) z(f, t, rel, s)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
SELECT cls, (SELECT count(*) FROM core.claim WHERE entity_id = cls AND recorded_to IS NULL) AS class_facts,
       (SELECT count(*) FROM core.relationship WHERE to_entity = cls AND rel_type = 'instance_of_design' AND recorded_to IS NULL) AS boats FROM b;
COMMIT;
