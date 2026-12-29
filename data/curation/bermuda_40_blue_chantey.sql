-- BLUE CHANTEY race film on the Hinckley Bermuda 40 class page (approved by BJ Dec 13 2026: "Yes, add it").
-- Class film only: no boat record, her hull number and year are unknown. Nothing is removed. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Hinckley Bermuda 40' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Hinckley Bermuda 40 class'; END IF;
END $$;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=YT6qGFIp7CA', 'Buell Hollister', 'BLUE CHANTEY, a Bermuda 40 yawl, in the 1997 Marion to Bermuda race',
       (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = e.entity_id)
  FROM core.entity e
 WHERE e.entity_type = 'design' AND e.label = 'Hinckley Bermuda 40' AND e.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = e.entity_id AND v.url LIKE '%YT6qGFIp7CA%');
SELECT v.sort, v.url, v.channel, v.title FROM gold.entity_video v JOIN core.entity e USING (entity_id)
 WHERE e.entity_type = 'design' AND e.label = 'Hinckley Bermuda 40' AND e.merged_into IS NULL ORDER BY v.sort;
COMMIT;
