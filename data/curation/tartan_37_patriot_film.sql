-- Two visitors look over PATRIOT, a 1977 Tartan 37 (BJ, Dec 15 2026), on her page and the class page. Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_id = '43ea15dc-92ca-4ea1-9ab3-95b2c6a637f4' AND label LIKE 'PATRIOT (Tartan 37%' AND merged_into IS NULL) THEN RAISE EXCEPTION 'not PATRIOT'; END IF;
END $$;
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
VALUES ('43ea15dc-92ca-4ea1-9ab3-95b2c6a637f4', 'https://www.youtube.com/watch?v=2L8rBbMleKs', 'Pirates Cove Cigars', 'PATRIOT, a 1977 Tartan 37, looked over at Deltaville, Virginia', DATE '2020-02-10') ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=2L8rBbMleKs', 'Pirates Cove Cigars', 'PATRIOT, a 1977 Tartan 37, looked over at Deltaville, Virginia', (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = e.entity_id)
  FROM core.entity e WHERE e.entity_type = 'design' AND e.label = 'Tartan 37' AND e.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = e.entity_id AND v.url = 'https://www.youtube.com/watch?v=2L8rBbMleKs');
COMMIT;
