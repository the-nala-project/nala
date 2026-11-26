-- Test migration 30 on the real data (rolled back), incl. the SW52 -> SW51 merge
\i migrations/20261127000030_design_family_rule.sql
\pset footer off
SELECT * FROM core.auto_review('rule:test');
SELECT 'facts still to review' AS what, count(*) FROM core.claim WHERE status IN ('proposed','disputed') AND recorded_to IS NULL
UNION ALL SELECT 'links still to review', count(*) FROM core.relationship WHERE status IN ('proposed','disputed') AND recorded_to IS NULL
UNION ALL SELECT 'boats still with 2+ models', count(*) FROM (SELECT from_entity FROM core.relationship WHERE rel_type='instance_of_design'
  AND recorded_to IS NULL AND status <> 'rejected' GROUP BY 1 HAVING count(*) > 1) z;
SELECT e.label AS merged_model, k.label AS into_model FROM core.entity e JOIN core.entity k ON k.entity_id = e.merged_into
 WHERE e.entity_type = 'design' AND e.merged_at > now() - interval '1 minute' ORDER BY 2 LIMIT 20;
