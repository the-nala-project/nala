-- The Nala Project: migration 5 — yards: the "three-body problem" (builders / repair-restoration-refit yards / both)
-- Principle: a yard's role is defined per hull and per period by the RELATIONSHIP (what it did to which hull, when),
-- not by a fixed type on the yard. A yard is one party with capabilities that change over time.

-- 1. Job-type edges between a hull and a yard (plus storage and survey)
ALTER TABLE core.relationship DROP CONSTRAINT relationship_rel_type_check;
ALTER TABLE core.relationship ADD CONSTRAINT relationship_rel_type_check CHECK (rel_type IN (
  'worked_at','apprenticed_under','principal_of','founded','partner_of','family_of',
  'successor_of','acquired','renamed_to','member_of',
  'designed','derived_from','instance_of_design','built_by','hull_built_by','refit_by',
  'listing_of','listed_by','sold_through','archived_at','raced_in','same_as_candidate',
  -- new in migration 5:
  'hull_completed_by',   -- hull molded at one yard, finished at another (Little Harbor: Taiwan hull, US finish)
  'restored_by',         -- major restoration (decision 28 restoration ladder)
  'rebuilt_by',          -- rebuild (>50% structure new)
  'repaired_by',         -- incident / damage repair
  'repowered_by',        -- engine replacement
  're_rigged_by',        -- spars/rigging replaced
  'maintained_by',       -- routine service relationship (seasonal)
  'stored_at',           -- winter / indoor storage
  'surveyed_by'          -- surveyor (wood authority evidence, decision 28)
));

-- 2. Yard capabilities and facilities (multi-valued where a yard does several things; dated by valid_period)
INSERT INTO core.attribute_def (attribute, entity_types, datatype, unit, multi_valued, description) VALUES
  ('yard_capability',  '{party}', 'text',   NULL,   true,  'build_composite | build_wood | build_metal | restoration_wood | restoration_composite | refit | repair | repower | rigging | paint_varnish | storage_indoor | storage_outdoor | brokerage | design_office'),
  ('yard_material',    '{party}', 'text',   NULL,   true,  'Materials the yard works in: frp | wood_cold_molded | wood_plank | aluminum | steel'),
  ('max_loa_ft',       '{party}', 'number', 'ft',   false, 'Largest hull the yard can haul/build'),
  ('travel_lift_tons', '{party}', 'number', 't',    false, 'Travel-lift capacity'),
  ('covered_sheds',    '{party}', 'boolean',NULL,   false, 'Has covered/heated sheds for restoration and storage'),
  ('wood_authority',   '{party}', 'boolean',NULL,   false, 'Counts as a recognized wood authority for condition grades (decision 28); Bernard sets this')
ON CONFLICT (attribute) DO NOTHING;

-- 3. Read model: every job a yard has done, by hull and period
CREATE VIEW gold.yard_jobs AS
SELECT p.entity_id AS yard_id, p.name AS yard, r.rel_type AS job, h.name AS hull, h.label AS hull_label,
       lower(r.valid_period) AS job_from, upper(r.valid_period) AS job_to, r.role, r.confidence
  FROM core.relationship r                       -- full job HISTORY: accepted + still believed, any valid period
  JOIN gold.party p ON p.entity_id = r.to_entity
  JOIN gold.hull  h ON h.entity_id = r.from_entity
 WHERE r.status = 'accepted' AND r.recorded_to IS NULL
   AND r.rel_type IN ('hull_built_by','hull_completed_by','refit_by','restored_by','rebuilt_by','repaired_by',
                      'repowered_by','re_rigged_by','maintained_by','stored_at','surveyed_by');

