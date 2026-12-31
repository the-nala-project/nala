-- Index and table health report (BJ Dec 31 2026). READ-ONLY: reads Postgres's own statistics views, changes nothing.
--   infra/envs/live/db.sh sh -c 'psql "$DATABASE_URL" -X -f tools/index_report.sql' > index_report.txt
\pset pager off
\pset footer off
SET statement_timeout = '60s';

\echo '== 1. Since when the counters run, and memory settings'
SELECT now() AS report_at, pg_postmaster_start_time() AS db_started,
       (SELECT stats_reset FROM pg_stat_database WHERE datname = current_database()) AS stats_reset,
       pg_size_pretty(pg_database_size(current_database())) AS db_size,
       current_setting('shared_buffers') AS shared_buffers, current_setting('work_mem') AS work_mem,
       current_setting('effective_cache_size') AS effective_cache_size, current_setting('random_page_cost') AS random_page_cost,
       current_setting('max_connections') AS max_connections;
SELECT round(100.0 * blks_hit / nullif(blks_hit + blks_read, 0), 2) AS db_cache_hit_pct, xact_commit, temp_files,
       pg_size_pretty(temp_bytes) AS temp_spill, deadlocks
  FROM pg_stat_database WHERE datname = current_database();

\echo '== 2. Tables by rows read in full scans (the top ones are where an index may be missing)'
SELECT t.schemaname || '.' || t.relname AS tbl, t.n_live_tup AS rows, pg_size_pretty(pg_total_relation_size(t.relid)) AS total_size,
       t.seq_scan, t.seq_tup_read, coalesce(t.idx_scan, 0) AS idx_scan,
       round(100.0 * coalesce(t.idx_scan, 0) / nullif(t.seq_scan + coalesce(t.idx_scan, 0), 0), 1) AS idx_pct,
       t.n_dead_tup AS dead, greatest(t.last_autoanalyze, t.last_analyze)::date AS analyzed,
       greatest(t.last_autovacuum, t.last_vacuum)::date AS vacuumed
  FROM pg_stat_user_tables t
 ORDER BY t.seq_tup_read DESC LIMIT 30;

\echo '== 3. Every index: size and how often it is used'
SELECT s.schemaname || '.' || s.relname AS tbl, s.indexrelname AS idx, pg_size_pretty(pg_relation_size(s.indexrelid)) AS size,
       s.idx_scan, s.idx_tup_read, s.idx_tup_fetch,
       CASE WHEN i.indisprimary THEN 'PK' WHEN i.indisunique THEN 'unique' ELSE '' END AS kind,
       round(100.0 * io.idx_blks_hit / nullif(io.idx_blks_hit + io.idx_blks_read, 0), 1) AS cache_hit_pct
  FROM pg_stat_user_indexes s JOIN pg_index i ON i.indexrelid = s.indexrelid
  JOIN pg_statio_user_indexes io ON io.indexrelid = s.indexrelid
 ORDER BY s.schemaname, s.relname, s.idx_scan DESC;

\echo '== 4. Never used since the counters started (not keys): candidates to drop, BJ decides'
SELECT s.schemaname || '.' || s.relname AS tbl, s.indexrelname AS idx, pg_size_pretty(pg_relation_size(s.indexrelid)) AS size,
       pg_get_indexdef(s.indexrelid) AS definition
  FROM pg_stat_user_indexes s JOIN pg_index i ON i.indexrelid = s.indexrelid
 WHERE s.idx_scan = 0 AND NOT i.indisunique AND NOT i.indisprimary
 ORDER BY pg_relation_size(s.indexrelid) DESC;

\echo '== 5. Overlapping indexes (one starts with the other''s columns, same table)'
SELECT a.indrelid::regclass AS tbl, a.indexrelid::regclass AS shorter, b.indexrelid::regclass AS longer,
       pg_size_pretty(pg_relation_size(a.indexrelid)) AS shorter_size
  FROM pg_index a JOIN pg_index b ON a.indrelid = b.indrelid AND a.indexrelid <> b.indexrelid
   AND a.indnkeyatts <= b.indnkeyatts
   AND (b.indkey::int2[])[0:a.indnkeyatts - 1] = (a.indkey::int2[])[0:a.indnkeyatts - 1]
   AND a.indexprs IS NULL AND b.indexprs IS NULL AND a.indpred IS NULL AND b.indpred IS NULL
   AND NOT (a.indnkeyatts = b.indnkeyatts AND a.indexrelid > b.indexrelid)
  JOIN pg_class c ON c.oid = a.indrelid JOIN pg_namespace n ON n.oid = c.relnamespace
 WHERE n.nspname NOT IN ('pg_catalog', 'information_schema', 'pg_toast');

