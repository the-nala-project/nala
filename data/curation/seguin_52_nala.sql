-- The four Lyman-Morse Seguin 52s (curator, Dec 13 2026): SOUTHERLY 1990, AOIFE 1994, WHIZZBANG 1999, NALA 2004.
--   Lyman-Morse 52  renamed  Lyman-Morse Seguin 52 (same id; /class/lyman-morse-52 keeps working through RENAMED: release that code first)
--   new twin        Lyman-Morse Seguin 52 (2000 on)  with NALA, who had no page. She is NOT for sale.
-- Near one-offs: length and beam go on each boat, from her own Coast Guard record. Nothing is removed. Safe to repeat.
\set ON_ERROR_STOP on
\set channel 'East Coast Yacht Sales'
BEGIN;
-- 1. the class and its 2000-on twin
UPDATE core.entity SET label = 'Lyman-Morse Seguin 52' WHERE entity_type = 'design' AND merged_into IS NULL AND label = 'Lyman-Morse 52';
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', 'Lyman-Morse Seguin 52 (2000 on)', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'design' AND label = 'Lyman-Morse Seguin 52 (2000 on)' AND merged_into IS NULL);
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT max(entity_id::text) FILTER (WHERE entity_type = 'design' AND label = 'Lyman-Morse Seguin 52')::uuid s52,
       max(entity_id::text) FILTER (WHERE entity_type = 'design' AND label = 'Lyman-Morse Seguin 52 (2000 on)')::uuid m52,
       max(entity_id::text) FILTER (WHERE entity_type = 'design' AND label = 'Lyman-Morse Seguin 40')::uuid s40,
       max(entity_id::text) FILTER (WHERE entity_type = 'party' AND label = 'Lyman-Morse')::uuid yard,
       max(entity_id::text) FILTER (WHERE entity_type = 'party' AND label = 'Sparkman & Stephens')::uuid ss
  FROM core.entity WHERE merged_into IS NULL;
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM k WHERE num_nulls(s52, m52, s40, yard, ss) > 0) THEN RAISE EXCEPTION 'a class or a party is missing'; END IF;
END $$;

-- 2. who drew them, who built them (designer on the curator's word)
CREATE TEMP TABLE lk ON COMMIT DROP AS
SELECT z.* FROM k, LATERAL (VALUES
   (ss, s52, 'designed', 'Sparkman & Stephens: identified by the curator, Dec 13 2026'),
   (ss, m52, 'designed', 'Sparkman & Stephens: identified by the curator, Dec 13 2026'),
   (ss, s40, 'designed', 'Sparkman & Stephens: identified by the curator, Dec 13 2026; drawn by Craig V. Walters'),
   (s52, yard, 'built_by', 'Seguin 52, built by Lyman-Morse'),
   (m52, yard, 'built_by', 'Seguin 52, built by Lyman-Morse')) z(f, t, rel, note);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), note FROM lk
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT m52, a, v, e, b, 'curator:bj', 'curator', c, 'accepted', 'curator:bj', now(), n
  FROM k, (VALUES ('design_era', to_jsonb('modern'::text), 'text', 'curator_observed', 'curator_observed', 'the 2000-on version of Lyman-Morse Seguin 52'),
                  ('loa_ft',  to_jsonb(52.0), 'computed', 'class_proxy', 'proxy', 'the one boat on file, as registered with the U.S. Coast Guard'),
                  ('beam_ft', to_jsonb(14.6), 'computed', 'class_proxy', 'proxy', 'the one boat on file, as registered with the U.S. Coast Guard')) z(a, v, e, b, c, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = m52 AND x.attribute = a AND x.recorded_to IS NULL);

-- 3. NALA
CREATE TEMP TABLE nb ON COMMIT DROP AS
SELECT gen_random_uuid() AS hull, v.*, s.source_id AS src
  FROM bronze.uscg_vessel v JOIN bronze.uscg_snapshot s ON s.snapshot = v.snapshot
 WHERE v.official_number = '1165875' AND v.vessel_name = 'NALA' AND v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot)
   AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.attribute = 'official_number' AND c.value_text = '1165875' AND c.recorded_to IS NULL AND c.status <> 'rejected');
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', 'NALA (Lyman-Morse Seguin 52 2004) [USCG 1165875]', 'curator:bj' FROM nb;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, v, p, src, 'USCG VesselID ' || vessel_id, 'registry', 'registry', 'extractor:uscg-fleet-v1', 'agent', 'single_source', 'accepted', 'curator:bj', now(),
       'Coast Guard record, snapshot ' || snapshot
  FROM nb, LATERAL (VALUES
    ('official_number', to_jsonb(official_number), '(,)'::daterange),
    ('name',        to_jsonb(vessel_name), daterange((snapshot || '-01')::date, NULL)),
    ('year_built',  to_jsonb(build_year),  '(,)'::daterange),
    ('hin',         to_jsonb(hin),         '(,)'::daterange),
    ('hull_no',     to_jsonb(hull_number), '(,)'::daterange),
    ('call_sign',   to_jsonb(call_sign),   '(,)'::daterange),
    ('home_port',   to_jsonb(hailing_port || ', ' || hailing_port_state), daterange((snapshot || '-01')::date, NULL)),
    ('uscg_status', to_jsonb('documented'::text), daterange((snapshot || '-01')::date, NULL))) f(a, v, p)
 WHERE v IS NOT NULL;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, src, 'USCG VesselID ' || vessel_id, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), 'Seguin series, identified by the curator'
  FROM nb, k, LATERAL (VALUES (m52, 'instance_of_design'), (yard, 'hull_built_by')) l(t, rel);

