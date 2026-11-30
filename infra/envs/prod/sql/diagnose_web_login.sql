-- Why does id-web-nala-prod get "password authentication failed"? Run in the `postgres` database as BJ (Entra admin):
--   infra/envs/prod/jump.sh up
--   infra/envs/prod/with_prod_db.sh bash -c 'psql "$(printf %s "$DATABASE_URL" | sed "s#/nala?#/postgres?#")" -f infra/envs/prod/sql/diagnose_web_login.sql'
-- Compare the oid= in the label with:  az identity show -g rg-nala-prod -n id-web-nala-prod --query principalId -o tsv
\echo '--- 1. Does the role exist, and which Entra object id is it bound to? (no row = role missing)'
SELECT r.rolname, r.rolcanlogin, l.label
FROM pg_roles r LEFT JOIN pg_shseclabel l ON l.objoid = r.oid AND l.provider = 'pgaadauth'
WHERE r.rolname IN ('id-web-nala-prod', 'id-backup-nala-prod');
\echo '--- 2. All Entra principals the server knows'
SELECT * FROM pgaadauth_list_principals(false);
