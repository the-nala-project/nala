-- LADY MEADOW centerboard film on the Tartan 34C class page (approved by BJ Dec 13 2026: "yes T34 page.").
-- Class film only: no boat record, her year and hull number are unknown. Nothing is removed. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Tartan 34C' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Tartan 34C class'; END IF;
END $$;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=TwlFCLZUfzk', 'Chuck Gladding', 'LADY MEADOW, a Tartan 34C, in the travel lift with her centerboard all the way down (2013)',
       (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = e.entity_id)
  FROM core.entity e
 WHERE e.entity_type = 'design' AND e.label = 'Tartan 34C' AND e.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = e.entity_id AND v.url LIKE '%TwlFCLZUfzk%');
SELECT v.sort, v.url, v.channel, v.title FROM gold.entity_video v JOIN core.entity e USING (entity_id)
 WHERE e.label = 'Tartan 34C' AND e.merged_into IS NULL ORDER BY v.sort;
COMMIT;
