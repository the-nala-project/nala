-- Test migration 18 inside run_one.sh's transaction (rolled back): run it, then show results and prove the guard is back.
\i migrations/20261126000018_backfill_hinckley_tags.sql
SELECT count(*) FILTER (WHERE tag LIKE 'HYB-%') AS hinckley_tagged, count(*) FILTER (WHERE tag IS NULL) AS untagged FROM bronze.source;
SELECT url, tag FROM bronze.source WHERE tag LIKE 'HYB-%' ORDER BY url LIMIT 3;
SELECT tgenabled AS guard_enabled FROM pg_trigger WHERE tgname = 'source_no_update';
SAVEPOINT s;
DO $$ BEGIN
  BEGIN UPDATE bronze.source SET tag = 'X' WHERE source_id = (SELECT min(source_id) FROM bronze.source);
        RAISE EXCEPTION 'GUARD OFF';
  EXCEPTION WHEN others THEN RAISE NOTICE 'guard still blocks updates: %', SQLERRM; END;
END $$;
