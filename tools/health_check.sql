-- Read-only health check of live (BJ Dec 29 2026: "how have the scrapers and loaders for listings and MMSI been going?
-- are new classes being added as tracked hulls grow?"). Changes nothing. Run: bash /Users/bj/nala-project/health_check.command
\pset pager off
\pset footer off
BEGIN READ ONLY;

\echo '== 1. Scrapers, last 14 days (runs, ok, failed, fetched, added, last run)'
SELECT r.scraper, count(*) AS runs, count(*) FILTER (WHERE status = 'ok') AS ok, count(*) FILTER (WHERE status = 'failed') AS failed,
       count(*) FILTER (WHERE status = 'running' AND started_at < now() - interval '6 hours') AS stuck,
       sum(fetched) AS fetched, sum(added) AS added, to_char(max(started_at) AT TIME ZONE 'America/New_York', 'Mon DD HH24:MI') AS last_run
  FROM bronze.scrape_run r WHERE started_at > now() - interval '14 days' GROUP BY 1 ORDER BY 1;

\echo '== 2. Last failure message per scraper (14 days)'
SELECT DISTINCT ON (scraper) scraper, to_char(started_at AT TIME ZONE 'America/New_York', 'Mon DD HH24:MI') AS at, left(message, 160) AS message
  FROM bronze.scrape_run WHERE status = 'failed' AND started_at > now() - interval '14 days' ORDER BY scraper, started_at DESC;

\echo '== 3. Schedules (paused or overdue are the ones to look at)'
SELECT scraper, every_days, paused, to_char(next_run AT TIME ZONE 'America/New_York', 'Mon DD HH24:MI') AS next_run,
       CASE WHEN NOT paused AND next_run < now() - interval '1 day' THEN 'OVERDUE' ELSE '' END AS flag
  FROM ref.scrape_schedule s ORDER BY 1;

\echo '== 4. AIS (MMSI): newest day loaded, days in the last 30, positions, boats with an MMSI on file'
SELECT (SELECT max(day) FROM bronze.ais_day) AS newest_day,
       (SELECT count(*) FROM bronze.ais_day WHERE day > current_date - 30) AS days_last_30,
       (SELECT to_char(count(*), 'FM999,999,999') FROM bronze.ais_position) AS positions,
       (SELECT count(DISTINCT entity_id) FROM core.claim WHERE attribute = 'mmsi' AND recorded_to IS NULL AND status = 'accepted') AS boats_with_mmsi;

\echo '== 5. Growth: hulls, classes and listings added (7 and 30 days), and totals'
SELECT entity_type, count(*) FILTER (WHERE created_at > now() - interval '7 days') AS last_7, count(*) FILTER (WHERE created_at > now() - interval '30 days') AS last_30,
       count(*) AS total
  FROM core.entity WHERE merged_into IS NULL AND entity_type IN ('hull', 'design', 'listing') GROUP BY 1 ORDER BY 1;

\echo '== 6. Who made the classes of the last 30 days (curator loads vs anything automatic)'
SELECT created_by, count(*) FROM core.entity WHERE entity_type = 'design' AND merged_into IS NULL AND created_at > now() - interval '30 days' GROUP BY 1 ORDER BY 2 DESC;

\echo '== 7. Hulls with no class (they show nowhere until they get one)'
SELECT count(*) AS hulls_without_class FROM core.entity h WHERE h.entity_type = 'hull' AND h.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = h.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted');

\echo '== 8. Candidate new classes waiting for BJ (registry groups of 3+ boats, decision 57)'
SELECT status, count(*), sum(boats) AS boats FROM ref.design_cluster GROUP BY 1 ORDER BY 1;
SELECT builder, length_ft, boats, year_from || '-' || year_to AS years FROM ref.design_cluster WHERE status = 'new' ORDER BY boats DESC LIMIT 15;
ROLLBACK;
