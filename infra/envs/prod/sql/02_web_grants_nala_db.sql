-- Run in the `nala` database AFTER the migrations (the schemas must exist), and again after any migration adds
-- a schema. Least privilege: the public site reads core/ref/bronze/gold and writes only member.* rows.
--   infra/envs/prod/with_prod_db.sh sh -c 'psql "$DATABASE_URL" -f infra/envs/prod/sql/02_web_grants_nala_db.sql'
\set ON_ERROR_STOP on
GRANT CONNECT ON DATABASE nala TO "id-web-nala-prod";
GRANT USAGE ON SCHEMA core, ref, bronze, gold, member TO "id-web-nala-prod";
GRANT SELECT ON ALL TABLES IN SCHEMA core, ref, bronze, gold TO "id-web-nala-prod";
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA gold TO "id-web-nala-prod";
GRANT SELECT, INSERT, UPDATE ON ALL TABLES IN SCHEMA member TO "id-web-nala-prod";
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA member TO "id-web-nala-prod";
-- Tables and views later migrations add get the same rights automatically.
ALTER DEFAULT PRIVILEGES IN SCHEMA core, ref, bronze, gold GRANT SELECT ON TABLES TO "id-web-nala-prod";
ALTER DEFAULT PRIVILEGES IN SCHEMA gold GRANT EXECUTE ON FUNCTIONS TO "id-web-nala-prod";
ALTER DEFAULT PRIVILEGES IN SCHEMA member GRANT SELECT, INSERT, UPDATE ON TABLES TO "id-web-nala-prod";
ALTER DEFAULT PRIVILEGES IN SCHEMA member GRANT USAGE, SELECT ON SEQUENCES TO "id-web-nala-prod";
