-- The Nala Project: migration 43 — power boats join (BJ Nov 30 2026; widens decision 76 from classic power to high-end power).
-- 1. Engines become their own records: an engine has a maker, model, horsepower, fuel, year, serial and hours, and is
--    linked to its boat by `engine_of` with a valid period, so a repower ends one engine's link and starts another's.
-- 2. Power attributes on designs and boats: vessel type, power style, hull form, engine count, drive, speeds, range, generator.
-- 3. Builders: Grand Banks (Eastbay), Fleming, Hatteras, Viking, Bertram, Burger, Back Cove, Hunt, Palm Beach join
--    Hinckley (+ its Talaria power line), Lyman-Morse and Sabre (+ Sabreline) as tracked builders.
-- 4. The power exclusion list is retired (kept in ref.power_exclusion_retired for the record); the list stays editable.
-- Data-only parts are guarded and safe to repeat.

-- 1. Engines
ALTER TABLE core.entity DROP CONSTRAINT entity_entity_type_check;
ALTER TABLE core.entity ADD CONSTRAINT entity_entity_type_check CHECK (entity_type IN
  ('hull','design','party','listing','regatta','event','archive','media_asset','document','engine'));

ALTER TABLE core.relationship DROP CONSTRAINT relationship_rel_type_check;
ALTER TABLE core.relationship ADD CONSTRAINT relationship_rel_type_check CHECK (rel_type IN (
  'worked_at','apprenticed_under','principal_of','founded','partner_of','family_of','successor_of','acquired','renamed_to',
  'member_of','designed','derived_from','instance_of_design','built_by','hull_built_by','refit_by','listing_of','listed_by',
  'sold_through','archived_at','raced_in','same_as_candidate','hull_completed_by','restored_by','rebuilt_by','repaired_by',
  'repowered_by','re_rigged_by','maintained_by','stored_at','surveyed_by',
  'engine_of'));   -- new: engine -> hull, valid_period = when it was fitted until it was removed

-- 2. Attributes
INSERT INTO core.attribute_def (attribute, entity_types, datatype, unit, multi_valued, description) VALUES
  ('engine_make',     '{engine}',      'text',   NULL, false, 'Engine maker: Caterpillar, Cummins, Volvo Penta, Yanmar, MTU, MAN ...'),
  ('engine_model',    '{engine}',      'text',   NULL, false, 'Engine model, e.g. C18, QSM11, 6LY3'),
  ('engine_hp',       '{engine}',      'number', 'hp', false, 'Rated horsepower'),
  ('engine_fuel',     '{engine}',      'text',   NULL, false, 'diesel, gasoline, electric or hybrid'),
  ('engine_year',     '{engine}',      'number', NULL, false, 'Year the engine was built or fitted new (a repower year)'),
  ('engine_serial',   '{engine}',      'text',   NULL, false, 'Engine serial number'),
  ('engine_position', '{engine}',      'text',   NULL, false, 'single, port, starboard, center or wing'),
  ('vessel_type',     '{hull,design}', 'text',   NULL, false, 'sail, power or motorsailer'),
  ('power_style',     '{hull,design}', 'text',   NULL, false, 'express, trawler, motor yacht, sportfish, convertible, picnic, downeast, pilothouse'),
  ('hull_form',       '{hull,design}', 'text',   NULL, false, 'planing, semi-displacement or displacement'),
  ('engine_count',    '{hull,design}', 'number', NULL, false, 'Number of propulsion engines'),
  ('drive_type',      '{hull,design}', 'text',   NULL, false, 'shaft, pod, IPS, jet, sterndrive or outboard'),
  ('cruise_speed_kn', '{hull,design}', 'number', 'kn', false, 'Cruising speed'),
  ('max_speed_kn',    '{hull,design}', 'number', 'kn', false, 'Top speed'),
  ('range_nm',        '{hull,design}', 'number', 'nm', false, 'Range at cruising speed'),
  ('generator',       '{hull}',        'text',   NULL, false, 'Generator make, model and kW')
ON CONFLICT (attribute) DO NOTHING;
-- hours are read off an engine (and, for single-engine boats with no engine record yet, the hull as before)
UPDATE core.attribute_def SET entity_types = '{hull,engine}' WHERE attribute = 'engine_hours' AND NOT ('engine' = ANY (entity_types));

-- 3. Builders (party + confirmed spellings). Plain "Hunt" is not an alias: it would match Hunter, a banned brand.
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', b, 'migration:43' FROM unnest(ARRAY['Grand Banks','Fleming Yachts','Hatteras Yachts','Viking Yachts','Bertram Yachts',
       'Burger Boat Company','Back Cove Yachts','Hunt Yachts','Palm Beach Motor Yachts']) b
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'party' AND e.label = b AND e.merged_into IS NULL);

INSERT INTO ref.name_alias (kind, alias, canonical, status, note, added_on, confirmed_by, confirmed_on)
SELECT 'builder', a, ARRAY[c], 'confirmed', 'power builder (migration 43)', current_date, 'BJ', current_date
  FROM (VALUES ('Grand Banks','Grand Banks'), ('Grand Banks Yachts','Grand Banks'), ('Eastbay','Grand Banks'),
               ('Fleming','Fleming Yachts'), ('Fleming Yachts','Fleming Yachts'),
               ('Hatteras','Hatteras Yachts'), ('Hatteras Yachts','Hatteras Yachts'),
               ('Viking Yachts','Viking Yachts'), ('Viking Yacht','Viking Yachts'),
               ('Bertram','Bertram Yachts'), ('Bertram Yachts','Bertram Yachts'), ('Bertram Yacht','Bertram Yachts'),
               ('Burger Boat','Burger Boat Company'), ('Burger Boat Company','Burger Boat Company'),
               ('Back Cove','Back Cove Yachts'), ('Back Cove Yachts','Back Cove Yachts'),
               ('Hunt Yachts','Hunt Yachts'),
               ('Palm Beach Motor Yachts','Palm Beach Motor Yachts'), ('Palm Beach Motoryachts','Palm Beach Motor Yachts'),
               ('Talaria','Hinckley'), ('Sabreline','Sabre Yachts'), ('Sabre','Sabre Yachts')) v(a, c)
 WHERE NOT EXISTS (SELECT 1 FROM ref.name_alias n WHERE n.kind = 'builder' AND n.alias = v.a);

-- 4. Retire the power exclusion: keep the list for the record, empty the live one (every loader then admits power)
CREATE TABLE IF NOT EXISTS ref.power_exclusion_retired (LIKE ref.power_exclusion, retired_on date NOT NULL DEFAULT current_date,
                                                        retired_by text NOT NULL DEFAULT 'BJ');
INSERT INTO ref.power_exclusion_retired (name, kind, note, added_on, added_by, except_when)
SELECT name, kind, note, added_on, added_by, except_when FROM ref.power_exclusion p
 WHERE NOT EXISTS (SELECT 1 FROM ref.power_exclusion_retired r WHERE r.name = p.name);
DELETE FROM ref.power_exclusion;
COMMENT ON TABLE ref.power_exclusion_retired IS 'Power-boat exclusions retired Nov 30 2026 (migration 43: power boats join)';

-- design catalog groups BJ marked "power" are admitted like "sail" from now on (fleet, catalog); "skip" stays out
COMMENT ON COLUMN ref.design_cluster.status IS 'new | sail | power | skip: sail and power groups are both admitted (migration 43)';
