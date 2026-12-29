-- Morris M29 (curator, Dec 13 2026: "Yes, fix it"). The nine boats on "Morris Leigh 30 (2000 on)" are all M29s: HIN TMY29..., beam 7.3 ft.
-- They fell in with the Leigh 30s because the registry groups by length. The class keeps its id and gets its right name, designer and figures.
-- The old address /class/morris-leigh-30-2000-on needs its RENAMED entry (next_site_release_morris_m29.patch): run this right after that release.
-- No boat leaves the site. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
UPDATE core.entity SET label = 'Morris M29' WHERE entity_type = 'design' AND merged_into IS NULL AND label = 'Morris Leigh 30 (2000 on)';
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT max(entity_id::text) FILTER (WHERE entity_type = 'design' AND label = 'Morris M29')::uuid m29,
       max(entity_id::text) FILTER (WHERE entity_type = 'party' AND label = 'Sparkman & Stephens')::uuid ss
  FROM core.entity WHERE merged_into IS NULL;
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT r.from_entity AS hull, (SELECT c.value_text FROM core.claim c WHERE c.entity_id = r.from_entity AND c.attribute = 'hin' AND c.recorded_to IS NULL AND c.status = 'accepted' LIMIT 1) AS hin
  FROM core.relationship r JOIN k ON r.to_entity = k.m29 WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL;
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM k WHERE num_nulls(m29, ss) > 0) THEN RAISE EXCEPTION 'the class or Sparkman & Stephens is missing'; END IF;
  IF (SELECT count(*) FROM b) < 9 OR EXISTS (SELECT 1 FROM b WHERE hin IS NULL OR hin NOT LIKE 'TMY29%') THEN RAISE EXCEPTION 'a boat here is not an M29: stop and look'; END IF;
END $$;
UPDATE core.entity e SET label = replace(e.label, '(Morris Leigh 30 ', '(Morris M29 ') FROM b WHERE e.entity_id = b.hull AND e.label LIKE '%(Morris Leigh 30 %';

-- designer: Sparkman & Stephens, not Chuck Paine (copied from the Leigh 30 by the 1999 split)
UPDATE core.relationship r SET status = 'superseded', recorded_to = now(), decided_by = 'curator:bj', decided_at = now(), decision_reason = 'the M29 is a Sparkman & Stephens design; this link was copied from the Leigh 30'
  FROM k WHERE r.to_entity = k.m29 AND r.rel_type = 'designed' AND r.from_entity <> k.ss AND r.recorded_to IS NULL;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT ss, m29, 'designed', 'curator:bj', 'curator', 'multi_source', 'accepted', 'curator:bj', now(), 'Morris Yachts: "Designed with Sparkman & Stephens" (morrisyachts.com/models/M29)' FROM k
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = ss AND x.to_entity = m29 AND x.rel_type = 'designed' AND x.recorded_to IS NULL);

-- the yard's own figures in place of the Leigh 30's
CREATE TEMP TABLE f ON COMMIT DROP AS
SELECT * FROM (VALUES ('loa_ft', to_jsonb(29.17)), ('beam_ft', to_jsonb(7.33)), ('draft_max_ft', to_jsonb(4.5)), ('displacement_lb', to_jsonb(4375)), ('lwl_ft', to_jsonb(20.83)),
                      ('design_era', to_jsonb('modern'::text))) z(a, v);
UPDATE core.claim c SET status = 'superseded', recorded_to = now(), decided_by = 'curator:bj', decided_at = now(), decision_reason = 'figures of the Leigh 30, a different boat'
  FROM k, f WHERE c.entity_id = k.m29 AND c.attribute = f.a AND c.recorded_to IS NULL AND (c.basis = 'class_proxy' OR c.note LIKE '%Leigh 30%');
