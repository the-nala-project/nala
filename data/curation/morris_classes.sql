-- Morris boats in their right classes (BJ "Yes, fix them", Dec 13 2026). The loader had grouped them by length;
-- Morris writes the model in the hull number, so this goes by that (TMY32 = Morris 32, TMY46 = Morris 46, TMY361 = M36, TMYJ and TMY360 = Justine, TMY420 = Morris 42).
--   7 boats Morris 34 -> Morris 32 (new class); 7 boats Morris 45 -> Morris 46; 9 boats Morris 45 (2000 on) -> Morris 46 (2000 on) (new twin);
--   BELLE Morris 36 -> Morris M36; CURRAHEE's second link (Morris 36) retired, she is already an M36;
--   29 Justines and 3 Morris 42s added from the Coast Guard record. No boat leaves the site. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', l, 'curator:bj' FROM (VALUES ('Morris 32'), ('Morris 46 (2000 on)')) z(l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'design' AND e.label = z.l AND e.merged_into IS NULL);
CREATE TEMP TABLE c ON COMMIT DROP AS
SELECT label, entity_id AS id FROM core.entity WHERE entity_type = 'design' AND merged_into IS NULL
   AND label IN ('Morris 32', 'Morris 34', 'Morris 36', 'Morris 42', 'Morris 45', 'Morris 45 (2000 on)', 'Morris 46', 'Morris 46 (2000 on)', 'Morris M36', 'Morris Justine');
CREATE TEMP TABLE p ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Morris Yachts' AND merged_into IS NULL) AS morris,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Chuck Paine' AND merged_into IS NULL) AS paine;
DO $$ BEGIN
  IF (SELECT count(*) FROM c) <> 10 OR (SELECT count(DISTINCT label) FROM c) <> 10 THEN RAISE EXCEPTION 'a Morris class is missing or doubled'; END IF;
  IF EXISTS (SELECT 1 FROM p WHERE num_nulls(morris, paine) > 0) THEN RAISE EXCEPTION 'Morris Yachts or Chuck Paine is missing'; END IF;
END $$;

-- 1. the two new classes: builder, designer, figures
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), n
  FROM p, c, LATERAL (VALUES (p.paine, c.id, 'designed', CASE c.label WHEN 'Morris 32' THEN 'his own sheet: chuckpaine.com/pdf/32MORRIS32.pdf' ELSE 'the Morris 46 is his design' END),
                             (c.id, p.morris, 'built_by', 'built by Morris Yachts')) z(f, t, rel, n)
 WHERE c.label IN ('Morris 32', 'Morris 46 (2000 on)')
   AND NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT c.id, a, v, 'computed', 'class_proxy', 'curator:bj', 'curator', 'proxy', 'accepted', 'curator:bj', now(), 'median of the boats registered with the U.S. Coast Guard'
  FROM c, (VALUES ('loa_ft', to_jsonb(32.4)), ('beam_ft', to_jsonb(10.4))) z(a, v)
 WHERE c.label = 'Morris 32' AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = c.id AND x.attribute = a AND x.recorded_to IS NULL);
--    the 46's later boats carry the 46's own facts, as every "(2000 on)" class does
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, accepted_at, multi_valued, note)
SELECT t.id, k.attribute, k.value, k.valid_period, k.source_id, k.locator, k.evidence_type, k.basis, 'curator:bj', k.asserted_kind, k.confidence, 'accepted', 'curator:bj', now(), now(), k.multi_valued,
       coalesce(k.note || ' · ', '') || 'copied from Morris 46'
  FROM c t, c o, core.claim k WHERE t.label = 'Morris 46 (2000 on)' AND o.label = 'Morris 46' AND k.entity_id = o.id AND k.recorded_to IS NULL AND k.status = 'accepted'
   AND k.attribute NOT IN ('design_era', 'hulls_built')
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = t.id AND x.attribute = k.attribute AND x.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, valid_period, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, accepted_at, note)
SELECT id, 'design_era', to_jsonb('modern'::text), daterange(current_date, NULL), 'curator_observed', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), now(), 'the 2000-on version of Morris 46'
  FROM c WHERE label = 'Morris 46 (2000 on)' AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = c.id AND x.attribute = 'design_era' AND x.recorded_to IS NULL);

