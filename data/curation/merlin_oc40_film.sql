-- MERLIN, 1981 Ocean Cruising 40 by Hank Hinckley (USCG 637745, Longport NJ): broker's film on her page and the class page (BJ Dec 15 2026, "Yes, add it").
-- Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_id = 'e43bbe3a-8891-47ae-af8e-f4e3f9ed840e' AND label LIKE 'MERLIN (Ocean Cruising 40%637745]' AND merged_into IS NULL) THEN RAISE EXCEPTION 'not MERLIN'; END IF;
  IF NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_id = '803647c7-2648-4f4e-906f-9f7dea0dc2ee' AND label = 'Ocean Cruising 40' AND merged_into IS NULL) THEN RAISE EXCEPTION 'not the Ocean Cruising 40'; END IF;
END $$;
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
VALUES ('e43bbe3a-8891-47ae-af8e-f4e3f9ed840e', 'https://www.youtube.com/watch?v=rM-BaPhdUCI', 'Integrity Yacht Sales', 'MERLIN, a 1981 Hank Hinckley Ocean Cruising 40, shown ashore in Deale, Maryland', DATE '2021-09-01')
ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT '803647c7-2648-4f4e-906f-9f7dea0dc2ee', 'https://www.youtube.com/watch?v=rM-BaPhdUCI', 'Integrity Yacht Sales', 'MERLIN, a 1981 Hank Hinckley Ocean Cruising 40, shown ashore in Deale, Maryland', (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video WHERE entity_id = '803647c7-2648-4f4e-906f-9f7dea0dc2ee')
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video WHERE entity_id = '803647c7-2648-4f4e-906f-9f7dea0dc2ee' AND url = 'https://www.youtube.com/watch?v=rM-BaPhdUCI');
SELECT 'boat', title FROM gold.hull_video WHERE url = 'https://www.youtube.com/watch?v=rM-BaPhdUCI' UNION ALL SELECT 'class', title FROM gold.entity_video WHERE url = 'https://www.youtube.com/watch?v=rM-BaPhdUCI';
COMMIT;
