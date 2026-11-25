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