-- 4. each boat's own length and beam, and her sisters' labels
CREATE TEMP TABLE four ON COMMIT DROP AS
SELECT DISTINCT ON (c.entity_id) c.entity_id AS hull, v.length_ft, v.breadth_ft, v.vessel_id, v.snapshot, s.source_id AS src
  FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id AND e.merged_into IS NULL
  JOIN bronze.uscg_vessel v ON v.official_number = c.value_text JOIN bronze.uscg_snapshot s ON s.snapshot = v.snapshot
 WHERE c.attribute = 'official_number' AND c.value_text IN ('968428', '1027531', '1096724', '1165875') AND c.recorded_to IS NULL AND c.status <> 'rejected'
 ORDER BY c.entity_id, v.snapshot DESC;
DO $$ BEGIN IF (SELECT count(*) FROM four) <> 4 THEN RAISE EXCEPTION 'expected the four Seguin 52s'; END IF; END $$;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, to_jsonb(v), '(,)'::daterange, src, 'USCG VesselID ' || vessel_id, 'registry', 'registry', 'extractor:uscg-fleet-v1', 'agent', 'single_source', 'accepted', 'curator:bj', now(),
       'her registered figure, Coast Guard snapshot ' || snapshot
  FROM four, LATERAL (VALUES ('loa_ft', length_ft), ('beam_ft', breadth_ft)) f(a, v)
 WHERE v IS NOT NULL AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = hull AND x.attribute = a AND x.recorded_to IS NULL AND x.status = 'accepted');
UPDATE core.entity e SET label = replace(e.label, '(Lyman-Morse 52 ', '(Lyman-Morse Seguin 52 ') FROM four WHERE e.entity_id = four.hull AND e.label LIKE '%(Lyman-Morse 52 %';

-- 5. the registry's size group, split at 2000
UPDATE ref.design_cluster c SET design_id = s52, model_name = 'Lyman-Morse Seguin 52', year_max = 1999, decided_by = 'curator:bj', decided_at = now()
  FROM k WHERE c.builder = 'Lyman-Morse' AND c.length_ft = 52 AND c.year_min = 0 AND (c.model_name, c.year_max) IS DISTINCT FROM ('Lyman-Morse Seguin 52', 1999);
INSERT INTO ref.design_cluster (builder, length_ft, median_len, median_beam, boats, source, status, model_name, design_id, decided_by, decided_at, year_min)
SELECT 'Lyman-Morse', 52, 52.0, 14.6, 1, 'split at 2000 (Dec 13 2026)', 'sail', 'Lyman-Morse Seguin 52 (2000 on)', m52, 'curator:bj', now(), 2000 FROM k
ON CONFLICT (builder, length_ft, year_min) DO NOTHING;

-- 6. her film, on her own page and on her class
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
SELECT f.hull, 'https://www.youtube.com/watch?v=cVN2KErSA0s', :'channel', 'NALA, 2004 Lyman-Morse Seguin 52: filmed when she was last for sale. She is not on the market now.', 'curator Dec 13 2026'
  FROM four f JOIN core.entity e ON e.entity_id = f.hull WHERE e.label LIKE 'NALA (%'
   AND NOT EXISTS (SELECT 1 FROM gold.hull_video v WHERE v.url LIKE '%cVN2KErSA0s%');
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT m52, 'https://www.youtube.com/watch?v=cVN2KErSA0s', :'channel', 'NALA, 2004 Lyman-Morse Seguin 52: filmed when she was last for sale. She is not on the market now.', 1 FROM k
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = m52 AND v.url LIKE '%cVN2KErSA0s%');

SELECT d.label AS class, h.label AS boat,
       (SELECT value_num FROM core.claim c WHERE c.entity_id = h.entity_id AND c.attribute = 'loa_ft' AND c.recorded_to IS NULL AND c.status = 'accepted') AS loa,
       (SELECT value_num FROM core.claim c WHERE c.entity_id = h.entity_id AND c.attribute = 'beam_ft' AND c.recorded_to IS NULL AND c.status = 'accepted') AS beam
  FROM k JOIN core.relationship r ON r.to_entity IN (k.s52, k.m52) AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL
  JOIN core.entity d ON d.entity_id = r.to_entity JOIN core.entity h ON h.entity_id = r.from_entity ORDER BY 2 DESC, 1;
COMMIT;
