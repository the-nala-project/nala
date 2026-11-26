-- Test migration 29 on the real data (rolled back): what the policy would accept, and what is left
\i migrations/20261127000029_auto_review.sql
\pset footer off
SELECT * FROM core.auto_review('rule:test');
SELECT 'facts still to review' AS what, count(*) FROM core.claim WHERE status IN ('proposed','disputed') AND recorded_to IS NULL
UNION ALL SELECT 'links still to review', count(*) FROM core.relationship WHERE status IN ('proposed','disputed') AND recorded_to IS NULL;
SELECT attribute, count(*) FROM core.claim WHERE status IN ('proposed','disputed') AND recorded_to IS NULL GROUP BY 1 ORDER BY 2 DESC LIMIT 8;
