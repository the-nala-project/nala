\set ON_ERROR_STOP on
\pset footer off
BEGIN;
\i migrations/20261125000005_yard_roles.sql
WITH e AS (INSERT INTO core.entity (entity_type,label) VALUES
  ('party','Brooklin Boat Yard'),('party','Hinckley Yacht Services (Southwest Harbor)'),('party','Field storage (example)'),
  ('hull','ANNA (Brooklin S&S 56, 2007)'),('hull','B-40 cared for'),('hull','B-40 neglected') RETURNING entity_id,label)
SELECT * INTO TEMP ids FROM e;
CREATE TEMP VIEW i AS SELECT label, entity_id FROM ids;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, asserted_by, asserted_kind, confidence)
SELECT (SELECT entity_id FROM i WHERE label=l), a, v::jsonb, vp::daterange, 'curator:bernard','curator','single_source' FROM (VALUES
 ('Brooklin Boat Yard','party_name','"Brooklin Boat Yard"','(,)'),
 ('Brooklin Boat Yard','yard_capability','"build_wood"','[1960-01-01,)'),
 ('Brooklin Boat Yard','yard_capability','"restoration_wood"','[1960-01-01,)'),
 ('Brooklin Boat Yard','yard_capability','"brokerage"','(,)'),
 ('Brooklin Boat Yard','yard_capability','"design_office"','[1960-01-01,2000-01-01)'),
 ('Brooklin Boat Yard','wood_authority','true','(,)'),
 ('Hinckley Yacht Services (Southwest Harbor)','party_name','"Hinckley Yacht Services, Southwest Harbor"','(,)'),
 ('Hinckley Yacht Services (Southwest Harbor)','storage_type_offered','"indoor_climate_controlled"','(,)'),
 ('Hinckley Yacht Services (Southwest Harbor)','pm_program','true','(,)'),
 ('Field storage (example)','party_name','"Field storage (example)"','(,)'),
 ('ANNA (Brooklin S&S 56, 2007)','name','"ANNA"','(,)'),
 ('B-40 cared for','name','"CARED-FOR B-40"','(,)'),
 ('B-40 neglected','name','"NEGLECTED B-40"','(,)')
) t(l,a,v,vp);
UPDATE core.claim SET status='accepted', decided_by='curator:bernard', decided_at=now(), accepted_at=now();
INSERT INTO core.relationship (from_entity,to_entity,rel_type,role,valid_period,asserted_by,status,decided_by,decided_at)
SELECT (SELECT entity_id FROM i WHERE label=f),(SELECT entity_id FROM i WHERE label=t),rt,rl,vp::daterange,'test','accepted','curator:bernard',now()
FROM (VALUES
 ('ANNA (Brooklin S&S 56, 2007)','Brooklin Boat Yard','hull_built_by',NULL,'[2005-01-01,2007-06-01)'),
 ('B-40 cared for','Hinckley Yacht Services (Southwest Harbor)','stored_at','indoor_climate_controlled','[2012-10-01,)'),
 ('B-40 cared for','Hinckley Yacht Services (Southwest Harbor)','maintained_by','pm_program','[2012-10-01,)'),
 ('B-40 neglected','Field storage (example)','stored_at','shrink_wrapped_outdoor','[2018-10-01,)')) v(f,t,rt,rl,vp);
\echo '-- yard profile'
SELECT name, capabilities, wood_authority, hulls_built, restorations FROM gold.yard ORDER BY name;
\echo '-- care history (last 10 winters)'
SELECT name, winters_documented, winters_indoor, winters_climate_controlled, winters_with_pm, latest_yard, care_score
  FROM gold.hull_care ORDER BY care_score DESC;
\echo '-- guard: storage role must be a known storage type'
DO $$ BEGIN
  INSERT INTO core.relationship (from_entity,to_entity,rel_type,role) SELECT (SELECT entity_id FROM ids WHERE label='B-40 neglected'),(SELECT entity_id FROM ids WHERE label='Field storage (example)'),'stored_at','garage';
  RAISE NOTICE 'FAIL';
EXCEPTION WHEN raise_exception THEN RAISE NOTICE 'PASS: unknown storage type refused'; END $$;
ROLLBACK;
\echo '== ROLLED BACK (migration 5 not applied)'
