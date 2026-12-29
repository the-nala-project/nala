-- INSTALLS the stats demo on the server, so pgAdmin only needs one typed line. Run once from Terminal:
--   /opt/homebrew/opt/postgresql@16/bin/psql "host=prod-dem-db.postgres.database.azure.com user=dbasmin dbname=demo sslmode=require" -f business/sql_tuning/6_install_stats_demo.sql
-- Then in pgAdmin's Query Tool on database demo, type and run (F5); output is in the MESSAGES tab:
--   SELECT stats_demo();      all steps 1-6
--   SELECT stats_demo(1);     one step only: 1 delete stats, 2 times, 3 plans, 4 ANALYZE, 5 times, 6 plans
-- To show the code in pgAdmin: demo > Schemas > public > Functions > stats_demo(...) > SQL tab.
-- Safe to run again and again: step 1 always rebuilds the tables with no statistics.

-- helper: runs a query, prints its elapsed time; with explain = true also prints its EXPLAIN (ANALYZE, BUFFERS) plan
CREATE OR REPLACE FUNCTION public.demo_time(label text, q text, explain boolean) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE t0 timestamptz; line text;
BEGIN
  IF explain THEN
    RAISE NOTICE '----- % : EXPLAIN (ANALYZE, BUFFERS)', label;
    FOR line IN EXECUTE 'EXPLAIN (ANALYZE, BUFFERS) ' || q LOOP RAISE NOTICE '%', line; END LOOP;
  ELSE
    t0 := clock_timestamp();
    EXECUTE q;
    RAISE NOTICE '%  elapsed %', rpad(label, 8), clock_timestamp() - t0;
  END IF;
END $f$;

