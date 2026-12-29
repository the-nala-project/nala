-- PEGASUS film on the Tartan 37 class page only (curator's link, Dec 13 2026). Safe to repeat. APPROVED Dec 13 2026: run through mutate.sh with the boat loads.
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT d.entity_id, 'https://www.youtube.com/watch?v=SGxJWNuFayg', 'Carolyn June Denman, Yacht Broker', '1978 Tartan 37 "Pegasus", refitted 2024, for sale at St. Augustine, December 2026',
       (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = d.entity_id)
  FROM core.entity d
 WHERE d.entity_type = 'design' AND d.label = 'Tartan 37' AND d.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = d.entity_id AND v.url LIKE '%SGxJWNuFayg%');
