-- The curators web app's own login (nala_curator): reads everything the console shows, records decisions; no deletes except
-- the power-exclusion list. Rerunnable; -v pw=<CURATOR_DB_PASSWORD>. Run by curators.sh.
SELECT set_config('nala.pw', :'pw', false);
DO $$ BEGIN
  IF length(current_setting('nala.pw')) < 30 THEN RAISE EXCEPTION 'refusing a short curator password'; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'nala_curator') THEN
    EXECUTE format('CREATE ROLE nala_curator LOGIN PASSWORD %L', current_setting('nala.pw'));
  ELSE EXECUTE format('ALTER ROLE nala_curator LOGIN PASSWORD %L', current_setting('nala.pw')); END IF;
END $$;
SELECT set_config('nala.pw', '', false);
GRANT USAGE ON SCHEMA core, ref, bronze, gold, member TO nala_curator;
GRANT SELECT ON ALL TABLES IN SCHEMA core, ref, bronze, gold, member TO nala_curator;
GRANT INSERT, UPDATE ON ALL TABLES IN SCHEMA core, ref TO nala_curator;
GRANT INSERT, UPDATE ON bronze.image TO nala_curator;
GRANT INSERT ON bronze.image_file TO nala_curator;   -- Pictures tab (pictures.rs)
GRANT INSERT ON bronze.source TO nala_curator;   -- the source of a hand entry (entry.rs)
GRANT DELETE ON ref.power_exclusion TO nala_curator;
GRANT UPDATE ON ALL TABLES IN SCHEMA member TO nala_curator;   -- journal notes and inquiries: decided, never deleted
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA core, ref, bronze TO nala_curator;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA core, ref, gold, member TO nala_curator;
ALTER DEFAULT PRIVILEGES IN SCHEMA core, ref GRANT SELECT, INSERT, UPDATE ON TABLES TO nala_curator;
ALTER DEFAULT PRIVILEGES IN SCHEMA bronze, gold, member GRANT SELECT ON TABLES TO nala_curator;
ALTER DEFAULT PRIVILEGES IN SCHEMA core, ref, bronze GRANT USAGE, SELECT ON SEQUENCES TO nala_curator;
ALTER DEFAULT PRIVILEGES IN SCHEMA core, ref, gold, member GRANT EXECUTE ON FUNCTIONS TO nala_curator;