-- A yard profile: capabilities now + counts of each job type it has done
CREATE VIEW gold.yard AS
SELECT p.entity_id, p.name, p.location, p.status,
       (SELECT string_agg(DISTINCT c.value_text, ', ') FROM gold.claim_current c
         WHERE c.entity_id = p.entity_id AND c.attribute = 'yard_capability') AS capabilities,
       (SELECT string_agg(DISTINCT c.value_text, ', ') FROM gold.claim_current c
         WHERE c.entity_id = p.entity_id AND c.attribute = 'yard_material')   AS materials,
       (SELECT bool_or((c.value #>> '{}')::boolean) FROM gold.claim_current c
         WHERE c.entity_id = p.entity_id AND c.attribute = 'wood_authority')  AS wood_authority,
       (SELECT count(*) FROM gold.yard_jobs j WHERE j.yard_id = p.entity_id AND j.job IN ('hull_built_by','hull_completed_by')) AS hulls_built,
       (SELECT count(*) FROM gold.yard_jobs j WHERE j.yard_id = p.entity_id AND j.job IN ('restored_by','rebuilt_by'))           AS restorations,
       (SELECT count(*) FROM gold.yard_jobs j WHERE j.yard_id = p.entity_id AND j.job IN ('refit_by','repaired_by','repowered_by','re_rigged_by')) AS refits_repairs
  FROM gold.party p
 WHERE EXISTS (SELECT 1 FROM gold.claim_current c WHERE c.entity_id = p.entity_id AND c.attribute IN ('yard_capability'))
    OR EXISTS (SELECT 1 FROM core.relationship r WHERE r.to_entity = p.entity_id AND r.status = 'accepted' AND r.recorded_to IS NULL
                AND r.rel_type IN ('hull_built_by','hull_completed_by','refit_by','restored_by','rebuilt_by','repaired_by','repowered_by','re_rigged_by','maintained_by','stored_at'));

-- ---------------------------------------------------------------------------
-- 4. Storage and preventive maintenance (Bernard: "storage yard is a big deal")
--    The best yards have climate-controlled barns and expert techs doing the PM that makes a 40-year-old boat worth considering.
--    Storage is recorded per hull per season as a 'stored_at' relationship whose ROLE is the storage type;
--    the yard's PM program is a 'maintained_by' relationship with role 'pm_program'.
-- ---------------------------------------------------------------------------
CREATE TABLE ref.storage_type (
    storage_type  text PRIMARY KEY,
    care_weight   numeric NOT NULL,   -- 1.0 = best care
    description   text
);
INSERT INTO ref.storage_type VALUES
  ('indoor_climate_controlled', 1.00, 'Climate-controlled (temperature + humidity) barn'),
  ('indoor_heated',             0.85, 'Heated indoor shed'),
  ('indoor_unheated',           0.65, 'Unheated indoor shed / barn'),
  ('covered_outdoor',           0.40, 'Outdoor under a frame cover / roof'),
  ('shrink_wrapped_outdoor',    0.30, 'Outdoor, shrink-wrapped'),
  ('uncovered_outdoor',         0.10, 'Outdoor, uncovered'),
  ('in_water',                  0.20, 'Kept in the water over winter');

INSERT INTO core.attribute_def (attribute, entity_types, datatype, unit, multi_valued, description) VALUES
  ('storage_type_offered',      '{party}', 'text',    NULL,    true,  'Storage the yard offers (ref.storage_type)'),
  ('indoor_capacity_boats',     '{party}', 'number',  'boats', false, 'Indoor storage capacity'),
  ('pm_program',                '{party}', 'boolean', NULL,    false, 'Yard runs a documented preventive-maintenance program'),
  ('certified_techs',           '{party}', 'number',  NULL,    false, 'ABYC-certified (or equivalent) technicians on staff'),
  ('service_specialty',         '{party}', 'text',    NULL,    true,  'e.g. Hinckley factory service, wooden boats, rigging, systems')
ON CONFLICT (attribute) DO NOTHING;

-- Storage roles must be a known storage type
CREATE FUNCTION core.check_storage_role() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.rel_type = 'stored_at' AND NOT EXISTS (SELECT 1 FROM ref.storage_type s WHERE s.storage_type = NEW.role) THEN
    RAISE EXCEPTION 'stored_at needs role = a ref.storage_type (got %)', NEW.role;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER rel_storage_role BEFORE INSERT ON core.relationship
  FOR EACH ROW EXECUTE FUNCTION core.check_storage_role();

-- Care history: last 10 years of storage and PM per hull, plus a 0-100 care score
CREATE VIEW gold.hull_care AS
WITH yrs AS (
  SELECT h.entity_id, h.name, generate_series(extract(year FROM current_date)::int - 9,
                                              extract(year FROM current_date)::int) AS yr
    FROM gold.hull h
),
season AS (   -- storage type in effect for the winter starting in that year (Nov 1)
  SELECT y.entity_id, y.yr, r.role AS storage_type, st.care_weight, p.name AS yard,
         EXISTS (SELECT 1 FROM core.relationship m
                  WHERE m.from_entity = y.entity_id AND m.to_entity = r.to_entity AND m.rel_type = 'maintained_by'
                    AND m.status = 'accepted' AND m.recorded_to IS NULL
                    AND m.valid_period @> make_date(y.yr, 11, 1)) AS pm_by_same_yard
    FROM yrs y
    JOIN core.relationship r ON r.from_entity = y.entity_id AND r.rel_type = 'stored_at'
                            AND r.status = 'accepted' AND r.recorded_to IS NULL
                            AND r.valid_period @> make_date(y.yr, 11, 1)
    JOIN ref.storage_type st ON st.storage_type = r.role
    LEFT JOIN gold.party p ON p.entity_id = r.to_entity
)
SELECT h.entity_id, h.name,
       count(s.yr)                                                   AS winters_documented,      -- of the last 10
       count(s.yr) FILTER (WHERE s.storage_type LIKE 'indoor%')      AS winters_indoor,
       count(s.yr) FILTER (WHERE s.storage_type = 'indoor_climate_controlled') AS winters_climate_controlled,
       count(s.yr) FILTER (WHERE s.pm_by_same_yard)                  AS winters_with_pm,
       (SELECT s2.yard FROM season s2 WHERE s2.entity_id = h.entity_id ORDER BY s2.yr DESC LIMIT 1) AS latest_yard,
       -- care score: storage quality (70%) + PM coverage (30%), over 10 winters; undocumented winters score 0
       round(100 * (0.7 * COALESCE(sum(s.care_weight), 0) / 10
                  + 0.3 * count(s.yr) FILTER (WHERE s.pm_by_same_yard) / 10.0))  AS care_score
  FROM gold.hull h
  LEFT JOIN season s ON s.entity_id = h.entity_id
 GROUP BY h.entity_id, h.name;
