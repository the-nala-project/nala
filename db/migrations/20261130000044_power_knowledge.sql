-- The Nala Project: migration 44 — what BJ knows about power boats and their care (BJ, Nov 30 2026).
-- 1. Care signals: brokers write "epoxy barrier coat", "bottom peeled", "new bottom", "engines overhauled" when a boat has been
--    looked after; they become fitted features (group 'care') the equipment reader proposes, shown on Class Profiles and dossiers.
--    Plus stabilizers (power comfort). Engine hours themselves are engine facts (migration 43, `collector engines`).
-- 2. Hunt is a builder AND a designer: C. Raymond Hunt Associates (the deep-V hull) designs boats other yards build.
--    "Hunt" alone is never an alias (it would match Hunter, a banned brand); the builder is "Hunt Yachts" (migration 43).
-- 3. Hinckley's power boats are Downeast Picnic Boats or Talaria jet boats: the Picnic Boat design says so.
-- 5. Power styles (BJ): express cruiser, downeast, sportfisherman, trawler, cabin cruiser, sedan, center console, motor yacht.
--    Center consoles only from 40 ft (under 40 they are mass-market; the big ones run to millions).

-- 1. Care signals
ALTER TABLE ref.equipment_feature DROP CONSTRAINT IF EXISTS equipment_feature_grp_check;
ALTER TABLE ref.equipment_feature ADD CONSTRAINT equipment_feature_grp_check
  CHECK (grp IN ('upgrade','comfort','navigation','sail handling','power','care'));
INSERT INTO ref.equipment_feature (feature, label, grp, pattern, sort) VALUES
  ('barrier_coat',    'Epoxy barrier coat',                     'care',    '\m(epoxy\s+)?barrier[\s-]*coat(ed|ing)?\M', 110),
  ('bottom_peel',     'Bottom peeled / blister repair',         'care',    '\m(bottom|hull|gel\s*coat|epoxy)\s+peel(ed|ing)?\M|\mpeel(ed)?\s+(and\s+)?(re-?)?(barrier|epoxy|the\s+bottom)\M|\msoda[\s-]*blast(ed|ing)?\M', 120),
  ('bottom_job',      'Recent bottom job',                      'care',    '\m(new|fresh|recent)\s+bottom(\s+paint)?\M|\mbottom\s+(job|painted|paint(ed)?\s+(in\s+)?(20\d\d|this\s+(spring|season)))\M', 130),
  ('engine_overhaul', 'Engine rebuilt or overhauled',           'care',    '\mengines?\M[^.]{0,30}\m(rebuilt|overhauled|top[\s-]end)\M|\m(rebuilt|overhauled)\s+(main\s+|port\s+|starboard\s+|both\s+)?engines?\M', 140),
  ('running_gear',    'New running gear (shafts, props, cutless)', 'care', '\mnew\s+(shafts?|props?|propellers?|cutless\s+bearings?|running\s+gear)\M', 150),
  ('service_records', 'Maintenance records available',          'care',    '\m(maintenance|service)\s+(records|logs|history)\M', 160),
  ('pro_maintained',  'Professionally maintained',              'care',    '\m(professionally|yard|meticulously)[\s-]+maintained\M|\myard[\s-]+kept\M', 170),
  ('stabilizers',     'Stabilizers (gyro or fins)',             'comfort', '\m(seakeeper|gyro\s+stabili[sz]er|stabili[sz]ers?)\M', 180)
ON CONFLICT (feature) DO NOTHING;

-- 2. Hunt the designer
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', 'C. Raymond Hunt Associates', 'migration:44'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'party' AND label = 'C. Raymond Hunt Associates' AND merged_into IS NULL);
INSERT INTO ref.name_alias (kind, alias, canonical, status, note, added_on, confirmed_by, confirmed_on)
SELECT 'designer', a, ARRAY['C. Raymond Hunt Associates'], 'confirmed', 'BJ: Hunt is a builder and a designer (migration 44)', current_date, 'BJ', current_date
  FROM unnest(ARRAY['C. Raymond Hunt Associates','C. Raymond Hunt','C. Ray Hunt','Ray Hunt','Raymond Hunt','Hunt Associates','Hunt Design']) a
 WHERE NOT EXISTS (SELECT 1 FROM ref.name_alias n WHERE n.kind = 'designer' AND n.alias = a);