\echo '== 6. Table cache hit (how much is read from disk rather than memory)'
SELECT schemaname || '.' || relname AS tbl, heap_blks_read AS disk_reads, heap_blks_hit AS mem_hits,
       round(100.0 * heap_blks_hit / nullif(heap_blks_hit + heap_blks_read, 0), 1) AS hit_pct
  FROM pg_statio_user_tables ORDER BY heap_blks_read DESC LIMIT 20;

\echo '== 7. Foreign keys with no index on their columns'
SELECT c.conrelid::regclass AS tbl, c.conname AS fk, pg_get_constraintdef(c.oid) AS definition,
       (SELECT n_live_tup FROM pg_stat_user_tables WHERE relid = c.conrelid) AS rows
  FROM pg_constraint c
 WHERE c.contype = 'f'
   AND NOT EXISTS (SELECT 1 FROM pg_index i WHERE i.indrelid = c.conrelid
                    AND (i.indkey::int2[])[0:array_length(c.conkey, 1) - 1] @> c.conkey
                    AND (i.indkey::int2[])[0:array_length(c.conkey, 1) - 1] <@ c.conkey)
 ORDER BY rows DESC NULLS LAST;

\echo '== 8. Value spread on core.claim (tells whether status/attribute indexes can help)'
SELECT status, count(*) AS rows FROM core.claim WHERE recorded_to IS NULL GROUP BY 1 ORDER BY 2 DESC;
SELECT attribute, count(*) AS rows FROM core.claim WHERE recorded_to IS NULL GROUP BY 1 ORDER BY 2 DESC LIMIT 15;
SELECT entity_type, count(*) AS rows, count(*) FILTER (WHERE merged_into IS NOT NULL) AS merged FROM core.entity GROUP BY 1 ORDER BY 2 DESC;

\echo '== 9. Slowest statements (pg_stat_statements), if it is switched on'
SELECT EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_stat_statements') AS has_pss \gset
\if :has_pss
SELECT calls, round(total_exec_time::numeric / 1000, 1) AS total_s, round(mean_exec_time::numeric, 1) AS mean_ms,
       round(max_exec_time::numeric, 1) AS max_ms, rows, shared_blks_read AS disk_blks, temp_blks_written AS temp_blks,
       left(regexp_replace(query, '\s+', ' ', 'g'), 300) AS query
  FROM pg_stat_statements WHERE dbid = (SELECT oid FROM pg_database WHERE datname = current_database())
 ORDER BY total_exec_time DESC LIMIT 25;
\else
\echo 'pg_stat_statements is not installed in this database (needs CREATE EXTENSION, a live change: BJ decides).'
\endif

\echo '== 10. Curator queue: what is waiting, and how much of it repeats (for auto-settle rules)'
SELECT c.attribute, c.basis, count(*) AS waiting, count(DISTINCT c.entity_id) AS boats,
       count(*) - count(DISTINCT (c.entity_id, lower(regexp_replace(c.value_text, '[^A-Za-z0-9]+', ' ', 'g')))) AS exact_repeats,
       count(*) FILTER (WHERE EXISTS (SELECT 1 FROM core.claim a WHERE a.entity_id = c.entity_id AND a.attribute = c.attribute
           AND a.status = 'accepted' AND a.recorded_to IS NULL
           AND lower(regexp_replace(a.value_text, '[^A-Za-z0-9]+', ' ', 'g')) = lower(regexp_replace(c.value_text, '[^A-Za-z0-9]+', ' ', 'g')))) AS already_accepted_same,
       min(c.recorded_from)::date AS oldest
  FROM core.claim c
 WHERE c.status IN ('proposed', 'disputed') AND c.recorded_to IS NULL
 GROUP BY 1, 2 ORDER BY 3 DESC LIMIT 40;
SELECT count(*) AS waiting_claims, (SELECT count(*) FROM core.relationship WHERE status IN ('proposed','disputed') AND recorded_to IS NULL) AS waiting_links
  FROM core.claim WHERE status IN ('proposed','disputed') AND recorded_to IS NULL;
\echo '-- sample of gear/feature/electronics values waiting (to design the matching)'
SELECT c.attribute, left(c.value_text, 120) AS value, count(*) AS times
  FROM core.claim c
 WHERE c.status IN ('proposed','disputed') AND c.recorded_to IS NULL
   AND c.attribute IN ('gear','feature','electronics','sails','engine','engine_make','engine_model','sailmaker','equipment')
 GROUP BY 1, 2 ORDER BY 3 DESC LIMIT 60;
