-- FREE SPIRIT, Hinckley Sou'wester 42, 1997, USCG 1054021, already on file: the broker's film of her (BJ Dec 14 2026, "Hickley SW42"),
-- on her own page and on the Sou'wester 42 class page. No owner or broker contact kept. Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.relationship r JOIN core.claim c ON c.entity_id = r.from_entity
       WHERE r.from_entity = '56a5efff-ff5e-4a8d-ad12-fef8584d7ba7' AND r.to_entity = 'aa2b698a-cdba-44fe-93c9-a447273bba26'
         AND r.rel_type = 'instance_of_design' AND r.status = 'accepted' AND r.recorded_to IS NULL
         AND c.attribute = 'official_number' AND c.value_text = '1054021' AND c.recorded_to IS NULL) <> 1
  THEN RAISE EXCEPTION 'FREE SPIRIT is not on the Sou''wester 42 as expected'; END IF;
END $$;
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
VALUES ('56a5efff-ff5e-4a8d-ad12-fef8584d7ba7', 'https://www.youtube.com/watch?v=MwjS9odrZxE', 'The Brokerage', 'Free Spirit, a 1997 Hinckley Sou''wester 42. The curator''s note: a lovely freshwater boat, currently on the Great Lakes. This is a sweet one.', DATE '2026-09-14')
ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT 'aa2b698a-cdba-44fe-93c9-a447273bba26', 'https://www.youtube.com/watch?v=MwjS9odrZxE', 'The Brokerage', 'Free Spirit, a 1997 Hinckley Sou''wester 42. The curator''s note: a lovely freshwater boat, currently on the Great Lakes. This is a sweet one.', 3
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video WHERE entity_id = 'aa2b698a-cdba-44fe-93c9-a447273bba26' AND url LIKE '%MwjS9odrZxE%');
SELECT (SELECT count(*) FROM gold.hull_video WHERE url LIKE '%MwjS9odrZxE%') AS boat_page, (SELECT count(*) FROM gold.entity_video WHERE url LIKE '%MwjS9odrZxE%') AS class_page;
COMMIT;
