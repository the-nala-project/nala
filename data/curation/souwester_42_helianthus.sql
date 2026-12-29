-- HELIANTHUS, 1986, USCG 695557, HIN HRH42028G585: a Hinckley Sou'wester 42 (hull 28), filed on "Hinckley 44" by registry length (44.4 ft).
-- Moved on the curator's word (BJ Dec 14 2026: "Yes, move her"), with Lyman-Morse's film and his note. No owner or broker contact kept.
-- Replaces her class link, so a full backup comes first. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.claim WHERE entity_id = 'fc8ef2fc-e6f7-4204-b411-926596607828' AND attribute = 'hin' AND value_text = 'HRH42028G585' AND status = 'accepted' AND recorded_to IS NULL) <> 1
  THEN RAISE EXCEPTION 'this is not HELIANTHUS, hull 28'; END IF;
END $$;
UPDATE core.relationship SET status = 'superseded', recorded_to = now(), decided_by = 'curator:bj', decided_at = now(),
       decision_reason = 'a Sou''wester 42 by her hull number (HRH42028) and her broker; the Hinckley 44 came from registry length alone'
 WHERE from_entity = 'fc8ef2fc-e6f7-4204-b411-926596607828' AND to_entity = '9424f943-df2c-4ef1-ae2c-1a0ccbefca9e' AND rel_type = 'instance_of_design' AND recorded_to IS NULL;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT 'fc8ef2fc-e6f7-4204-b411-926596607828', 'aa2b698a-cdba-44fe-93c9-a447273bba26', 'instance_of_design', 'curator:bj', 'curator', 'multi_source', 'accepted', 'curator:bj', now(),
       'HIN HRH42028G585; Lyman-Morse Brokerage film: "classic Hinckley SW 42 sloop", launched 1986'
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship WHERE from_entity = 'fc8ef2fc-e6f7-4204-b411-926596607828' AND to_entity = 'aa2b698a-cdba-44fe-93c9-a447273bba26' AND rel_type = 'instance_of_design' AND status = 'accepted' AND recorded_to IS NULL);
UPDATE core.entity SET label = 'HELIANTHUS (Hinckley Sou''wester 42 1986) [USCG 695557]' WHERE entity_id = 'fc8ef2fc-e6f7-4204-b411-926596607828' AND label = 'HELIANTHUS (Hinckley 44 1986) [USCG 695557]';
CREATE TEMP TABLE f ON COMMIT DROP AS SELECT 'https://www.youtube.com/watch?v=3oLejdgzGsA'::text AS url, 'Helianthus, a 1986 Hinckley Sou''wester 42. The curator''s note: refitted in 2001, and highly and nicely customized. The nav station is really an office, and it''s to die for. The V-berth has been converted into a proper forward double, and the quarter berth into a tech space. I like that, especially for a couple cruising on their own: you can work on the watermaker, change the membranes, without crawling under the cockpit.'::text AS title;
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
SELECT 'fc8ef2fc-e6f7-4204-b411-926596607828', url, 'lymanmorse', title, DATE '2025-03-10' FROM f ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT 'aa2b698a-cdba-44fe-93c9-a447273bba26', url, 'lymanmorse', title, 4 FROM f
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video WHERE entity_id = 'aa2b698a-cdba-44fe-93c9-a447273bba26' AND url LIKE '%3oLejdgzGsA%');
SELECT e.label AS boat, d.label AS class, (SELECT count(*) FROM gold.hull_video WHERE url LIKE '%3oLejdgzGsA%') AS boat_film, (SELECT count(*) FROM gold.entity_video WHERE url LIKE '%3oLejdgzGsA%') AS class_film
  FROM core.relationship r JOIN core.entity e ON e.entity_id = r.from_entity JOIN core.entity d ON d.entity_id = r.to_entity
 WHERE r.from_entity = 'fc8ef2fc-e6f7-4204-b411-926596607828' AND r.rel_type = 'instance_of_design' AND r.status = 'accepted' AND r.recorded_to IS NULL;
COMMIT;