-- helper: column statistics per table (0 = no stats)
CREATE OR REPLACE FUNCTION public.demo_stats(heading text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE r record;
BEGIN
  RAISE NOTICE '%', heading;
  FOR r IN SELECT t.schemaname || '.' || t.relname AS tab, t.n_live_tup, t.last_analyze,
                  (SELECT count(*) FROM pg_stats s WHERE s.schemaname = t.schemaname AND s.tablename = t.relname) AS col_stats
           FROM pg_stat_user_tables t WHERE t.schemaname IN ('bronze','core') ORDER BY 1 LOOP
    RAISE NOTICE '  %  rows %  column stats %  last analyze %', rpad(r.tab, 20), r.n_live_tup, r.col_stats, coalesce(r.last_analyze::text, 'never');
  END LOOP;
END $f$;


CREATE OR REPLACE FUNCTION public.stats_demo(step int DEFAULT 0) RETURNS text LANGUAGE plpgsql AS $demo$
DECLARE t text;
BEGIN
  IF step IN (0, 1) THEN
    -- STEP 1: DELETE STATISTICS. Azure's admin cannot delete pg_statistic, so each table is rebuilt as a new table
    -- (same rows, same indexes) with autovacuum off: a new table has no column statistics (like DBMS_STATS.DELETE_TABLE_STATS).
    FOREACH t IN ARRAY ARRAY['bronze.ais_position','bronze.ais_vessel','core.entity','core.claim'] LOOP
      EXECUTE format('CREATE TABLE %s_x (LIKE %s INCLUDING ALL) WITH (autovacuum_enabled = false)', t, t);
      EXECUTE format('INSERT INTO %s_x SELECT * FROM %s', t, t);
      EXECUTE format('DROP TABLE %s', t);
      EXECUTE format('ALTER TABLE %s_x RENAME TO %s', t, split_part(t, '.', 2));
    END LOOP;
    PERFORM demo_stats('===== STEP 1: DELETE STATISTICS done (4 tables rebuilt). Statistics now (expect column stats 0):');
  END IF;
  IF step IN (0, 2) THEN
    RAISE NOTICE '===== STEP 2: NO STATISTICS, elapsed time';
    PERFORM demo_time('1 GOOD', $q1$
-- GOOD 1: the 10 sailing vessels of 18 to 18.4 m seen on the most days, with their latest position
SELECT v.mmsi, v.vessel_name, v.length_m, p.days, p.fixes, l.last_at, l.last_lat, l.last_lon
FROM bronze.ais_vessel v
JOIN LATERAL (SELECT count(*) AS days, sum(fixes) AS fixes
              FROM bronze.ais_position WHERE mmsi = v.mmsi) p ON true          -- primary key (mmsi, day)
JOIN LATERAL (SELECT last_at, last_lat, last_lon
              FROM bronze.ais_position WHERE mmsi = v.mmsi ORDER BY day DESC LIMIT 1) l ON true
WHERE v.vessel_type = 36 AND v.length_m BETWEEN 18 AND 18.4
ORDER BY p.days DESC, v.mmsi
LIMIT 10
$q1$, false);
    PERFORM demo_time('2 GOOD', $q2$
-- GOOD 2: 10 hulls with home port Newport: name, year, port, HIN (one attribute per claim row, read by index, only for the hulls kept)
WITH ports AS (
  SELECT c.entity_id, c.value_text AS home_port
  FROM core.claim c
  WHERE c.attribute = 'home_port' AND c.recorded_to IS NULL AND c.value_text ILIKE 'newport%'
)
SELECT e.entity_id, e.label, max(c.value_text) FILTER (WHERE c.attribute = 'year_built') AS year_built,
       min(p.home_port) AS home_port, max(c.value_text) FILTER (WHERE c.attribute = 'hin') AS hin
FROM ports p
JOIN core.entity e ON e.entity_id = p.entity_id AND e.entity_type = 'hull' AND e.merged_into IS NULL
LEFT JOIN core.claim c ON c.entity_id = e.entity_id AND c.recorded_to IS NULL AND c.attribute IN ('year_built','hin')
GROUP BY e.entity_id, e.label
ORDER BY e.label, e.entity_id
LIMIT 10
$q2$, false);
    PERFORM demo_time('3 POOR', $q3$
-- POOR version of GOOD 1: same rows, written badly on purpose
SELECT DISTINCT v.mmsi, v.vessel_name, v.length_m,
  (SELECT count(*)   FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint) AS days,      -- cast on the column: index unusable
  (SELECT sum(fixes) FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint) AS fixes,     -- the same scan again
  (SELECT max(p.last_at) FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint) AS last_at,
  (SELECT p.last_lat FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint ORDER BY p.day DESC LIMIT 1) AS last_lat,
  (SELECT p.last_lon FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint ORDER BY p.day DESC LIMIT 1) AS last_lon
FROM bronze.ais_vessel v
WHERE v.vessel_type::text = '36' AND v.length_m BETWEEN 18 AND 18.4                                  -- every vessel scanned 5 times, then 10 kept
ORDER BY days DESC, v.mmsi
LIMIT 10
$q3$, false);
    PERFORM demo_time('4 POOR', $q4$
-- POOR version of GOOD 2: same rows, written badly on purpose
SELECT DISTINCT e.entity_id, e.label,
  (SELECT max(c.value_text) FROM core.claim c WHERE c.entity_id::text = e.entity_id::text   -- cast on the key: index unusable
      AND lower(c.attribute) = 'year_built' AND c.recorded_to IS NULL) AS year_built,
  (SELECT min(c.value_text) FROM core.claim c WHERE c.entity_id::text = e.entity_id::text
      AND lower(c.attribute) = 'home_port' AND c.recorded_to IS NULL AND lower(c.value_text) LIKE 'newport%') AS home_port,
  (SELECT max(c.value_text) FROM core.claim c WHERE c.entity_id::text = e.entity_id::text
      AND lower(c.attribute) = 'hin' AND c.recorded_to IS NULL) AS hin                       -- the whole table read again for each hull
FROM core.entity e
WHERE lower(e.entity_type) = 'hull' AND e.merged_into IS NULL
  AND e.entity_id::text IN (SELECT c.entity_id::text FROM core.claim c
      WHERE lower(c.attribute) = 'home_port' AND c.recorded_to IS NULL AND lower(c.value_text) LIKE 'newport%')
ORDER BY e.label, e.entity_id
LIMIT 10
$q4$, false);
  END IF;
  IF step IN (0, 3) THEN
    RAISE NOTICE '===== STEP 3: NO STATISTICS, plans (compare rows= estimate with actual rows)';
    PERFORM demo_time('1 GOOD', $q1$
-- GOOD 1: the 10 sailing vessels of 18 to 18.4 m seen on the most days, with their latest position
SELECT v.mmsi, v.vessel_name, v.length_m, p.days, p.fixes, l.last_at, l.last_lat, l.last_lon
FROM bronze.ais_vessel v
JOIN LATERAL (SELECT count(*) AS days, sum(fixes) AS fixes
              FROM bronze.ais_position WHERE mmsi = v.mmsi) p ON true          -- primary key (mmsi, day)
JOIN LATERAL (SELECT last_at, last_lat, last_lon
              FROM bronze.ais_position WHERE mmsi = v.mmsi ORDER BY day DESC LIMIT 1) l ON true
WHERE v.vessel_type = 36 AND v.length_m BETWEEN 18 AND 18.4
ORDER BY p.days DESC, v.mmsi
LIMIT 10
$q1$, true);
    PERFORM demo_time('2 GOOD', $q2$
-- GOOD 2: 10 hulls with home port Newport: name, year, port, HIN (one attribute per claim row, read by index, only for the hulls kept)
WITH ports AS (
  SELECT c.entity_id, c.value_text AS home_port
  FROM core.claim c
  WHERE c.attribute = 'home_port' AND c.recorded_to IS NULL AND c.value_text ILIKE 'newport%'
)
SELECT e.entity_id, e.label, max(c.value_text) FILTER (WHERE c.attribute = 'year_built') AS year_built,
       min(p.home_port) AS home_port, max(c.value_text) FILTER (WHERE c.attribute = 'hin') AS hin
FROM ports p
JOIN core.entity e ON e.entity_id = p.entity_id AND e.entity_type = 'hull' AND e.merged_into IS NULL
LEFT JOIN core.claim c ON c.entity_id = e.entity_id AND c.recorded_to IS NULL AND c.attribute IN ('year_built','hin')
GROUP BY e.entity_id, e.label
ORDER BY e.label, e.entity_id
LIMIT 10
$q2$, true);
    PERFORM demo_time('3 POOR', $q3$
-- POOR version of GOOD 1: same rows, written badly on purpose
SELECT DISTINCT v.mmsi, v.vessel_name, v.length_m,
  (SELECT count(*)   FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint) AS days,      -- cast on the column: index unusable
  (SELECT sum(fixes) FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint) AS fixes,     -- the same scan again
  (SELECT max(p.last_at) FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint) AS last_at,
  (SELECT p.last_lat FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint ORDER BY p.day DESC LIMIT 1) AS last_lat,
  (SELECT p.last_lon FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint ORDER BY p.day DESC LIMIT 1) AS last_lon
FROM bronze.ais_vessel v
WHERE v.vessel_type::text = '36' AND v.length_m BETWEEN 18 AND 18.4                                  -- every vessel scanned 5 times, then 10 kept
ORDER BY days DESC, v.mmsi
LIMIT 10
$q3$, true);
    PERFORM demo_time('4 POOR', $q4$
-- POOR version of GOOD 2: same rows, written badly on purpose
SELECT DISTINCT e.entity_id, e.label,
  (SELECT max(c.value_text) FROM core.claim c WHERE c.entity_id::text = e.entity_id::text   -- cast on the key: index unusable
      AND lower(c.attribute) = 'year_built' AND c.recorded_to IS NULL) AS year_built,
  (SELECT min(c.value_text) FROM core.claim c WHERE c.entity_id::text = e.entity_id::text
      AND lower(c.attribute) = 'home_port' AND c.recorded_to IS NULL AND lower(c.value_text) LIKE 'newport%') AS home_port,
  (SELECT max(c.value_text) FROM core.claim c WHERE c.entity_id::text = e.entity_id::text
      AND lower(c.attribute) = 'hin' AND c.recorded_to IS NULL) AS hin                       -- the whole table read again for each hull
FROM core.entity e
WHERE lower(e.entity_type) = 'hull' AND e.merged_into IS NULL
  AND e.entity_id::text IN (SELECT c.entity_id::text FROM core.claim c
      WHERE lower(c.attribute) = 'home_port' AND c.recorded_to IS NULL AND lower(c.value_text) LIKE 'newport%')
ORDER BY e.label, e.entity_id
LIMIT 10
$q4$, true);
  END IF;
  IF step IN (0, 4) THEN
    -- STEP 4: GATHER STATISTICS (like DBMS_STATS.GATHER_TABLE_STATS), then autovacuum back on
    ANALYZE bronze.ais_position; ANALYZE bronze.ais_vessel; ANALYZE core.entity; ANALYZE core.claim;
    ALTER TABLE bronze.ais_position RESET (autovacuum_enabled); ALTER TABLE bronze.ais_vessel RESET (autovacuum_enabled);
    ALTER TABLE core.entity RESET (autovacuum_enabled);         ALTER TABLE core.claim RESET (autovacuum_enabled);
    PERFORM demo_stats('===== STEP 4: ANALYZE done. Statistics now:');
  END IF;
  IF step IN (0, 5) THEN
    RAISE NOTICE '===== STEP 5: WITH STATISTICS, elapsed time';
    PERFORM demo_time('1 GOOD', $q1$
-- GOOD 1: the 10 sailing vessels of 18 to 18.4 m seen on the most days, with their latest position
SELECT v.mmsi, v.vessel_name, v.length_m, p.days, p.fixes, l.last_at, l.last_lat, l.last_lon
FROM bronze.ais_vessel v
JOIN LATERAL (SELECT count(*) AS days, sum(fixes) AS fixes
              FROM bronze.ais_position WHERE mmsi = v.mmsi) p ON true          -- primary key (mmsi, day)
JOIN LATERAL (SELECT last_at, last_lat, last_lon
              FROM bronze.ais_position WHERE mmsi = v.mmsi ORDER BY day DESC LIMIT 1) l ON true
WHERE v.vessel_type = 36 AND v.length_m BETWEEN 18 AND 18.4
ORDER BY p.days DESC, v.mmsi
LIMIT 10
$q1$, false);
    PERFORM demo_time('2 GOOD', $q2$
-- GOOD 2: 10 hulls with home port Newport: name, year, port, HIN (one attribute per claim row, read by index, only for the hulls kept)
WITH ports AS (
  SELECT c.entity_id, c.value_text AS home_port
  FROM core.claim c
  WHERE c.attribute = 'home_port' AND c.recorded_to IS NULL AND c.value_text ILIKE 'newport%'
)
SELECT e.entity_id, e.label, max(c.value_text) FILTER (WHERE c.attribute = 'year_built') AS year_built,
       min(p.home_port) AS home_port, max(c.value_text) FILTER (WHERE c.attribute = 'hin') AS hin
FROM ports p
JOIN core.entity e ON e.entity_id = p.entity_id AND e.entity_type = 'hull' AND e.merged_into IS NULL
LEFT JOIN core.claim c ON c.entity_id = e.entity_id AND c.recorded_to IS NULL AND c.attribute IN ('year_built','hin')
GROUP BY e.entity_id, e.label
ORDER BY e.label, e.entity_id
LIMIT 10
$q2$, false);
    PERFORM demo_time('3 POOR', $q3$
-- POOR version of GOOD 1: same rows, written badly on purpose
SELECT DISTINCT v.mmsi, v.vessel_name, v.length_m,
  (SELECT count(*)   FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint) AS days,      -- cast on the column: index unusable
  (SELECT sum(fixes) FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint) AS fixes,     -- the same scan again
  (SELECT max(p.last_at) FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint) AS last_at,
  (SELECT p.last_lat FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint ORDER BY p.day DESC LIMIT 1) AS last_lat,
  (SELECT p.last_lon FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint ORDER BY p.day DESC LIMIT 1) AS last_lon
FROM bronze.ais_vessel v
WHERE v.vessel_type::text = '36' AND v.length_m BETWEEN 18 AND 18.4                                  -- every vessel scanned 5 times, then 10 kept
ORDER BY days DESC, v.mmsi
LIMIT 10
$q3$, false);
    PERFORM demo_time('4 POOR', $q4$
-- POOR version of GOOD 2: same rows, written badly on purpose
SELECT DISTINCT e.entity_id, e.label,
  (SELECT max(c.value_text) FROM core.claim c WHERE c.entity_id::text = e.entity_id::text   -- cast on the key: index unusable
      AND lower(c.attribute) = 'year_built' AND c.recorded_to IS NULL) AS year_built,
  (SELECT min(c.value_text) FROM core.claim c WHERE c.entity_id::text = e.entity_id::text
      AND lower(c.attribute) = 'home_port' AND c.recorded_to IS NULL AND lower(c.value_text) LIKE 'newport%') AS home_port,
  (SELECT max(c.value_text) FROM core.claim c WHERE c.entity_id::text = e.entity_id::text
      AND lower(c.attribute) = 'hin' AND c.recorded_to IS NULL) AS hin                       -- the whole table read again for each hull
FROM core.entity e
WHERE lower(e.entity_type) = 'hull' AND e.merged_into IS NULL
  AND e.entity_id::text IN (SELECT c.entity_id::text FROM core.claim c
      WHERE lower(c.attribute) = 'home_port' AND c.recorded_to IS NULL AND lower(c.value_text) LIKE 'newport%')
ORDER BY e.label, e.entity_id
LIMIT 10
$q4$, false);
  END IF;
  IF step IN (0, 6) THEN
    RAISE NOTICE '===== STEP 6: WITH STATISTICS, plans';
    PERFORM demo_time('1 GOOD', $q1$
-- GOOD 1: the 10 sailing vessels of 18 to 18.4 m seen on the most days, with their latest position
SELECT v.mmsi, v.vessel_name, v.length_m, p.days, p.fixes, l.last_at, l.last_lat, l.last_lon
FROM bronze.ais_vessel v
JOIN LATERAL (SELECT count(*) AS days, sum(fixes) AS fixes
              FROM bronze.ais_position WHERE mmsi = v.mmsi) p ON true          -- primary key (mmsi, day)
JOIN LATERAL (SELECT last_at, last_lat, last_lon
              FROM bronze.ais_position WHERE mmsi = v.mmsi ORDER BY day DESC LIMIT 1) l ON true
WHERE v.vessel_type = 36 AND v.length_m BETWEEN 18 AND 18.4
ORDER BY p.days DESC, v.mmsi
LIMIT 10
$q1$, true);
    PERFORM demo_time('2 GOOD', $q2$
-- GOOD 2: 10 hulls with home port Newport: name, year, port, HIN (one attribute per claim row, read by index, only for the hulls kept)
WITH ports AS (
  SELECT c.entity_id, c.value_text AS home_port
  FROM core.claim c
  WHERE c.attribute = 'home_port' AND c.recorded_to IS NULL AND c.value_text ILIKE 'newport%'
)
SELECT e.entity_id, e.label, max(c.value_text) FILTER (WHERE c.attribute = 'year_built') AS year_built,
       min(p.home_port) AS home_port, max(c.value_text) FILTER (WHERE c.attribute = 'hin') AS hin
FROM ports p
JOIN core.entity e ON e.entity_id = p.entity_id AND e.entity_type = 'hull' AND e.merged_into IS NULL
LEFT JOIN core.claim c ON c.entity_id = e.entity_id AND c.recorded_to IS NULL AND c.attribute IN ('year_built','hin')
GROUP BY e.entity_id, e.label
ORDER BY e.label, e.entity_id
LIMIT 10
$q2$, true);
    PERFORM demo_time('3 POOR', $q3$
-- POOR version of GOOD 1: same rows, written badly on purpose
SELECT DISTINCT v.mmsi, v.vessel_name, v.length_m,
  (SELECT count(*)   FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint) AS days,      -- cast on the column: index unusable
  (SELECT sum(fixes) FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint) AS fixes,     -- the same scan again
  (SELECT max(p.last_at) FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint) AS last_at,
  (SELECT p.last_lat FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint ORDER BY p.day DESC LIMIT 1) AS last_lat,
  (SELECT p.last_lon FROM bronze.ais_position p WHERE p.mmsi::bigint = v.mmsi::bigint ORDER BY p.day DESC LIMIT 1) AS last_lon
FROM bronze.ais_vessel v
WHERE v.vessel_type::text = '36' AND v.length_m BETWEEN 18 AND 18.4                                  -- every vessel scanned 5 times, then 10 kept
ORDER BY days DESC, v.mmsi
LIMIT 10
$q3$, true);
    PERFORM demo_time('4 POOR', $q4$
-- POOR version of GOOD 2: same rows, written badly on purpose
SELECT DISTINCT e.entity_id, e.label,
  (SELECT max(c.value_text) FROM core.claim c WHERE c.entity_id::text = e.entity_id::text   -- cast on the key: index unusable
      AND lower(c.attribute) = 'year_built' AND c.recorded_to IS NULL) AS year_built,
  (SELECT min(c.value_text) FROM core.claim c WHERE c.entity_id::text = e.entity_id::text
      AND lower(c.attribute) = 'home_port' AND c.recorded_to IS NULL AND lower(c.value_text) LIKE 'newport%') AS home_port,
  (SELECT max(c.value_text) FROM core.claim c WHERE c.entity_id::text = e.entity_id::text
      AND lower(c.attribute) = 'hin' AND c.recorded_to IS NULL) AS hin                       -- the whole table read again for each hull
FROM core.entity e
WHERE lower(e.entity_type) = 'hull' AND e.merged_into IS NULL
  AND e.entity_id::text IN (SELECT c.entity_id::text FROM core.claim c
      WHERE lower(c.attribute) = 'home_port' AND c.recorded_to IS NULL AND lower(c.value_text) LIKE 'newport%')
ORDER BY e.label, e.entity_id
LIMIT 10
$q4$, true);
  END IF;
  RETURN 'done: see the Messages tab';
END $demo$;

SELECT 'installed: in pgAdmin run  SELECT stats_demo();' AS result;
