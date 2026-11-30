-- The scheduled scraper's own login (nala_loader): loads broker pages into bronze/core and proposes facts; never touches
-- member data. Rerunnable. Its password comes ONLY from .env.live's LOADER_PASSWORD (psql -v pw=...); roles are
-- server-wide, so a wrong value would lock the scraper out of every database on the server. Run by up.sh.
SELECT set_config('nala.pw', :'pw', false);
DO $$ BEGIN
  IF length(current_setting('nala.pw')) < 30 THEN RAISE EXCEPTION 'refusing a short loader password: use LOADER_PASSWORD from .env.live'; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'nala_loader') THEN
    EXECUTE format('CREATE ROLE nala_loader LOGIN PASSWORD %L', current_setting('nala.pw'));
  ELSE
    EXECUTE format('ALTER ROLE nala_loader LOGIN PASSWORD %L', current_setting('nala.pw'));
  END IF;
END $$;
SELECT set_config('nala.pw', '', false);
GRANT CONNECT ON DATABASE nala TO nala_loader;
GRANT USAGE ON SCHEMA core, ref, bronze, gold TO nala_loader;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA core, ref, bronze TO nala_loader;
GRANT SELECT ON ALL TABLES IN SCHEMA gold TO nala_loader;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA core, ref, bronze TO nala_loader;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA core, ref, gold TO nala_loader;
ALTER DEFAULT PRIVILEGES IN SCHEMA core, ref, bronze GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO nala_loader;
ALTER DEFAULT PRIVILEGES IN SCHEMA core, ref, bronze GRANT USAGE, SELECT ON SEQUENCES TO nala_loader;
ALTER DEFAULT PRIVILEGES IN SCHEMA gold GRANT SELECT ON TABLES TO nala_loader;
