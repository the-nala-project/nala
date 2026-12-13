-- BJ Dec 12 2026: "yes def add her" (NEW LIFE), "yes build it". Decision 84: Tartan 34C only, not the 1984 Tartan 34 or the 3400.
-- Through mutate.sh. Adds only (one size-group row, skipped by the size rule, becomes the class); rerunnable.
-- Boats: every boat in the Coast Guard file built 1967-1979 that NAMES Tartan or Douglass & McLeod as builder, or carries a
-- TAR34 hull number, and measures 33.9-34.6 ft.
-- Held back, NOT loaded (tartan34c_pending.md): same-size boats with no builder named, and JESSICA 541988.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label IN ('Tartan Marine', 'Sparkman & Stephens') AND merged_into IS NULL) <> 2
  THEN RAISE EXCEPTION 'Tartan Marine or Sparkman & Stephens is missing or doubled'; END IF;
END $$;

-- 1. the size exception, for this one model
INSERT INTO ref.admission_exception (model, reason)
SELECT 'Tartan 34C', 'decision 84 (BJ Dec 2026): the S&S Tartan 34C only, exempt from the 35 ft rule'
 WHERE NOT EXISTS (SELECT 1 FROM ref.admission_exception WHERE model = 'Tartan 34C');

-- 2. the class
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'WIKI-T34C', 'press', 'https://en.wikipedia.org/wiki/Tartan_34_C', 'Tartan 34 C', 'Wikipedia', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = 'https://en.wikipedia.org/wiki/Tartan_34_C');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', 'Tartan 34C', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'design' AND label = 'Tartan 34C' AND merged_into IS NULL);
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT max(entity_id::text) FILTER (WHERE entity_type = 'design' AND label = 'Tartan 34C')::uuid c,
       max(entity_id::text) FILTER (WHERE entity_type = 'party' AND label = 'Tartan Marine')::uuid yard,
       max(entity_id::text) FILTER (WHERE entity_type = 'party' AND label = 'Sparkman & Stephens')::uuid sns,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://en.wikipedia.org/wiki/Tartan_34_C') src
  FROM core.entity WHERE merged_into IS NULL;
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT c, a, v, src, 'designed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'published figures, Tartan 34C Dec 12 2026', now()
  FROM k CROSS JOIN (VALUES
    ('vessel_type', '"sail"'::jsonb), ('hull_material', '"Fiberglass"'), ('brand', '"Tartan"'), ('design_name', '"Tartan 34C"'),
    ('design_number', '"1904"'), ('design_year', '1968'), ('loa_ft', '34.42'), ('lwl_ft', '25'), ('beam_ft', '10.17'),
    ('draft_max_ft', '8.33'), ('draft_min_ft', '3.92'), ('displacement_lb', '11200'),
    ('keel_type', '"Stub keel with centerboard"'), ('hulls_built', '525')) f(a, v)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = c AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, src, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Tartan 34C, S&S design 1904'
  FROM k CROSS JOIN LATERAL (VALUES (sns, c, 'designed'), (c, yard, 'built_by')) z(f, t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);

