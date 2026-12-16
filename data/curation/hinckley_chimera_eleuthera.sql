-- CHIMERA, 1997 Hinckley Custom 60, gets her own class (BJ Dec 15 2026: "if not def add as new class"); the loader had filed her with the Sou'wester 59.
-- Her hull number, HRH60001F697, says 60, number 1. Alden office design. And BJ's film of a 1961 Bermuda 40 yawl, matched to ELEUTHERA:
-- 1961, San Diego, 40 hp Westerbeke in the film and in ELEUTHERA's listing; the only 1961 Bermuda 40 on file there. The film never shows a name.
-- No boat leaves the site; one link retired, not deleted. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', 'Hinckley Custom 60', 'curator:bj' WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'design' AND label = 'Hinckley Custom 60' AND merged_into IS NULL);
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tg, 'broker', u, ti, pb, 'YELLOW_OK', now() FROM (VALUES
  ('YATCO-CHIMERA', 'https://www.yatco.com/yachts/chimera-hinckley-1997-224658/', 'CHIMERA Aft Cockpit HINCKLEY 60'' 3" 1997', 'Yatco'),
  ('UNITED-CHIMERA', 'https://www.unitedyacht.com/used-yachts-for-sale/hinckley-custom-60-1997-chimera-2779586', 'Hinckley Custom 60 1997 Chimera', 'United Yacht Sales')) z(tg, u, ti, pb)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = u);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT 'ae4c85c5-5d72-4b2e-b2af-e4fbc3d48aa9'::uuid AS hull, '58057bf8-274f-4329-8871-3ac4d1fbf829'::uuid AS old, '55a9b245-35dc-4933-95ae-64ed187182c5'::uuid AS ele, '369296bd-0419-46d6-9ce3-989b3782240e'::uuid AS b40,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Hinckley Custom 60' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Hinckley' AND merged_into IS NULL) AS yard,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'John G. Alden' AND merged_into IS NULL) AS alden,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.yatco.com/yachts/chimera-hinckley-1997-224658/') AS yat,
       (SELECT min(source_id) FROM bronze.source WHERE url LIKE 'https://www.unitedyacht.com/%chimera-2779586') AS uni;
DO $$ BEGIN
  IF (SELECT num_nulls(cls, yard, alden, yat, uni) FROM b) > 0 THEN RAISE EXCEPTION 'something is missing'; END IF;
  IF NOT EXISTS (SELECT 1 FROM core.entity, b WHERE entity_id = hull AND label LIKE 'CHIMERA (Hinckley%' AND merged_into IS NULL) THEN RAISE EXCEPTION 'not CHIMERA'; END IF;
  IF NOT EXISTS (SELECT 1 FROM core.entity, b WHERE entity_id = ele AND label LIKE 'ELEUTHERA (Hinckley Bermuda 40 1961)%' AND merged_into IS NULL) THEN RAISE EXCEPTION 'not ELEUTHERA'; END IF;
END $$;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, '(,)'::daterange, s, 'text', 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'CHIMERA, BJ Dec 15 2026', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (cls, 'loa_ft', '60.25'::jsonb, yat, '60 ft 3 in, CHIMERA'), (cls, 'beam_ft', '15.33'::jsonb, yat, '15 ft 4 in, CHIMERA'),
    (cls, 'draft_max_ft', '11.67'::jsonb, uni, 'keel down, CHIMERA'), (cls, 'displacement_lb', '60500'::jsonb, yat, 'CHIMERA'),
    (hull, 'loa_ft', '60.25'::jsonb, yat, '60 ft 3 in'), (hull, 'beam_ft', '15.33'::jsonb, yat, '15 ft 4 in'),
    (hull, 'draft_max_ft', '11.67'::jsonb, uni, 'keel down'), (hull, 'displacement_lb', '60500'::jsonb, yat, NULL)) f(e, a, v, s, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL);
UPDATE core.relationship r SET status = 'superseded', recorded_to = now(), decided_by = 'curator:bj', decided_at = now(), decision_reason = 'a custom 60, hull number HRH60001; she had been filed by length (BJ Dec 15 2026)'
  FROM b WHERE r.from_entity = hull AND r.to_entity = old AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted';
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, s, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), n
  FROM b CROSS JOIN LATERAL (VALUES (hull, cls, 'instance_of_design', uni, 'class read from her hull number'), (cls, yard, 'built_by', uni, 'CHIMERA, BJ Dec 15 2026'), (alden, cls, 'designed', uni, 'the Alden office, per her brokers')) z(f, t, rel, s, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
UPDATE core.entity e SET label = replace(e.label, 'Hinckley Sou''wester 59', 'Hinckley Custom 60') FROM b WHERE e.entity_id = hull;
INSERT INTO gold.hull_video (hull_id, url, channel, title, published)
SELECT h, u, c, t, d FROM b CROSS JOIN LATERAL (VALUES
  (hull, 'https://www.youtube.com/watch?v=YhiNIVAW7LM', 'Brad Bergeron', 'CHIMERA, a 1997 Hinckley custom 60 yawl', DATE '2020-02-01'),
  (ele, 'https://www.youtube.com/watch?v=fp5P7nK5g28', 'CaptainJackVideos', 'A refitted 1961 Bermuda 40 yawl in San Diego, with a bow thruster (2013)', DATE '2013-10-25')) z(h, u, c, t, d)
ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT h, u, c, t, (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = h) FROM b CROSS JOIN LATERAL (VALUES
  (cls, 'https://www.youtube.com/watch?v=YhiNIVAW7LM', 'Brad Bergeron', 'CHIMERA, a 1997 Hinckley custom 60 yawl'),
  (b40, 'https://www.youtube.com/watch?v=fp5P7nK5g28', 'CaptainJackVideos', 'A refitted 1961 Bermuda 40 yawl in San Diego, with a bow thruster (2013)')) z(h, u, c, t)
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = h AND v.url = u);
SELECT e.label, r.status, r.recorded_to IS NULL AS current, d.label FROM b JOIN core.relationship r ON r.from_entity = hull AND r.rel_type = 'instance_of_design' JOIN core.entity e ON e.entity_id = hull JOIN core.entity d ON d.entity_id = r.to_entity;
SELECT e.label, v.url FROM b JOIN gold.hull_video v ON v.hull_id IN (hull, ele) JOIN core.entity e ON e.entity_id = v.hull_id;
COMMIT;