-- 2. the boats that move
CREATE TEMP TABLE w (num text, hin text, was text, now_ text) ON COMMIT DROP;
INSERT INTO w SELECT unnest(ARRAY['973838','929155','959162','935217','971108','934144']), NULL, 'Morris 34', 'Morris 32';
INSERT INTO w VALUES (NULL, 'TMY32005D090', 'Morris 34', 'Morris 32');   -- TWO ROADS, Canadian registry
INSERT INTO w SELECT unnest(ARRAY['1037694','1038472','1054280','1063385','1074778','1079035','1078975']), NULL, 'Morris 45', 'Morris 46';
INSERT INTO w SELECT unnest(ARRAY['1090816','1098893','1108286','1129064','1133895','1138994','1172797','1245554','1192788']), NULL, 'Morris 45 (2000 on)', 'Morris 46 (2000 on)';
INSERT INTO w VALUES ('1192792', NULL, 'Morris 36', 'Morris M36'), ('1210102', NULL, 'Morris 36', 'Morris M36');
CREATE TEMP TABLE mv ON COMMIT DROP AS
SELECT DISTINCT r.rel_id, r.from_entity AS hull, w.was, w.now_, n.id AS new_id, r.source_id, r.locator
  FROM w JOIN c o ON o.label = w.was JOIN c n ON n.label = w.now_
  JOIN core.claim k ON k.recorded_to IS NULL AND k.status = 'accepted' AND ((k.attribute = 'official_number' AND k.value_text = w.num) OR (k.attribute = 'hin' AND k.value_text = w.hin))
  JOIN core.relationship r ON r.from_entity = k.entity_id AND r.to_entity = o.id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted';
DO $$ BEGIN
  IF (SELECT count(*) FROM mv) NOT IN (0, 25) THEN RAISE EXCEPTION 'expected 25 links to change, or none: %', (SELECT count(*) FROM mv); END IF;
  -- each one's hull number must say the class she goes to
  IF EXISTS (SELECT 1 FROM mv WHERE NOT EXISTS (SELECT 1 FROM core.claim k WHERE k.entity_id = mv.hull AND k.attribute IN ('hin', 'hull_no') AND k.recorded_to IS NULL AND k.status = 'accepted'
       AND k.value_text LIKE CASE WHEN now_ = 'Morris 32' THEN 'TMY32%' WHEN now_ LIKE 'Morris 46%' THEN 'TMY46%' ELSE 'TMY361%' END)) THEN RAISE EXCEPTION 'a hull number does not match'; END IF;
END $$;
UPDATE core.relationship r SET status = 'superseded', recorded_to = now(), decided_by = 'curator:bj', decided_at = now(),
       decision_reason = format('her hull number says %s, not %s: she had been filed by length', replace(mv.now_, ' (2000 on)', ''), replace(mv.was, ' (2000 on)', '')) FROM mv WHERE r.rel_id = mv.rel_id;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, new_id, 'instance_of_design', source_id, locator, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), 'class read from her hull number'
  FROM mv WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = hull AND x.to_entity = new_id AND x.rel_type = 'instance_of_design' AND x.recorded_to IS NULL AND x.status = 'accepted');
UPDATE core.entity e SET label = regexp_replace(e.label, '\((design to choose|Morris 45|Morris 36) ', '(' || replace(mv.now_, ' (2000 on)', '') || ' ') FROM mv WHERE e.entity_id = mv.hull;

-- 3. 29 Justines and 3 Morris 42s from the Coast Guard record
CREATE TEMP TABLE nb ON COMMIT DROP AS
SELECT gen_random_uuid() AS hull, c.id AS cls, c.label AS cls_label, v.*, s.source_id AS src
  FROM (SELECT 'Morris Justine' AS cls, unnest(ARRAY['672198','680973','685027','945390','690841','699972','694704','904567','916133','925607','676083','695626',
               '942125','943849','952314','958244','953691','961776','964484','967710','973672','976207','980504','980339','982730','982749','987447','1066111','1029348']) AS num
        UNION ALL SELECT 'Morris 42', unnest(ARRAY['1168291','1171174','1221400'])) z
  JOIN c ON c.label = z.cls
  JOIN bronze.uscg_vessel v ON v.official_number = z.num AND v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot)
  JOIN bronze.uscg_snapshot s ON s.snapshot = v.snapshot
 WHERE NOT EXISTS (SELECT 1 FROM core.claim k WHERE k.attribute = 'official_number' AND k.value_text = z.num AND k.recorded_to IS NULL AND k.status <> 'rejected');
