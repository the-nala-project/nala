-- APPROVED for live by the curator Dec 13 2026 ("Yes, add it"): run with the boat loads after release 2, e.g. in the Alberg 37 run.
-- DREAMWEAVER, Tartan 34C hull 294, 1974, Coast Guard no. 566580: 2021 sale walk-through (link from the curator, Dec 13 2026).
-- On her own page and the Tartan 34C page. Matched by name, model and hailing port (Milwaukee). Safe to run twice.
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort, added_at)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=pOhZPKergrg', 'Tyler Wilkins', 'Tartan 34C "Dreamweaver" (1974), with her original tartan plaid cushions: walk-through from 2021',
       (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = e.entity_id), now()
  FROM core.entity e WHERE e.entity_type = 'design' AND e.label = 'Tartan 34C' AND e.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = e.entity_id AND v.url LIKE '%pOhZPKergrg');
INSERT INTO gold.hull_video (hull_id, url, channel, title, published, status, note, added_at)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=pOhZPKergrg', 'Tyler Wilkins', 'With her original tartan plaid cushions: walk-through from 2021', '2021-08-28', 'accepted', 'name, model and hailing port match the Coast Guard file', now()
  FROM core.entity e WHERE e.entity_type = 'hull' AND e.label LIKE 'DREAMWEAVER (Tartan 34C%[USCG 566580]' AND e.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM gold.hull_video v WHERE v.hull_id = e.entity_id AND v.url LIKE '%pOhZPKergrg');
SELECT e.label, v.title FROM gold.entity_video v JOIN core.entity e USING (entity_id) WHERE v.url LIKE '%pOhZPKergrg'
UNION ALL SELECT e.label, v.title FROM gold.hull_video v JOIN core.entity e ON e.entity_id = v.hull_id WHERE v.url LIKE '%pOhZPKergrg';