-- 3. the boats
CREATE TEMP TABLE nb ON COMMIT DROP AS
SELECT gen_random_uuid() AS hull, v.*, s.source_id AS usrc,
       'Tartan 34C by builder, size and year in the Coast Guard file, snapshot ' || v.snapshot AS why
  FROM bronze.uscg_vessel v JOIN bronze.uscg_snapshot s ON s.snapshot = v.snapshot
 WHERE v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot) AND v.official_number IS NOT NULL
   AND v.build_year BETWEEN 1967 AND 1979 AND v.length_ft BETWEEN 33.9 AND 34.6
   AND (v.builder ~* '(tartan|^doug.*mc ?leo[dn])' OR v.hin ~ '^TAR ?34')
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.attribute = 'official_number' AND x.value_text = v.official_number
                      AND x.recorded_to IS NULL AND x.status <> 'rejected');
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', coalesce(vessel_name, '(no name)') || ' (Tartan 34C ' || build_year || ') [USCG ' || official_number || ']', 'curator:bj' FROM nb;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, v, p, usrc, 'USCG VesselID ' || vessel_id, 'registry', 'registry', 'extractor:uscg-fleet-v1', 'agent', 'single_source', 'accepted', 'curator:bj', now(), why
  FROM nb, LATERAL (VALUES
    ('official_number', to_jsonb(official_number), '(,)'::daterange),
    ('name',        to_jsonb(vessel_name), daterange((snapshot || '-01')::date, NULL)),
    ('year_built',  to_jsonb(build_year),  '(,)'::daterange),
    ('hin',         to_jsonb(CASE WHEN hin ~ '^TAR' THEN hin WHEN hull_number ~ '^TAR' THEN hull_number END), '(,)'::daterange),
    ('hull_no',     to_jsonb(CASE WHEN hull_number ~ '^[0-9]{1,3}$' AND official_number <> '538118' THEN ltrim(hull_number, '0') END), '(,)'::daterange),
    ('call_sign',   to_jsonb(call_sign),   '(,)'::daterange),
    ('home_port',   to_jsonb(hailing_port || ', ' || hailing_port_state), daterange((snapshot || '-01')::date, NULL)),
    ('uscg_status', to_jsonb('documented'::text), daterange((snapshot || '-01')::date, NULL))) f(a, v, p)
 WHERE v IS NOT NULL;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, usrc, 'USCG VesselID ' || vessel_id, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), why
  FROM nb, k, LATERAL (VALUES (c, 'instance_of_design'), (yard, 'hull_built_by')) l(t, rel);

-- 4. the registry's size group: 1967-1979 is the 34C; later 34s stay skipped by the size rule
UPDATE ref.design_cluster g SET status = 'sail', model_name = 'Tartan 34C', design_id = k.c, year_max = 1979, decided_by = 'curator:bj', decided_at = now()
  FROM k WHERE g.builder = 'Tartan Marine' AND g.length_ft = 34 AND g.year_min = 0 AND g.design_id IS NULL AND g.decided_by = 'rule:size';
INSERT INTO ref.design_cluster (builder, length_ft, year_min, year_max, boats, median_len, median_beam, year_from, year_to, source, status, decided_by, decided_at)
SELECT 'Tartan Marine', 34, 1980, 9999, count(*)::int, 34.4, 11, min(build_year), max(build_year), 'USCG, Tartan 34C split (Dec 12 2026)', 'skip', 'rule:size', now()
  FROM bronze.uscg_vessel WHERE snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot) AND builder ~* 'tartan'
   AND length_ft BETWEEN 33.5 AND 34.49 AND build_year >= 1980
ON CONFLICT (builder, length_ft, year_min) DO NOTHING;

-- 5. NEW LIFE's video: on her own page and the class page
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT c, 'https://www.youtube.com/watch?v=GTrPBywA8JY', 'Tom Hickey', '1969 Tartan 34C', 1 FROM k ON CONFLICT DO NOTHING;
INSERT INTO gold.hull_video (hull_id, url, channel, title, published, note)
SELECT entity_id, 'https://www.youtube.com/watch?v=GTrPBywA8JY', 'Tom Hickey', '1969 Tartan 34C', '2025-08-16', 'BJ Dec 12 2026'
  FROM core.claim WHERE attribute = 'official_number' AND value_text = '519789' AND recorded_to IS NULL AND status <> 'rejected'
ON CONFLICT DO NOTHING;

SELECT v.vessel_name, v.official_number, v.build_year, coalesce(v.hull_number, v.hin) AS hull_on_file, v.length_ft, v.breadth_ft, v.depth_ft, v.builder
  FROM k JOIN core.relationship r ON r.to_entity = k.c AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL
  JOIN core.claim o ON o.entity_id = r.from_entity AND o.attribute = 'official_number' AND o.recorded_to IS NULL
  JOIN bronze.uscg_vessel v ON v.official_number = o.value_text AND v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot)
 ORDER BY v.build_year, v.vessel_name;
SELECT (SELECT count(*) FROM gold.entity_video v, k WHERE v.entity_id = k.c) AS class_videos,
       (SELECT count(*) FROM gold.hull_video WHERE url LIKE '%GTrPBywA8JY') AS boat_videos;
COMMIT;