INSERT INTO core.claim (entity_id, attribute, value, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT m29, a, v, 'text', CASE a WHEN 'design_era' THEN 'curator_observed' ELSE 'designed' END, 'curator:bj', 'curator', CASE a WHEN 'design_era' THEN 'curator_observed' ELSE 'single_source' END, 'accepted', 'curator:bj', now(),
       CASE a WHEN 'design_era' THEN 'all hulls on file built 2009 or later' ELSE 'Morris Yachts'' own figure, morrisyachts.com/models/M29' END
  FROM k, f WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = m29 AND x.attribute = a AND x.recorded_to IS NULL AND x.status = 'accepted');

-- the registry's 29 ft group: Leigh 30s through 1999, M29s from 2000
UPDATE ref.design_cluster SET year_max = 1999 WHERE builder = 'Morris Yachts' AND length_ft = 29 AND year_min = 0 AND year_max <> 1999;
INSERT INTO ref.design_cluster (builder, length_ft, median_len, median_beam, boats, source, status, model_name, design_id, decided_by, decided_at, year_min)
SELECT 'Morris Yachts', 29, 29.2, 7.3, (SELECT count(*) FROM b), 'split at 2000 (Dec 13 2026)', 'sail', 'Morris M29', m29, 'curator:bj', now(), 2000 FROM k
ON CONFLICT (builder, length_ft, year_min) DO NOTHING;

-- films: Bonita's on her page and the class; three the curator staged on Dec 12 for this class
CREATE TEMP TABLE v ON COMMIT DROP AS
SELECT * FROM (VALUES ('RnIhS-ktnas', 'Paul Briant Yacht Sales', 'BONITA, 2010 Morris M29, in San Diego (filmed for a 2019 listing)', 1),
                      ('akefqZDkgd8', 'MorrisYachts', 'Morris Yachts M29', 2),
                      ('wjx5wfPFrpk', 'Randy Szcz', 'Sailing Fontana Wi on Morris 29', 3),
                      ('gbk4n5VouLQ', 'MorrisYachts', 'Morris M Series', 4)) z(id, ch, t, s);
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT m29, 'https://www.youtube.com/watch?v=' || id, ch, t, s FROM k, v
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video x WHERE x.entity_id = m29 AND x.url LIKE '%' || id || '%');
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
SELECT b.hull, 'https://www.youtube.com/watch?v=' || id, ch, t, 'curator Dec 13 2026' FROM b, v
 WHERE b.hin = 'TMY29007G010' AND id = 'RnIhS-ktnas' AND NOT EXISTS (SELECT 1 FROM gold.hull_video x WHERE x.url LIKE '%RnIhS-ktnas%');

-- designers on the Morris classes that had none (curator, Dec 13 2026: "Yes, add them")
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT p.entity_id, d.entity_id, 'designed', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), z.who || ': confirmed by the curator, Dec 13 2026'
  FROM (VALUES ('Morris M42', 'Sparkman & Stephens'), ('Morris 34', 'Chuck Paine'), ('Morris 34 (2000 on)', 'Chuck Paine')) z(cls, who)
  JOIN core.entity d ON d.entity_type = 'design' AND d.label = z.cls AND d.merged_into IS NULL
  JOIN core.entity p ON p.entity_type = 'party' AND p.label = z.who AND p.merged_into IS NULL
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.to_entity = d.entity_id AND x.rel_type = 'designed' AND x.recorded_to IS NULL AND x.status = 'accepted');
SELECT d.label AS class, p.label AS designer FROM core.relationship r JOIN core.entity p ON p.entity_id = r.from_entity JOIN core.entity d ON d.entity_id = r.to_entity
 WHERE r.rel_type = 'designed' AND r.recorded_to IS NULL AND r.status = 'accepted' AND d.label IN ('Morris M29', 'Morris M42', 'Morris 34', 'Morris 34 (2000 on)') ORDER BY 1;

SELECT e.label, b.hin, (SELECT count(*) FROM gold.hull_video x WHERE x.hull_id = b.hull) AS films FROM b JOIN core.entity e ON e.entity_id = b.hull ORDER BY 2;
COMMIT;
