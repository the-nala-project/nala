-- BJ Dec 12 2026: the Lyman-Morse Seguins. "One class" = the 44 and 46 are one hull form (S&S design 2396, transom differs).
--   Lyman-Morse 46            renamed  Lyman-Morse Seguin 44/46   + ALETHEIA, LARK (from 45) + HOBNOB, ALERT, FIDELIS (Coast Guard file)
--   Lyman-Morse 40            splits   Lyman-Morse Seguin 40      FLIRT, NICHE, ASTRAL WEEKS, MISCHIEF; GRAY WOLF stays on the 40
--   Lyman-Morse 49            renamed  Lyman-Morse Seguin 49      + INISHARON (from 52)
-- Pending, NOT loaded: designer of the 40 (Craig V. Walters per three directories) and of the 49; hull 49-02 NARNIA; ANDI (a 48).
-- MINKE and GRAY WOLF stay where they are: nothing shows they are Seguins. No boat and no class is removed. Rerunnable.
-- Old addresses /class/lyman-morse-46 and -49 keep working through RENAMED in code/console/src/public.rs: release that code first.
\set ON_ERROR_STOP on
BEGIN;

-- 1. the classes (same ids, new names) and the new Seguin 40
UPDATE core.entity SET label = 'Lyman-Morse Seguin 44/46' WHERE entity_type = 'design' AND merged_into IS NULL AND label = 'Lyman-Morse 46';
UPDATE core.entity SET label = 'Lyman-Morse Seguin 49'    WHERE entity_type = 'design' AND merged_into IS NULL AND label = 'Lyman-Morse 49';
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', 'Lyman-Morse Seguin 40', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'design' AND label = 'Lyman-Morse Seguin 40' AND merged_into IS NULL);

CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT max(entity_id::text) FILTER (WHERE entity_type = 'design' AND label = 'Lyman-Morse Seguin 44/46')::uuid s46,
       max(entity_id::text) FILTER (WHERE entity_type = 'design' AND label = 'Lyman-Morse Seguin 40')::uuid s40,
       max(entity_id::text) FILTER (WHERE entity_type = 'design' AND label = 'Lyman-Morse Seguin 49')::uuid s49,
       max(entity_id::text) FILTER (WHERE entity_type = 'design' AND label = 'Lyman-Morse 40')::uuid lm40,
       max(entity_id::text) FILTER (WHERE entity_type = 'design' AND label = 'Lyman-Morse 45')::uuid lm45,
       max(entity_id::text) FILTER (WHERE entity_type = 'party' AND label = 'Lyman-Morse')::uuid yard,
       max(entity_id::text) FILTER (WHERE entity_type = 'party' AND label = 'Sparkman & Stephens')::uuid ss
  FROM core.entity WHERE merged_into IS NULL;
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM k WHERE num_nulls(s46, s40, s49, lm40, lm45, yard, ss) > 0) THEN RAISE EXCEPTION 'a class or a party is missing'; END IF;
END $$;

-- 2. who drew them, who built them
CREATE TEMP TABLE lk ON COMMIT DROP AS
SELECT ss AS f, s46 AS t, 'designed' AS rel, 'BJ Dec 12 2026: the Seguin 44/46 is a Sparkman & Stephens design (design 2396)' AS note FROM k
UNION ALL SELECT s40, yard, 'built_by', 'BJ Dec 12 2026: Seguin 40, built by Lyman-Morse' FROM k;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), note FROM lk
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT s40, a, v, 'computed', 'class_proxy', 'computed:class_figures', 'system', 'proxy', 'accepted', 'curator:bj', now(),
       'median of 4 boats registered with the U.S. Coast Guard'
  FROM k, (VALUES ('loa_ft', to_jsonb(39.7)), ('beam_ft', to_jsonb(12.2))) z(a, v)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = s40 AND c.attribute = a AND c.recorded_to IS NULL);

-- 3. three Seguins in the Coast Guard file that had no page
CREATE TEMP TABLE nb ON COMMIT DROP AS
SELECT gen_random_uuid() AS hull, v.*, s.source_id AS src,
       'Seguin hull ' || z.no || ': hull number in the Coast Guard file and the yard''s list, snapshot ' || v.snapshot AS why
  FROM (VALUES ('637915', '01'), ('680907', '05'), ('662105', '08')) z(o, no)
  JOIN bronze.uscg_vessel v ON v.official_number = z.o
  JOIN bronze.uscg_snapshot s ON s.snapshot = v.snapshot
 WHERE v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot)
   AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.attribute = 'official_number' AND c.value_text = z.o AND c.recorded_to IS NULL AND c.status <> 'rejected');
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', vessel_name || ' (Lyman-Morse Seguin 44/46 ' || build_year || ') [USCG ' || official_number || ']', 'curator:bj' FROM nb;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, v, p, src, 'USCG VesselID ' || vessel_id, 'registry', 'registry', 'extractor:uscg-fleet-v1', 'agent', 'single_source', 'accepted', 'curator:bj', now(), why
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
SELECT hull, t, rel, src, 'USCG VesselID ' || vessel_id, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), why
  FROM nb, k, LATERAL (VALUES (s46, 'instance_of_design'), (yard, 'hull_built_by')) l(t, rel);