-- 3. Hinckley's power line: the Picnic Boat design (Talaria designs come from the catalog when BJ names those groups)
INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at, note)
SELECT d.entity_id, a.attr, to_jsonb(a.val), 'curator_observed', 'curator:bj', 'curator', 'curator_observed', 'accepted',
       'curator:bj', now(), 'BJ Nov 30 2026: Hinckley power boats are Downeast Picnic Boats or Talaria jet boats', now(), a.note
  FROM core.entity d
 CROSS JOIN (VALUES ('vessel_type', 'power', NULL), ('power_style', 'downeast', 'Downeast picnic boat'), ('drive_type', 'jet', 'water-jet drive')) a(attr, val, note)
 WHERE d.entity_type = 'design' AND d.merged_into IS NULL AND d.label = 'Hinckley Picnic Boat'
   AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = d.entity_id AND c.attribute = a.attr AND c.recorded_to IS NULL);

-- 4. Power-only builders: a registered boat whose builder is one of these is a power boat, whatever the registry's
--    (often blank) propulsion says, so the fleet never puts it on a sail design. Found on staging Nov 30: Talaria-built
--    Hinckleys and Sabrelines landed on the Hinckley 37 and Sabre 363 sail designs by size alone.
CREATE TABLE IF NOT EXISTS ref.power_builder (
    spelling  citext PRIMARY KEY,
    note      text,
    added_on  date NOT NULL DEFAULT current_date,
    added_by  text NOT NULL DEFAULT 'BJ'
);
INSERT INTO ref.power_builder (spelling, note) VALUES
  ('Talaria', 'Hinckley''s power line (jet boats)'), ('Sabreline', 'Sabre''s power line'),
  ('Grand Banks', 'trawlers, Eastbay'), ('Eastbay', 'Grand Banks Eastbay'), ('Fleming', NULL), ('Hatteras', NULL),
  ('Viking Yacht', NULL), ('Bertram', NULL), ('Burger Boat', NULL), ('Back Cove', NULL), ('Hunt Yacht', NULL),
  ('Palm Beach Motor', NULL)
ON CONFLICT (spelling) DO NOTHING;
COMMENT ON TABLE ref.power_builder IS 'Builders that build only power boats: their registered boats never match a sail design (migration 44)';

-- 5. Power styles: the one list power_style takes (BJ Nov 30), with the smallest length admitted for each
CREATE TABLE IF NOT EXISTS ref.power_style (
    style       text PRIMARY KEY,
    label       text NOT NULL,
    min_loa_ft  numeric NOT NULL DEFAULT 35,   -- the 35 ft rule, unless the style needs more
    note        text
);
INSERT INTO ref.power_style (style, label, min_loa_ft, note) VALUES
  ('express cruiser', 'Express cruiser', 35, NULL),
  ('downeast',        'Downeast',        35, 'lobster-boat lineage: Hinckley Picnic Boat and Talaria, Back Cove, Hunt, Sabre'),
  ('sportfisherman',  'Sportfisherman',  35, 'convertibles: Viking, Bertram, Hatteras'),
  ('trawler',         'Trawler',         35, 'Grand Banks and the like'),
  ('cabin cruiser',   'Cabin cruiser',   35, NULL),
  ('sedan',           'Sedan',           35, NULL),
  ('center console',  'Center console',  40, 'BJ: none under 40 ft; the big ones run to millions'),
  ('motor yacht',     'Motor yacht',     35, 'Hatteras motor yachts, Burger')
ON CONFLICT (style) DO NOTHING;
UPDATE core.attribute_def SET description = 'Power style, one of ref.power_style: express cruiser, downeast, sportfisherman, trawler, cabin cruiser, sedan, center console (40 ft+), motor yacht'
 WHERE attribute = 'power_style';
-- a power style's own minimum length (center consoles 40 ft) on top of the 35 ft rule; NULL style or length = no opinion
CREATE OR REPLACE FUNCTION ref.power_style_admitted(p_style text, p_length numeric) RETURNS boolean LANGUAGE sql STABLE AS $$
  SELECT p_style IS NULL OR p_length IS NULL
      OR coalesce((SELECT p_length >= s.min_loa_ft - 0.5 FROM ref.power_style s WHERE s.style = lower(p_style)), true)
$$;
COMMENT ON FUNCTION ref.power_style_admitted IS 'Power style length floor (center consoles 40 ft), 0.5 ft registry tolerance (migration 44)';

