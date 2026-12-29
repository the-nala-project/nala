-- Walt Schulz's own 1993 film about how Shannons are built, on the Shannon builder page, first of the films.
-- Posted by Shannon Boat Company, Mar 17 2023, 21:22 long. APPROVED by BJ Dec 13 2026.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Shannon Yachts' AND merged_into IS NULL) <> 1 THEN
    RAISE EXCEPTION 'expected one Shannon Yachts';
  END IF;
END $$;
UPDATE gold.entity_video v SET sort = v.sort + 1
  FROM core.entity e
 WHERE e.entity_id = v.entity_id AND e.entity_type = 'party' AND e.label = 'Shannon Yachts' AND e.merged_into IS NULL AND v.sort >= 3
   AND NOT EXISTS (SELECT 1 FROM gold.entity_video x WHERE x.entity_id = e.entity_id AND x.url LIKE '%Z_l8Sy0f-7E%');
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=Z_l8Sy0f-7E', 'Shannon Boat Company',
       'The Shannon Difference: Walt Schulz on how Shannons are built, filmed in 1993', 3
  FROM core.entity e
 WHERE e.entity_type = 'party' AND e.label = 'Shannon Yachts' AND e.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM gold.entity_video x WHERE x.entity_id = e.entity_id AND x.url LIKE '%Z_l8Sy0f-7E%');
SELECT v.sort, v.channel, v.title FROM gold.entity_video v JOIN core.entity e USING (entity_id)
 WHERE e.entity_type = 'party' AND e.label = 'Shannon Yachts' AND e.merged_into IS NULL ORDER BY v.sort;
COMMIT;
