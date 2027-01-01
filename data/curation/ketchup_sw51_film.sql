-- KETCHUP, the 1985 Hinckley Sou'wester 51 on file: Hinckley Yachts Brokerage's film of her (BJ, Jan 1 2027). Owners never named.
-- Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_id = 'ce610bf1-cd73-4ace-9061-994cc9ec1562' AND entity_type = 'hull' AND merged_into IS NULL
                  AND label ILIKE 'KETCHUP%') THEN RAISE EXCEPTION 'KETCHUP is not the hull expected'; END IF;
END $$;
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
SELECT 'ce610bf1-cd73-4ace-9061-994cc9ec1562', 'https://www.youtube.com/watch?v=6xuvqyIrr3Q', 'Hinckley Yachts Brokerage', '1985 Hinckley Sou''wester 51 KETCHUP', 'BJ Jan 1 2027'
 WHERE NOT EXISTS (SELECT 1 FROM gold.hull_video WHERE hull_id = 'ce610bf1-cd73-4ace-9061-994cc9ec1562' AND url LIKE '%6xuvqyIrr3Q%');
SELECT count(*) AS films FROM gold.hull_video WHERE hull_id = 'ce610bf1-cd73-4ace-9061-994cc9ec1562';
COMMIT;
