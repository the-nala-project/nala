-- Test migration 19 inside run_one.sh's transaction (rolled back).
\i migrations/20261126000019_uscg_vessels.sql
SELECT site, verdict FROM ref.site_policy WHERE site = 'https://www.dco.uscg.mil';
-- No person-name or address columns may exist
SELECT count(*) AS person_or_address_columns FROM information_schema.columns
 WHERE table_schema = 'bronze' AND table_name = 'uscg_vessel'
   AND (column_name ~ 'person|first|last|address|postal|zip|middle|suffix' OR column_name IN ('city','state'));
INSERT INTO bronze.uscg_snapshot (snapshot, file_name, sha256, rows_read, rows_kept) VALUES ('2026-11','test.txt','x',2,1);
INSERT INTO bronze.uscg_vessel (snapshot, vessel_id, official_number, vessel_name, build_year, builder, hailing_port, hailing_port_state, owner_org_name, endorsements)
VALUES ('2026-11','V1','123456','DEUX BELLES',1972,'HINCKLEY CO','WILMINGTON','DE','BELLES CHARTER LLC','Coastwise Unrestricted, Recreation');
SELECT vessel_name, official_number, hailing_port || ', ' || hailing_port_state AS port, owner_org_name, endorsements
  FROM bronze.uscg_vessel WHERE build_year = 1972 AND regexp_replace(upper(vessel_name),'[^A-Z0-9]','','g') = 'DEUXBELLES';
