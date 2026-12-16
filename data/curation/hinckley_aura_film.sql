-- AURA, 1968 Bermuda 40 (USCG 513635, Newport): walk-through film on her page and the class page, with the curator's verdict (BJ Dec 15 2026, "Yes, add it").
-- Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_id = '016ae4fd-29a3-4d52-8369-0888ba399a1f' AND label LIKE 'AURA (Hinckley%513635]' AND merged_into IS NULL) THEN RAISE EXCEPTION 'not AURA'; END IF;
  IF NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_id = '369296bd-0419-46d6-9ce3-989b3782240e' AND label = 'Hinckley Bermuda 40' AND merged_into IS NULL) THEN RAISE EXCEPTION 'not the Bermuda 40'; END IF;
END $$;
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
VALUES ('016ae4fd-29a3-4d52-8369-0888ba399a1f', 'https://www.youtube.com/watch?v=0rLjnDdxtYg', 'Mark Barrett', 'AURA, a 1968 Bermuda 40, walked through. The curator: good example, well preserved, smartly upgraded. Electrical panel, new fridge, good bright work, slightly tired canvas', DATE '2023-05-25')
ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT '369296bd-0419-46d6-9ce3-989b3782240e', 'https://www.youtube.com/watch?v=0rLjnDdxtYg', 'Mark Barrett', 'AURA, a 1968 Bermuda 40, walked through. The curator: good example, well preserved, smartly upgraded. Electrical panel, new fridge, good bright work, slightly tired canvas', (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video WHERE entity_id = '369296bd-0419-46d6-9ce3-989b3782240e')
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video WHERE entity_id = '369296bd-0419-46d6-9ce3-989b3782240e' AND url = 'https://www.youtube.com/watch?v=0rLjnDdxtYg');
SELECT 'boat', title FROM gold.hull_video WHERE url = 'https://www.youtube.com/watch?v=0rLjnDdxtYg' UNION ALL SELECT 'class', title FROM gold.entity_video WHERE url = 'https://www.youtube.com/watch?v=0rLjnDdxtYg';
COMMIT;
