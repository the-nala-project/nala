-- BJ Dec 28 2026: the Shannon 51 merge wrongly took in "Shannon 51 (2000 on)" (a modern class, kept off public lists on purpose);
-- its "modern" marker came onto Shannon 51 and hid all her boats from /voyages and the lists. Take back everything that came from it.
-- Retires rows (recorded_to set), deletes nothing; the merged-away 2000-on class had no boats left.
\set ON_ERROR_STOP on
BEGIN;
\i data/curation/shannon_51_unmodern_preview.sql
WITH d AS (SELECT entity_id FROM core.entity WHERE label = 'Shannon 51' AND entity_type = 'design' AND merged_into IS NULL)
UPDATE core.claim c SET status = 'rejected', recorded_to = clock_timestamp(), decided_by = 'curator:bj', decided_at = clock_timestamp(),
       decision_reason = 'came from Shannon 51 (2000 on) by mistake in the Dec 28 merge; taken back (BJ Dec 28 2026)'
  FROM d WHERE c.entity_id = d.entity_id AND c.recorded_to IS NULL AND c.note LIKE '%moved from merged duplicate Shannon 51 (2000 on) (claim %';
WITH d AS (SELECT entity_id FROM core.entity WHERE label = 'Shannon 51' AND entity_type = 'design' AND merged_into IS NULL)
UPDATE core.relationship r SET status = 'rejected', recorded_to = clock_timestamp(), decided_by = 'curator:bj', decided_at = clock_timestamp(),
       decision_reason = 'came from Shannon 51 (2000 on) by mistake in the Dec 28 merge; taken back (BJ Dec 28 2026)'
  FROM d WHERE d.entity_id IN (r.from_entity, r.to_entity) AND r.recorded_to IS NULL AND r.note LIKE '%moved from merged duplicate Shannon 51 (2000 on) (rel %';
SELECT CASE WHEN EXISTS (SELECT 1 FROM core.claim m JOIN core.entity d ON d.entity_id = m.entity_id AND d.label = 'Shannon 51' AND d.merged_into IS NULL
  WHERE m.attribute = 'design_era' AND m.value_text = 'modern' AND m.status = 'accepted' AND m.recorded_to IS NULL)
  THEN 'STILL MODERN: something else marks her' ELSE 'Shannon 51 is no longer marked modern: her boats are back on the lists' END AS result;
COMMIT;
