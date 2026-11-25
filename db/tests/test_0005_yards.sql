\set ON_ERROR_STOP on
\pset footer off
BEGIN;
\i migrations/20261125000005_yard_roles.sql
-- Brooklin Boat Yard = builder + restorer + brokerage (the "both" body)
WITH e AS (INSERT INTO core.entity (entity_type,label) VALUES
  ('party','Brooklin Boat Yard'),('hull','ANNA (Brooklin S&S 56, 2007)'),('hull','Example classic (restored 2015)') RETURNING entity_id,label)
SELECT * INTO TEMP ids FROM e;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, asserted_by, asserted_kind, confidence)
SELECT id, a, v::jsonb, vp::daterange, 'curator:bernard','curator','single_source' FROM (VALUES
 ((SELECT entity_id FROM ids WHERE label='Brooklin Boat Yard'),'party_name','"Brooklin Boat Yard"','(,)'),
 ((SELECT entity_id FROM ids WHERE label='Brooklin Boat Yard'),'yard_capability','"build_wood"','[1960-01-01,)'),
 ((SELECT entity_id FROM ids WHERE label='Brooklin Boat Yard'),'yard_capability','"restoration_wood"','[1960-01-01,)'),
 ((SELECT entity_id FROM ids WHERE label='Brooklin Boat Yard'),'yard_capability','"brokerage"','(,)'),
 ((SELECT entity_id FROM ids WHERE label='Brooklin Boat Yard'),'yard_capability','"design_office"','[1960-01-01,2000-01-01)'),
 ((SELECT entity_id FROM ids WHERE label='Brooklin Boat Yard'),'wood_authority','true','(,)'),
 ((SELECT entity_id FROM ids WHERE label='ANNA (Brooklin S&S 56, 2007)'),'name','"ANNA"','(,)'),
 ((SELECT entity_id FROM ids WHERE label='Example classic (restored 2015)'),'name','"EXAMPLE"','(,)')
) t(id,a,v,vp);
UPDATE core.claim SET status='accepted', decided_by='curator:bernard', decided_at=now(), accepted_at=now();
INSERT INTO core.relationship (from_entity,to_entity,rel_type,valid_period,asserted_by,status,decided_by,decided_at)
SELECT (SELECT entity_id FROM ids WHERE label=f),(SELECT entity_id FROM ids WHERE label='Brooklin Boat Yard'),rt,vp::daterange,'test','accepted','curator:bernard',now()
FROM (VALUES ('ANNA (Brooklin S&S 56, 2007)','hull_built_by','[2005-01-01,2007-06-01)'),
             ('Example classic (restored 2015)','restored_by','[2014-10-01,2015-06-01)'),
             ('Example classic (restored 2015)','stored_at','[2016-10-01,)')) v(f,rt,vp);
\echo '-- yard profile (capabilities; design office ended 2000 so it is not current)'
SELECT name, capabilities, wood_authority, hulls_built, restorations, refits_repairs FROM gold.yard;
\echo '-- jobs by hull and period'
SELECT yard, job, hull, job_from, job_to FROM gold.yard_jobs ORDER BY job_from;
ROLLBACK;
\echo '== ROLLED BACK (migration 5 not applied)'
