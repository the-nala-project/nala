-- Film for the Shannon 43 page (BJ Dec 13 2026: "this is the class page"). Safe to run twice.
\set ON_ERROR_STOP on
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=5MyGU_3W3WA', 'Shannon Boat Company', 'Walt Schulz goes through a Shannon 43, 22 years after she was built',
       (SELECT coalesce(min(sort),1)-1 FROM gold.entity_video v WHERE v.entity_id=e.entity_id)
  FROM core.entity e WHERE e.entity_type='design' AND e.merged_into IS NULL AND e.label='Shannon 43'
   AND NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id=e.entity_id AND v.url LIKE '%5MyGU_3W3WA%');
