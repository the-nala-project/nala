-- Run inside BEGIN ... ROLLBACK (db/tests/run_one.sh). Checks migration 10.
\i migrations/20261126000010_name_alias.sql
\echo '-- lookups (case-insensitive):'
SELECT alias, canonical, status FROM ref.name_alias WHERE kind='designer' AND alias IN ('c.w. paine','MCCURDY AND RHODES','tripp');
\echo '-- confirming without a name must fail:'
DO $$ BEGIN
  UPDATE ref.name_alias SET status='confirmed' WHERE alias='Chuck Paine';
  RAISE EXCEPTION 'guard missing';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'PASS: confirm needs confirmed_by';
END $$;
SELECT count(*) AS rows FROM ref.name_alias;
