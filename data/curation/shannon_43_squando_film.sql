-- The broker's film of SQUANDO, a 1999 Shannon 43 (BJ, Dec 15 2026), on her page and the class page. Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_id = '097d28a1-2732-4d16-bc97-8fdaf1a02977' AND label LIKE 'SQUANDO (Shannon%' AND merged_into IS NULL) THEN RAISE EXCEPTION 'not SQUANDO'; END IF;
END $$;
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
VALUES ('097d28a1-2732-4d16-bc97-8fdaf1a02977', 'https://www.youtube.com/watch?v=OUiKwiynxfo', 'Wellington Yachts', 'SQUANDO, a 1999 Shannon 43, stem to stern', DATE '2023-02-21') ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=OUiKwiynxfo', 'Wellington Yachts', 'SQUANDO, a 1999 Shannon 43, stem to stern', (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = e.entity_id)
  FROM core.entity e WHERE e.entity_type = 'design' AND e.label = 'Shannon 43' AND e.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = e.entity_id AND v.url = 'https://www.youtube.com/watch?v=OUiKwiynxfo');
COMMIT;
