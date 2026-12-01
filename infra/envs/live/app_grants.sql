-- The web app's own login (nala_web): reads the boat data, writes only member.* (sales, members). Rerunnable.
-- up.sh runs it in the nala database after the data load, with -v pw=<DB_APP_PASSWORD>.
SELECT set_config('nala.pw', :'pw', false);
DO $$ BEGIN
  IF length(current_setting('nala.pw')) < 30 THEN RAISE EXCEPTION 'refusing a short web password: use DB_APP_PASSWORD from .env.live'; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'nala_web') THEN
    EXECUTE format('CREATE ROLE nala_web LOGIN PASSWORD %L', current_setting('nala.pw'));
  ELSE
    EXECUTE format('ALTER ROLE nala_web LOGIN PASSWORD %L', current_setting('nala.pw'));
  END IF;
END $$;
GRANT CONNECT ON DATABASE nala TO nala_web;
GRANT USAGE ON SCHEMA core, ref, bronze, gold, member TO nala_web;
GRANT SELECT ON ALL TABLES IN SCHEMA core, ref, bronze, gold TO nala_web;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA core, gold, member TO nala_web;
GRANT SELECT, INSERT, UPDATE ON ALL TABLES IN SCHEMA member TO nala_web;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA member TO nala_web;
GRANT INSERT ON bronze.image, bronze.image_file TO nala_web;   -- member photo uploads (proposed; BJ approves)
ALTER DEFAULT PRIVILEGES IN SCHEMA core, ref, bronze, gold GRANT SELECT ON TABLES TO nala_web;
ALTER DEFAULT PRIVILEGES IN SCHEMA core, gold, member GRANT EXECUTE ON FUNCTIONS TO nala_web;
ALTER DEFAULT PRIVILEGES IN SCHEMA member GRANT SELECT, INSERT, UPDATE ON TABLES TO nala_web;
ALTER DEFAULT PRIVILEGES IN SCHEMA member GRANT USAGE, SELECT ON SEQUENCES TO nala_web;