-- 6. Builders with their own minimum length (BJ Nov 30): Alerion and Spirit Yachts build very high-end gentleman's daysailers;
--    admitted from 29 ft (not 35). Spirit Yachts (UK) joins as a tracked builder: some of their boats are in the US.
--    The alias is "Spirit Yachts" only: plain "Spirit" would match the Sabre Spirit and every boat named Free Spirit.
CREATE TABLE IF NOT EXISTS ref.builder_min_loa (
    builder     text PRIMARY KEY,          -- party label
    pattern     text NOT NULL,             -- case-insensitive regex on a builder / make text
    min_loa_ft  numeric NOT NULL,
    note        text,
    added_by    text NOT NULL DEFAULT 'BJ',
    added_on    date NOT NULL DEFAULT current_date
);
INSERT INTO ref.builder_min_loa (builder, pattern, min_loa_ft, note) VALUES
  ('Alerion Yachts', 'alerion',       29, 'very high-end gentleman''s daysailers'),
  ('Spirit Yachts',  'spirit\s*yacht', 29, 'British builder of classic-style daysailers; some in the US')
ON CONFLICT (builder) DO NOTHING;

CREATE OR REPLACE FUNCTION ref.size_admitted(p_builder text, p_model text, p_length numeric) RETURNS boolean LANGUAGE sql STABLE AS $$
  SELECT coalesce(p_length, 0) >= 34.5                                          -- 35 ft, with 0.5 ft registry tolerance
      OR coalesce(p_builder, '') ~* '(morris|shannon|hinckley)'                  -- the Morris rule
      OR EXISTS (SELECT 1 FROM ref.admission_exception e WHERE e.model = p_model) -- BJ's exceptions
      OR EXISTS (SELECT 1 FROM ref.builder_min_loa b                             -- builders with their own floor (Alerion, Spirit: 29 ft)
                  WHERE coalesce(p_builder, '') ~* b.pattern AND coalesce(p_length, 0) >= b.min_loa_ft - 0.5)
$$;
COMMENT ON FUNCTION ref.size_admitted IS '35 ft rule (0.5 ft registry tolerance) + Morris rule + BJ exceptions + builder floors (migrations 28, 44)';

INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', 'Spirit Yachts', 'migration:44'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'party' AND label = 'Spirit Yachts' AND merged_into IS NULL);
INSERT INTO ref.name_alias (kind, alias, canonical, status, note, added_on, confirmed_by, confirmed_on)
SELECT 'builder', a, ARRAY['Spirit Yachts'], 'confirmed', 'BJ Nov 30 (migration 44): admitted from 29 ft', current_date, 'BJ', current_date
  FROM unnest(ARRAY['Spirit Yachts', 'Spirit Yachts Ltd', 'Spirit Yacht']) a
 WHERE NOT EXISTS (SELECT 1 FROM ref.name_alias n WHERE n.kind = 'builder' AND n.alias = a);

-- groups the 35 ft rule had skipped automatically (decided_by 'rule:size', never BJ) that the new floors admit come back as new
UPDATE ref.design_cluster SET status = 'new', decided_by = NULL, decided_at = NULL
 WHERE status = 'skip' AND decided_by = 'rule:size' AND ref.size_admitted(builder, model_name, median_len);

-- 7. Dykstra Naval Architects (Gerard Dijkstra, Amsterdam): Dutch naval architects of large classic-style sailing yachts (BJ Nov 30)
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', 'Dykstra Naval Architects', 'migration:44'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'party' AND label = 'Dykstra Naval Architects' AND merged_into IS NULL);
INSERT INTO ref.name_alias (kind, alias, canonical, status, note, added_on, confirmed_by, confirmed_on)
SELECT 'designer', a, ARRAY['Dykstra Naval Architects'], 'confirmed', 'BJ Nov 30 (migration 44): Dutch naval architects', current_date, 'BJ', current_date
  FROM unnest(ARRAY['Dykstra Naval Architects', 'Dykstra', 'Dijkstra', 'Gerard Dijkstra', 'Gerard Dykstra', 'Dykstra & Partners', 'Gerard Dijkstra & Partners']) a
 WHERE NOT EXISTS (SELECT 1 FROM ref.name_alias n WHERE n.kind = 'designer' AND n.alias = a);
