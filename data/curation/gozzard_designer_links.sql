-- Ted Gozzard as the designer of the Gozzard 41 and Gozzard 44 (the yard's own specification sheets: "Design By: H. Ted Gozzard").
-- Their class pages said "Designer: no record on file" (open since Dec 12 2026; BJ Jan 2 2027: "rock on what is open"). Adds only.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Ted Gozzard' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Ted Gozzard'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label IN ('Gozzard 41', 'Gozzard 44') AND merged_into IS NULL) <> 2
  THEN RAISE EXCEPTION 'expected Gozzard 41 and Gozzard 44'; END IF;
END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tg, 'builder', u, ti, 'Gozzard Yachts', 'YELLOW_OK', now() FROM (VALUES
  ('GOZ-G44-SPEC', 'https://gozzard.com/wp-content/uploads/2020/01/G44-MK2-Specifications.pdf', 'Construction specifications for the H.T. Gozzard 44 Mk2'),
  ('GOZ-G41-SPEC', 'https://gozzard.com/wp-content/uploads/2020/01/g41_spec_2008.pdf', 'Construction specifications for the H.T. Gozzard 41')) z(tg, u, ti)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE tag = tg);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT p.entity_id, d.entity_id, 'designed', s.source_id, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Gozzard designer links, Jan 2 2027'
  FROM core.entity p
  JOIN (VALUES ('Gozzard 44', 'GOZ-G44-SPEC'), ('Gozzard 41', 'GOZ-G41-SPEC')) z(lbl, tg) ON true
  JOIN core.entity d ON d.entity_type = 'design' AND d.label = z.lbl AND d.merged_into IS NULL
  JOIN bronze.source s ON s.tag = z.tg
 WHERE p.entity_type = 'party' AND p.label = 'Ted Gozzard' AND p.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = p.entity_id AND x.to_entity = d.entity_id AND x.rel_type = 'designed' AND x.recorded_to IS NULL);
SELECT d.label, count(r.*) AS designer_links FROM core.entity d LEFT JOIN core.relationship r ON r.to_entity = d.entity_id AND r.rel_type = 'designed' AND r.recorded_to IS NULL
 WHERE d.entity_type = 'design' AND d.label IN ('Gozzard 41', 'Gozzard 44') AND d.merged_into IS NULL GROUP BY d.label;
COMMIT;
