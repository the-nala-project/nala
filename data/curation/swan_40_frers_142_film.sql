-- A 1996 Swan 40 (Frers), hull #142, for sale in California: IVT Yacht Sales' film (BJ, Jan 1 2027). Her name is not in the film's
-- title, so the film goes on the class page, not on a boat (BLUE MOON and RHYA are the 1996s on file). Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Nautor Swan 40 Frers' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Nautor Swan 40 Frers'; END IF;
END $$;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=c0yXs1ZiAbA', 'IVT Yacht Sales', 'A 1996 Swan 40, hull #142, for sale in California', 1
  FROM core.entity e WHERE e.entity_type = 'design' AND e.label = 'Nautor Swan 40 Frers' AND e.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = e.entity_id AND v.url LIKE '%c0yXs1ZiAbA%');
SELECT count(*) AS films FROM gold.entity_video v JOIN core.entity e ON e.entity_id = v.entity_id WHERE e.label = 'Nautor Swan 40 Frers';
COMMIT;
