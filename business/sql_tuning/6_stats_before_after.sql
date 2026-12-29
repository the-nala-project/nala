-- STATS DEMO: run queries 1-4 with NO optimizer statistics, then ANALYZE, then run them again.
-- psql script (uses \timing, \echo, \i). Run from the nala-project folder:
--   psql "host=prod-dem-db.postgres.database.azure.com user=dbasmin dbname=demo sslmode=require" -f business/sql_tuning/6_stats_before_after.sql
--
-- Azure's admin is not a superuser, so pg_statistic cannot be deleted directly (PG 16 has no pg_clear_relation_stats).
-- Instead each table is rebuilt as a new table (same rows, same indexes) with autovacuum off:
-- a new table has no column statistics, just as Oracle after DBMS_STATS.DELETE_TABLE_STATS.

\set ON_ERROR_STOP on
\pset pager off
\set q1 `cat business/sql_tuning/1_good_sailing_year.sql`
\set q2 `cat business/sql_tuning/2_good_hulls_by_port.sql`
\set q3 `cat business/sql_tuning/3_poor_sailing_year.sql`
\set q4 `cat business/sql_tuning/4_poor_hulls_by_port.sql`
SET statement_timeout = '15min';          -- the poor queries are slow on purpose; stop runaways

\echo
\echo '==================== STEP 1: DELETE STATISTICS (rebuild the 4 tables, autovacuum off) ===================='
\timing on
BEGIN;
CREATE TABLE bronze.ais_position_x (LIKE bronze.ais_position INCLUDING ALL) WITH (autovacuum_enabled = false);
INSERT INTO bronze.ais_position_x SELECT * FROM bronze.ais_position;
DROP TABLE bronze.ais_position;  ALTER TABLE bronze.ais_position_x RENAME TO ais_position;

CREATE TABLE bronze.ais_vessel_x (LIKE bronze.ais_vessel INCLUDING ALL) WITH (autovacuum_enabled = false);
INSERT INTO bronze.ais_vessel_x SELECT * FROM bronze.ais_vessel;
DROP TABLE bronze.ais_vessel;    ALTER TABLE bronze.ais_vessel_x RENAME TO ais_vessel;

CREATE TABLE core.entity_x (LIKE core.entity INCLUDING ALL) WITH (autovacuum_enabled = false);
INSERT INTO core.entity_x SELECT * FROM core.entity;
DROP TABLE core.entity;          ALTER TABLE core.entity_x RENAME TO entity;

CREATE TABLE core.claim_x (LIKE core.claim INCLUDING ALL) WITH (autovacuum_enabled = false);
INSERT INTO core.claim_x SELECT * FROM core.claim;
DROP TABLE core.claim;           ALTER TABLE core.claim_x RENAME TO claim;
COMMIT;
\timing off

\echo 'Column statistics now (pg_stats rows per table, expect none):'
SELECT t.schemaname || '.' || t.relname AS table_name, t.n_live_tup, t.last_analyze, t.last_autoanalyze,
       (SELECT count(*) FROM pg_stats s WHERE s.schemaname = t.schemaname AND s.tablename = t.relname) AS column_stats
FROM pg_stat_user_tables t WHERE t.schemaname IN ('bronze','core') ORDER BY 1;

\echo
\echo '==================== STEP 2: NO STATISTICS - run each query, elapsed time ===================='
\timing on
\echo '--- 1 GOOD sailing year';   
:q1
\echo '--- 2 GOOD hulls by port';   
:q2
\echo '--- 3 POOR sailing year';    
:q3
\echo '--- 4 POOR hulls by port';   
:q4
\timing off

\echo
\echo '==================== STEP 3: NO STATISTICS - plans (EXPLAIN ANALYZE: estimated vs actual rows) ===================='
\echo '--- 1 GOOD';  EXPLAIN (ANALYZE, BUFFERS) 
:q1
\echo '--- 2 GOOD';  EXPLAIN (ANALYZE, BUFFERS) 
:q2
\echo '--- 3 POOR';  EXPLAIN (ANALYZE, BUFFERS) 
:q3
\echo '--- 4 POOR';  EXPLAIN (ANALYZE, BUFFERS) 
:q4

\echo
\echo '==================== STEP 4: GATHER STATISTICS (ANALYZE, like DBMS_STATS.GATHER_TABLE_STATS) ===================='
\timing on
ANALYZE VERBOSE bronze.ais_position;
ANALYZE VERBOSE bronze.ais_vessel;
ANALYZE VERBOSE core.entity;
ANALYZE VERBOSE core.claim;
\timing off
ALTER TABLE bronze.ais_position RESET (autovacuum_enabled);
ALTER TABLE bronze.ais_vessel   RESET (autovacuum_enabled);
ALTER TABLE core.entity         RESET (autovacuum_enabled);
ALTER TABLE core.claim          RESET (autovacuum_enabled);

\echo 'Column statistics now:'
SELECT t.schemaname || '.' || t.relname AS table_name, t.n_live_tup, t.last_analyze,
       (SELECT count(*) FROM pg_stats s WHERE s.schemaname = t.schemaname AND s.tablename = t.relname) AS column_stats
FROM pg_stat_user_tables t WHERE t.schemaname IN ('bronze','core') ORDER BY 1;

\echo
\echo '==================== STEP 5: WITH STATISTICS - run each query, elapsed time ===================='
\timing on
\echo '--- 1 GOOD sailing year';   
:q1
\echo '--- 2 GOOD hulls by port';   
:q2
\echo '--- 3 POOR sailing year';    
:q3
\echo '--- 4 POOR hulls by port';   
:q4
\timing off

\echo
\echo '==================== STEP 6: WITH STATISTICS - plans ===================='
\echo '--- 1 GOOD';  EXPLAIN (ANALYZE, BUFFERS) 
:q1
\echo '--- 2 GOOD';  EXPLAIN (ANALYZE, BUFFERS) 
:q2
\echo '--- 3 POOR';  EXPLAIN (ANALYZE, BUFFERS) 
:q3
\echo '--- 4 POOR';  EXPLAIN (ANALYZE, BUFFERS) 
:q4
\echo
\echo 'DONE. Compare STEP 2 vs STEP 5 times, and the rows= estimates vs actual rows in STEP 3 vs STEP 6.'
