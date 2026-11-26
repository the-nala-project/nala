-- The Nala Project: migration 27 — Robert Perry and Valiant (BJ Nov 26, 2026: "throw in Robert Perry, he is a boss too;
-- that now includes the Valiants"; "add valiant and perry").
-- Perry -> Valiant 40 / 42 / 32 are BJ's call (accepted). Perry -> Baba 30 / 35 / 40 (built by Ta Shing) are Claude's
-- knowledge: PROPOSED for BJ to confirm. Uniflite built early Valiant 40 hulls but also power boats: not an alias.

-- 1. the people and the yard
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', x, 'curator:bj' FROM (VALUES ('Robert Perry'), ('Valiant Yachts')) v(x)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'party' AND e.label = v.x AND e.merged_into IS NULL);

-- 2. name spellings (confirmed: BJ named them)
INSERT INTO ref.name_alias (kind, alias, canonical, status, confirmed_by, confirmed_on, note) VALUES
  ('builder',  'Valiant Yachts',              '{Valiant Yachts}', 'confirmed', 'BJ', '2026-11-26', NULL),
  ('builder',  'Valiant',                     '{Valiant Yachts}', 'confirmed', 'BJ', '2026-11-26', 'short form'),
  ('builder',  'Valiant Yachts Corp',         '{Valiant Yachts}', 'confirmed', 'BJ', '2026-11-26', NULL),
  ('builder',  'Valiant Yacht Corporation',   '{Valiant Yachts}', 'confirmed', 'BJ', '2026-11-26', NULL),
  ('designer', 'Robert Perry',                '{Robert Perry}',   'confirmed', 'BJ', '2026-11-26', NULL),
  ('designer', 'Robert H. Perry',             '{Robert Perry}',   'confirmed', 'BJ', '2026-11-26', NULL),
  ('designer', 'Bob Perry',                   '{Robert Perry}',   'confirmed', 'BJ', '2026-11-26', NULL),
  ('designer', 'Perry Design Review',         '{Robert Perry}',   'confirmed', 'BJ', '2026-11-26', 'his design office')
ON CONFLICT (kind, alias) DO NOTHING;

-- 3. Valiant's HIN builder code (seen in the USCG and Canadian files)
INSERT INTO ref.builder_mic (mic, builder, status, seen, example, note, confirmed_by, confirmed_on) VALUES
  ('VAL', 'Valiant Yachts', 'confirmed', 1, 'VALIANT YACHTS', 'BJ added Valiant Nov 26; few HINs seen so far, watch it', 'BJ', '2026-11-26')
ON CONFLICT (mic) DO NOTHING;

-- 4. the models BJ named: built by Valiant, designed by Perry
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', x, 'curator:bj' FROM (VALUES ('Valiant 40'), ('Valiant 42'), ('Valiant 32')) v(x)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'design' AND lower(e.label) = lower(v.x) AND e.merged_into IS NULL);

INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT d.entity_id, p.entity_id, 'built_by', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), 'BJ Nov 26: Valiants'
  FROM core.entity d, core.entity p
 WHERE d.entity_type = 'design' AND d.label IN ('Valiant 40','Valiant 42','Valiant 32') AND d.merged_into IS NULL
   AND p.entity_type = 'party' AND p.label = 'Valiant Yachts' AND p.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = d.entity_id AND r.to_entity = p.entity_id AND r.rel_type = 'built_by' AND r.recorded_to IS NULL);

INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT p.entity_id, d.entity_id, 'designed', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), 'BJ Nov 26: Perry designed the Valiants'
  FROM core.entity d, core.entity p
 WHERE d.entity_type = 'design' AND d.label IN ('Valiant 40','Valiant 42','Valiant 32') AND d.merged_into IS NULL
   AND p.entity_type = 'party' AND p.label = 'Robert Perry' AND p.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = p.entity_id AND r.to_entity = d.entity_id AND r.rel_type = 'designed' AND r.recorded_to IS NULL);

-- 5. Perry also drew the Babas (built by Ta Shing): proposed, for BJ to confirm
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, note)
SELECT p.entity_id, d.entity_id, 'designed', 'claude:knowledge', 'agent', 'single_source',
       'Robert Perry designed the Baba 30/35/40 for Ta Shing (to confirm)'
  FROM core.entity d, core.entity p
 WHERE d.entity_type = 'design' AND d.label IN ('Baba 30','Baba 35','Baba 40') AND d.merged_into IS NULL
   AND p.entity_type = 'party' AND p.label = 'Robert Perry' AND p.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = p.entity_id AND r.to_entity = d.entity_id AND r.rel_type = 'designed' AND r.recorded_to IS NULL);

-- 6. the Valiant 40 photos collected earlier now have their model
UPDATE bronze.image SET design_id = (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Valiant 40' AND merged_into IS NULL LIMIT 1)
 WHERE subject = 'Valiant 40' AND design_id IS NULL;
