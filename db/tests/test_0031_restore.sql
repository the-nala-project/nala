-- Test migration 31 (rolled back)
\i migrations/20261127000031_catalog_restore_strict_size.sql
\pset footer off
SELECT status, count(*) FROM ref.design_cluster GROUP BY 1 ORDER BY 1;
SELECT builder||' '||length_ft||CASE WHEN year_min>0 THEN ' ('||year_min||'+)' ELSE '' END AS still_power FROM ref.design_cluster WHERE status='power' ORDER BY 1;
SELECT builder||' '||length_ft AS skipped FROM ref.design_cluster WHERE status='skip' ORDER BY 1;
SELECT c.note AS not_admitted_model, count(*) FROM core.claim c WHERE c.attribute='admission_status' AND c.asserted_by='rule:catalog-excluded' GROUP BY 1 ORDER BY 2 DESC;
