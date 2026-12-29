-- Cape Dory builder page: Practical Sailor's film on the history of the yard, and the film on their keels (BJ, Dec 14 2026). Adds only.
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT '77c3fa86-ad8c-4aa6-b6c7-8ee837f86243', 'https://www.youtube.com/watch?v=gvFD--sM-Tg', 'Practical Sailor', 'The History of Cape Dory Sailboats', 0
WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video WHERE entity_id = '77c3fa86-ad8c-4aa6-b6c7-8ee837f86243' AND url LIKE '%gvFD--sM-Tg%');
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT '77c3fa86-ad8c-4aa6-b6c7-8ee837f86243', 'https://www.youtube.com/watch?v=LDvkNMmALuY', 'Yachts & Boats', 'Cape Dory Hulls Have No Keel Bolts and No Core at All — And They Still Cross Oceans', 2
WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video WHERE entity_id = '77c3fa86-ad8c-4aa6-b6c7-8ee837f86243' AND url LIKE '%LDvkNMmALuY%');
SELECT sort, channel, title FROM gold.entity_video WHERE entity_id = '77c3fa86-ad8c-4aa6-b6c7-8ee837f86243' ORDER BY sort;
COMMIT;
