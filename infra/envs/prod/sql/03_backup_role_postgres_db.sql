-- SUPERSEDED 2026-11-29: use infra/envs/prod/db_logins.sh (creates OR repairs the label; safe to rerun).
-- Run ONCE in the `postgres` database, as BJ, through the tunnel (BJ's OK). The weekly dump job's login:
-- it can read every table (pg_read_all_data) and change nothing.
SELECT * FROM pgaadauth_create_principal('id-backup-nala-prod', false, false);
GRANT pg_read_all_data TO "id-backup-nala-prod";
