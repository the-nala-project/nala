-- BJ Dec 29 2026: the post-2000 section becomes "Future classics": Hoek and Spirit Yachts to start.
-- Hoek Design (Edam) as designer, Aluboot (Hindeloopen) as builder, the Hoek Classic 73 class and DIXBAY (2004) with her film;
-- the four Spirit classes set to modern so they show in that section. Adds only; rerunnable. Stops if Spirit is missing or doubled.
\set ON_ERROR_STOP on
BEGIN;
DO $$ DECLARE bad text; BEGIN
  SELECT string_agg(l, '; ') INTO bad FROM (VALUES ('Spirit 42'), ('Spirit C44'), ('Spirit C50'), ('Spirit C65')) x(l)
   WHERE (SELECT count(*) FROM core.entity e WHERE e.entity_type = 'design' AND e.label = x.l AND e.merged_into IS NULL) <> 1;
  IF bad IS NOT NULL THEN RAISE EXCEPTION 'missing or doubled: %', bad; END IF; END $$;

CREATE TEMP TABLE s (tag text, kind text, url text, title text, pub text) ON COMMIT DROP;
INSERT INTO s VALUES
  ('YNL-DIXBAY', 'broker', 'https://yachtsnl.com/yachts/dixbay', 'Aluboot - Dixbay', 'YachtsNL'),
  ('YT-DIXBAY', 'video', 'https://www.youtube.com/watch?v=etyFbr-PcaQ', 'Dixbay - Walkthrough Video', 'Hoek Brokerage'),
  ('YW-HOEK', 'press', 'https://www.yachtingworld.com/interview/how-andre-hoek-rewrote-yachting-history-164312', 'The rebel designer rewriting the style rulebook, Andre Hoek', 'Yachting World');
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tag, kind, url, title, pub, 'YELLOW_OK', now() FROM s WHERE NOT EXISTS (SELECT 1 FROM bronze.source b WHERE b.url = s.url);

INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('party', 'Hoek Design'), ('party', 'Aluboot'), ('design', 'Hoek Classic 73'), ('hull', 'DIXBAY (Hoek Classic 73 2004)')) v(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = t AND e.label = l AND e.merged_into IS NULL);

CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'party'  AND label = 'Hoek Design' AND merged_into IS NULL) AS hd,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party'  AND label = 'Aluboot' AND merged_into IS NULL) AS ab,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Hoek Classic 73' AND merged_into IS NULL) AS c,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'hull'   AND label = 'DIXBAY (Hoek Classic 73 2004)' AND merged_into IS NULL) AS h,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://yachtsnl.com/yachts/dixbay') AS s_l,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.youtube.com/watch?v=etyFbr-PcaQ') AS s_v,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.yachtingworld.com/interview/how-andre-hoek-rewrote-yachting-history-164312') AS s_p;

INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT e, a, v, src, b, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Hoek and DIXBAY, BJ Dec 29 2026', now()
  FROM k CROSS JOIN LATERAL (VALUES
    (hd, 'party_name', '"Hoek Design"'::jsonb, s_p, 'designed'), (hd, 'party_role', '"naval_architect"', s_p, 'designed'), (hd, 'location', '"Edam, Netherlands"', s_p, 'designed'),
    (ab, 'party_name', '"Aluboot"', s_l, 'as_built'), (ab, 'party_role', '"builder"', s_l, 'as_built'), (ab, 'location', '"Hindeloopen, Netherlands"', s_l, 'as_built'),
    (c, 'design_name', '"Hoek Classic 73"', s_l, 'designed'), (c, 'brand', '"Hoek"', s_l, 'designed'), (c, 'vessel_type', '"sail"', s_l, 'designed'),
    (c, 'hull_material', '"Aluminium"', s_l, 'designed'),
    (h, 'name', '"DIXBAY"', s_l, 'as_built'), (h, 'year_built', '2004', s_l, 'as_built'), (h, 'loa_ft', '73.2', s_l, 'as_built'),
    (h, 'beam_ft', '16.54', s_l, 'as_built'), (h, 'draft_max_ft', '7.71', s_l, 'as_built'), (h, 'hull_material', '"Aluminium"', s_l, 'as_built'),
    (h, 'vessel_type', '"sail"', s_l, 'as_built')) x(e, a, v, src, b)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim y WHERE y.entity_id = x.e AND y.attribute = x.a AND y.recorded_to IS NULL);

-- modern: the Hoek class and the four Spirit classes go in "Future classics"
INSERT INTO core.claim (entity_id, attribute, value, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, accepted_at, basis, evidence_type, decision_reason)
SELECT d.entity_id, 'design_era', '"modern"'::jsonb, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), now(), 'curator_observed', 'text', 'Future classics, BJ Dec 29 2026'
  FROM core.entity d WHERE d.entity_type = 'design' AND d.merged_into IS NULL AND d.label IN ('Hoek Classic 73', 'Spirit 42', 'Spirit C44', 'Spirit C50', 'Spirit C65')
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = d.entity_id AND x.attribute = 'design_era' AND x.recorded_to IS NULL);

INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, src, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), note
  FROM k CROSS JOIN LATERAL (VALUES (hd, c, 'designed', s_l, 'Hoek Classic 73, Hoek Design'), (c, ab, 'built_by', s_l, 'Hoek Classic 73, Aluboot, Hindeloopen'),
       (h, c, 'instance_of_design', s_l, 'DIXBAY, the first Hoek Classic 73'), (h, ab, 'hull_built_by', s_l, 'Aluboot, Hindeloopen, 2004')) x(f, t, rel, src, note)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = x.f AND r.to_entity = x.t AND r.rel_type = x.rel AND r.recorded_to IS NULL);

INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT c, 'https://www.youtube.com/watch?v=etyFbr-PcaQ', 'Hoek Brokerage', 'DIXBAY (2004), the first Hoek Classic 73: a walk through her', 1 FROM k ON CONFLICT DO NOTHING;
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
SELECT h, 'https://www.youtube.com/watch?v=etyFbr-PcaQ', 'Hoek Brokerage', 'DIXBAY (2004), the first Hoek Classic 73: a walk through her', 'BJ Dec 29 2026' FROM k ON CONFLICT (hull_id, url) DO NOTHING;

SELECT e.label || ': ' || gold.is_modern(e.entity_id)::text FROM core.entity e WHERE e.entity_type = 'design' AND e.merged_into IS NULL
   AND e.label IN ('Hoek Classic 73', 'Spirit 42', 'Spirit C44', 'Spirit C50', 'Spirit C65') ORDER BY 1;
COMMIT;
