-- Create, or repair, the PostgreSQL login of one managed identity. Safe to rerun. Run in the `postgres` database.
-- Called by infra/envs/prod/db_logins.sh (which looks up the identity's principalId with az), e.g.:
--   psql "<postgres db url>" -v role=id-web-nala-prod -v oid=<principalId> -f infra/envs/prod/sql/00_entra_login.sql
-- Why: on 2026-11-29 the DB was recreated and the roles came back WITHOUT their pgaadauth security label, so Postgres
-- rejected the identities' Entra tokens and the site crash-looped. A role that exists is now re-labelled, not skipped.
SELECT set_config('nala.role', :'role', false) AS role, set_config('nala.oid', :'oid', false) AS oid;
DO $$
DECLARE
  r text := current_setting('nala.role');
  o text := current_setting('nala.oid');
BEGIN
  IF o !~ '^[0-9a-fA-F-]{36}$' THEN
    RAISE EXCEPTION 'oid "%" is not an Entra object id', o;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN
    PERFORM pgaadauth_create_principal_with_oid(r, o, 'service', false, false);
    RAISE NOTICE 'created login % (oid %)', r, o;
  ELSE
    EXECUTE format('SECURITY LABEL FOR "pgaadauth" ON ROLE %I IS %L', r, 'aadauth,oid=' || o || ',type=service');
    RAISE NOTICE 'login % exists: label set to oid %', r, o;
  END IF;
END $$;
