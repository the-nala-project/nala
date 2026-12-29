-- SERENE, Hinckley Sou'wester 42, 1984, USCG 670763, already on file: the broker's film of her on her own page (BJ Dec 14 2026).
-- YouTube titles it "MIRAGE"; the film's description says SERENE and BJ read SERENE, Portsmouth RI, on her transom.
-- Already on the class page. No owner or broker contact kept. Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.relationship r JOIN core.claim c ON c.entity_id = r.from_entity
       WHERE r.from_entity = '41597c50-77fd-421f-a0c2-2968e470bb89' AND r.to_entity = 'aa2b698a-cdba-44fe-93c9-a447273bba26'
         AND r.rel_type = 'instance_of_design' AND r.status = 'accepted' AND r.recorded_to IS NULL
         AND c.attribute = 'official_number' AND c.value_text = '670763' AND c.recorded_to IS NULL) <> 1
  THEN RAISE EXCEPTION 'SERENE is not on the Sou''wester 42 as expected'; END IF;
END $$;
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
VALUES ('41597c50-77fd-421f-a0c2-2968e470bb89', 'https://www.youtube.com/watch?v=vI3l6tegMns', 'Stonington Yacht Sales', 'Serene, a 1984 Hinckley Sou''wester 42 (the film''s title calls her Mirage)', DATE '2024-06-07')
ON CONFLICT DO NOTHING;
SELECT hull_id, title, published FROM gold.hull_video WHERE url LIKE '%vI3l6tegMns%';
COMMIT;
