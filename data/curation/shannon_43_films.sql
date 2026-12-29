-- BRISTOL ROSE film on the Shannon 43 class page (approved by BJ Dec 13 2026: "add the shnnon bristol rose").
-- And Walt Schulz on the Sketch Rig, right behind the other Walt film ("Yes, add Walt's"). Run after power_fix_live.sh.
-- BRISTOL ROSE: class film only: no boat record, her year and hull number are unknown. Nothing is removed. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Shannon 43' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Shannon 43 class'; END IF;
END $$;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=kVTqwkklcGY', 'Geoffrey Marsh', 'BRISTOL ROSE, a Shannon 43 ketch, filmed when she was for sale in 2020',
       (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = e.entity_id)
  FROM core.entity e
 WHERE e.entity_type = 'design' AND e.label = 'Shannon 43' AND e.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = e.entity_id AND v.url LIKE '%kVTqwkklcGY%');
-- Walt's Sketch Rig film takes second place; the films from there on move down one
UPDATE gold.entity_video v SET sort = v.sort + 1 FROM core.entity e
 WHERE e.entity_id = v.entity_id AND e.entity_type = 'design' AND e.label = 'Shannon 43' AND e.merged_into IS NULL AND v.sort >= 1
   AND NOT EXISTS (SELECT 1 FROM gold.entity_video w WHERE w.entity_id = v.entity_id AND w.url LIKE '%dfhHo6sGvdI%');
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=dfhHo6sGvdI', 'Shannon Boat Company', 'Walt Schulz shows the Shannon "Sketch Rig" aboard a Shannon 43', 1
  FROM core.entity e
 WHERE e.entity_type = 'design' AND e.label = 'Shannon 43' AND e.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = e.entity_id AND v.url LIKE '%dfhHo6sGvdI%');
SELECT v.sort, v.url, v.channel, v.title FROM gold.entity_video v JOIN core.entity e USING (entity_id)
 WHERE e.label = 'Shannon 43' AND e.merged_into IS NULL ORDER BY v.sort;
COMMIT;
