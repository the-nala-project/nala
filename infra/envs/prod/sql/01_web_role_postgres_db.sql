-- SUPERSEDED 2026-11-29: use infra/envs/prod/db_logins.sh (creates OR repairs the label; safe to rerun).
-- Run ONCE in the `postgres` database, as BJ (Entra admin), through the tunnel. Done 2026-11-27. How:
--   infra/envs/prod/with_prod_db.sh bash -c 'psql "$(printf %s "$DATABASE_URL" | sed "s#/nala?#/postgres?#")" -f infra/envs/prod/sql/01_web_role_postgres_db.sql'
-- Creates the PostgreSQL login for the web app's managed identity (no password; it signs in with an Entra token).
SELECT * FROM pgaadauth_create_principal('id-web-nala-prod', false, false);
