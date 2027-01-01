-- VINTAGE PORT, the 1982 Hinckley Sou'wester 50 on file: Martin Bird and Associates' film of her for sale in St. Michaels, Maryland
-- (BJ, Jan 1 2027; his note on her ash interior is in class_notes.md). Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_id = 'cd97fd16-af6b-4f2e-ad96-7d00660853aa' AND entity_type = 'hull' AND merged_into IS NULL
                  AND label ILIKE 'VINTAGE PORT%') THEN RAISE EXCEPTION 'VINTAGE PORT is not the hull expected'; END IF;
END $$;
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
SELECT 'cd97fd16-af6b-4f2e-ad96-7d00660853aa', 'https://www.youtube.com/watch?v=yG-4l3gZrz4', 'Martin Bird and Associates', '1982 Hinckley Sou''wester 50 VINTAGE PORT, for sale in St. Michaels, Maryland', 'BJ Jan 1 2027'
 WHERE NOT EXISTS (SELECT 1 FROM gold.hull_video WHERE hull_id = 'cd97fd16-af6b-4f2e-ad96-7d00660853aa' AND url LIKE '%yG-4l3gZrz4%');
SELECT count(*) AS films FROM gold.hull_video WHERE hull_id = 'cd97fd16-af6b-4f2e-ad96-7d00660853aa';
COMMIT;
