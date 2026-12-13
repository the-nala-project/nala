-- Film for the Shannon 38 page (link from BJ, Dec 13 2026). Class film only: no boat named ITHACA of this model in the Coast Guard file. Safe to run twice.
\set ON_ERROR_STOP on
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=u1nx9GkrRGI', 'North Point Yacht Sales', 'Shannon 38 "Ithaca": owner interview',
       (SELECT coalesce(max(sort),0)+1 FROM gold.entity_video v WHERE v.entity_id=e.entity_id)
  FROM core.entity e WHERE e.entity_type='design' AND e.merged_into IS NULL AND e.label='Shannon 38'
   AND NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id=e.entity_id AND v.url LIKE '%u1nx9GkrRGI%');
