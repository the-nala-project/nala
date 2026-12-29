-- STATS DEMO for pgAdmin 4 Query Tool (no psql commands). Open on server prod-dem-db, database demo, then press F5 (Execute script).
-- Results are in the MESSAGES tab (NOTICE lines): elapsed time per query and the EXPLAIN ANALYZE plans.
-- You can also highlight one STEP and press F5 to run just that step.
-- Azure's admin is not a superuser, so pg_statistic cannot be deleted directly (PG 16 has no pg_clear_relation_stats).
-- Step 1 rebuilds each table as a new table (same rows, same indexes) with autovacuum off: a new table has no column statistics,
-- the same as Oracle after DBMS_STATS.DELETE_TABLE_STATS.

SET statement_timeout = '15min';   -- the poor queries are slow on purpose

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

-- ==================== STEP 1: DELETE STATISTICS ====================
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['bronze.ais_position','bronze.ais_vessel','core.entity','core.claim'] LOOP
    EXECUTE format('CREATE TABLE %s_x (LIKE %s INCLUDING ALL) WITH (autovacuum_enabled = false)', t, t);
    EXECUTE format('INSERT INTO %s_x SELECT * FROM %s', t, t);
    EXECUTE format('DROP TABLE %s', t);
    EXECUTE format('ALTER TABLE %s_x RENAME TO %s', t, split_part(t, '.', 2));
  END LOOP;
  RAISE NOTICE '===== STEP 1 done: 4 tables rebuilt, no statistics';
END $$;
SELECT demo_stats('===== Statistics now (expect column stats 0):');

-- ==================== STEP 2: NO STATISTICS - elapsed time ====================
DO $$ BEGIN RAISE NOTICE '===== STEP 2: NO STATISTICS, elapsed time'; END $$;
SELECT demo_time('1 GOOD', $q1$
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
SELECT demo_time('2 GOOD', $q2$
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
SELECT demo_time('3 POOR', $q3$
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
SELECT demo_time('4 POOR', $q4$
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

-- ==================== STEP 3: NO STATISTICS - plans ====================
DO $$ BEGIN RAISE NOTICE '===== STEP 3: NO STATISTICS, plans (compare rows= estimate with actual rows)'; END $$;
SELECT demo_time('1 GOOD', $q1$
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
SELECT demo_time('2 GOOD', $q2$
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
SELECT demo_time('3 POOR', $q3$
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
SELECT demo_time('4 POOR', $q4$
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

-- ==================== STEP 4: GATHER STATISTICS (like DBMS_STATS.GATHER_TABLE_STATS) ====================
ANALYZE bronze.ais_position;
ANALYZE bronze.ais_vessel;
ANALYZE core.entity;
ANALYZE core.claim;
ALTER TABLE bronze.ais_position RESET (autovacuum_enabled);
ALTER TABLE bronze.ais_vessel   RESET (autovacuum_enabled);
ALTER TABLE core.entity         RESET (autovacuum_enabled);
ALTER TABLE core.claim          RESET (autovacuum_enabled);
SELECT demo_stats('===== STEP 4 done: ANALYZE. Statistics now:');

-- ==================== STEP 5: WITH STATISTICS - elapsed time ====================
DO $$ BEGIN RAISE NOTICE '===== STEP 5: WITH STATISTICS, elapsed time'; END $$;
SELECT demo_time('1 GOOD', $q1$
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
SELECT demo_time('2 GOOD', $q2$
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
SELECT demo_time('3 POOR', $q3$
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
SELECT demo_time('4 POOR', $q4$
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

-- ==================== STEP 6: WITH STATISTICS - plans ====================
DO $$ BEGIN RAISE NOTICE '===== STEP 6: WITH STATISTICS, plans'; END $$;
SELECT demo_time('1 GOOD', $q1$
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
SELECT demo_time('2 GOOD', $q2$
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
SELECT demo_time('3 POOR', $q3$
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
SELECT demo_time('4 POOR', $q4$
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

DO $$ BEGIN RAISE NOTICE '===== DONE. Compare STEP 2 with STEP 5 times, and rows= estimates in STEP 3 with STEP 6.'; END $$;