-- 4. seven boats move to their Seguin class, picked by official number
CREATE TEMP TABLE mv ON COMMIT DROP AS
SELECT DISTINCT c.entity_id AS hull, z.t
  FROM k CROSS JOIN LATERAL (VALUES ('638496', s46), ('938464', s46),                              -- ALETHEIA LARK
                          ('699019', s40), ('916562', s40), ('902153', s40), ('698336', s40),      -- FLIRT NICHE ASTRAL WEEKS MISCHIEF
                          ('961752', s49)) z(o, t)                                                 -- INISHARON
  JOIN core.claim c ON c.attribute = 'official_number' AND c.value_text = z.o AND c.recorded_to IS NULL AND c.status <> 'rejected'
  JOIN core.entity e ON e.entity_id = c.entity_id AND e.entity_type = 'hull' AND e.merged_into IS NULL;
UPDATE core.relationship r SET recorded_to = now() FROM mv
 WHERE r.from_entity = mv.hull AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.to_entity <> mv.t;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, 'instance_of_design', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(),
       'BJ Dec 12 2026: a Lyman-Morse Seguin; was on the class of her registered length'
  FROM mv WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = hull AND x.to_entity = t
                               AND x.rel_type = 'instance_of_design' AND x.recorded_to IS NULL);
-- each boat's own label names her class
UPDATE core.entity h SET label = regexp_replace(h.label, '\(Lyman-Morse (40|45|46|49|52) (\d{4})\)', '(' || d.label || ' \2)')
  FROM core.relationship r JOIN core.entity d ON d.entity_id = r.to_entity, k
 WHERE r.from_entity = h.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.to_entity IN (s46, s40, s49)
   AND h.label ~ '\(Lyman-Morse (40|45|46|49|52) \d{4}\)';

-- 5. the registry's size groups: Seguin years end at 1990, so a later boat of the same length never lands on a Seguin
UPDATE ref.design_cluster c SET design_id = z.d, model_name = z.m, year_max = 1990, decided_by = 'curator:bj', decided_at = now()
  FROM k CROSS JOIN LATERAL (VALUES (40, s40, 'Lyman-Morse Seguin 40'), (45, s46, 'Lyman-Morse Seguin 44/46'),
                          (46, s46, 'Lyman-Morse Seguin 44/46'), (49, s49, 'Lyman-Morse Seguin 49')) z(len, d, m)
 WHERE c.builder = 'Lyman-Morse' AND c.length_ft = z.len AND c.year_min = 0 AND (c.design_id, c.year_max) IS DISTINCT FROM (z.d, 1990);
INSERT INTO ref.design_cluster (builder, length_ft, median_len, median_beam, boats, source, status, model_name, design_id, decided_by, decided_at, year_min)
SELECT 'Lyman-Morse', z.len, z.l, z.b, 1, 'split at 1991, Seguins before (Dec 12 2026)', 'sail', z.m, z.d, 'curator:bj', now(), 1991
  FROM k CROSS JOIN LATERAL (VALUES (40, 40.0, 12.0, 'Lyman-Morse 40', lm40), (45, 44.2, 12.8, 'Lyman-Morse 45', lm45)) z(len, l, b, m, d)
ON CONFLICT (builder, length_ft, year_min) DO NOTHING;

SELECT d.label, count(*) AS boats, string_agg(split_part(h.label, ' (', 1), ', ' ORDER BY h.label) AS names
  FROM core.relationship r JOIN core.entity d ON d.entity_id = r.to_entity JOIN core.entity h ON h.entity_id = r.from_entity
 WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted'
   AND (d.label LIKE 'Lyman-Morse Seguin%' OR d.label IN ('Lyman-Morse 40', 'Lyman-Morse 45', 'Lyman-Morse 46', 'Lyman-Morse 49', 'Lyman-Morse 52'))
 GROUP BY 1 ORDER BY 1;
COMMIT;