DO $$ BEGIN
  IF (SELECT count(*) FROM nb) NOT IN (0, 32) THEN RAISE EXCEPTION 'expected 32 registry boats, or none: %', (SELECT count(*) FROM nb); END IF;
  IF EXISTS (SELECT 1 FROM nb WHERE cls_label = 'Morris Justine' AND NOT (length_ft BETWEEN 35.9 AND 36.4 AND breadth_ft BETWEEN 11.4 AND 11.7 AND build_year BETWEEN 1983 AND 1999)) THEN RAISE EXCEPTION 'a boat is not the size of a Justine'; END IF;
END $$;
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', format('%s (%s %s) [USCG %s]', vessel_name, cls_label, build_year, official_number), 'curator:bj' FROM nb;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, v, p, src, 'USCG VesselID ' || vessel_id, 'registry', 'registry', 'extractor:uscg-fleet-v1', 'agent', 'single_source', 'accepted', 'curator:bj', now(), 'Coast Guard record, snapshot ' || snapshot
  FROM nb, LATERAL (VALUES
    ('official_number', to_jsonb(official_number), '(,)'::daterange),
    ('name',        to_jsonb(vessel_name), daterange((snapshot || '-01')::date, NULL)),
    ('year_built',  to_jsonb(build_year),  '(,)'::daterange),
    ('hin',         to_jsonb(hin),         '(,)'::daterange),
    ('hull_no',     to_jsonb(hull_number), '(,)'::daterange),
    ('call_sign',   to_jsonb(call_sign),   '(,)'::daterange),
    ('home_port',   to_jsonb(hailing_port || ', ' || hailing_port_state), daterange((snapshot || '-01')::date, NULL)),
    ('uscg_status', to_jsonb('documented'::text), daterange((snapshot || '-01')::date, NULL))) f(a, v, p)
 WHERE v IS NOT NULL AND v <> '""'::jsonb;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, src, 'USCG VesselID ' || vessel_id, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(),
       CASE WHEN coalesce(nullif(hin, ''), nullif(hull_number, '')) IS NULL THEN 'class read from her builder, year, length and beam' ELSE 'class read from her hull number' END
  FROM nb, p, LATERAL (VALUES (cls, 'instance_of_design'), (p.morris, 'hull_built_by')) l(t, rel);

-- 4. "14 built" cannot stand: sixteen Morris 46s are on the registry
UPDATE core.claim k SET status = 'superseded', recorded_to = now(), decided_by = 'curator:bj', decided_at = now(), decision_reason = 'sixteen are on the Coast Guard record, with hull numbers up to 20'
  FROM c WHERE c.label = 'Morris 46' AND k.entity_id = c.id AND k.attribute = 'hulls_built' AND k.value_num = 14 AND k.recorded_to IS NULL;

-- 5. the registry's length groups, so the next import files them right
UPDATE ref.design_cluster g SET design_id = c.id, model_name = c.label, decided_by = 'curator:bj', decided_at = now() FROM c
 WHERE g.builder = 'Morris Yachts' AND g.design_id IS DISTINCT FROM c.id AND ((g.length_ft IN (32, 33) AND c.label = 'Morris 32') OR (g.length_ft = 46 AND c.label = 'Morris 46'));
UPDATE ref.design_cluster g SET design_id = c.id, model_name = c.label, year_max = 1999, median_len = 36.2, median_beam = 11.6, decided_by = 'curator:bj', decided_at = now() FROM c
 WHERE g.builder = 'Morris Yachts' AND g.length_ft = 36 AND g.year_min = 0 AND c.label = 'Morris Justine' AND g.year_max <> 1999;
INSERT INTO ref.design_cluster (builder, length_ft, median_len, median_beam, boats, source, status, model_name, design_id, decided_by, decided_at, year_min)
SELECT 'Morris Yachts', 36, 36.1, 10.1, 48, 'split at 2000 (Dec 13 2026)', 'sail', label, id, 'curator:bj', now(), 2000 FROM c WHERE label = 'Morris M36'
ON CONFLICT (builder, length_ft, year_min) DO NOTHING;

SELECT (SELECT count(*) FROM mv) AS moved, (SELECT count(*) FROM nb) AS added;
SELECT c.label AS class, count(h.*) AS boats, string_agg(split_part(h.label, ' (', 1), ', ' ORDER BY h.label) AS names
  FROM c LEFT JOIN core.relationship r ON r.to_entity = c.id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted'
  LEFT JOIN core.entity h ON h.entity_id = r.from_entity AND h.merged_into IS NULL GROUP BY 1 ORDER BY 1;
COMMIT;
