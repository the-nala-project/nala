-- A 1965 Hatteras 50 Motor Yacht, toured by her broker: film on the Hatteras 50 class page (BJ, Jan 1 2027). Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Hatteras 50' AND merged_into IS NULL) <> 1 THEN RAISE EXCEPTION 'expected one Hatteras 50 class'; END IF;
END $$;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT d.entity_id, 'https://www.youtube.com/watch?v=-GhJauzC66Y', 'Little Yacht Sales', 'A 1965 Hatteras 50 Motor Yacht, toured by her broker',
       (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = d.entity_id)
  FROM core.entity d
 WHERE d.entity_type = 'design' AND d.label = 'Hatteras 50' AND d.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = d.entity_id AND v.url = 'https://www.youtube.com/watch?v=-GhJauzC66Y');
SELECT 'class', title FROM gold.entity_video WHERE url = 'https://www.youtube.com/watch?v=-GhJauzC66Y';
COMMIT;
