-- The Nala Project: migration 87 (BJ Dec 3 2026).
-- 1. Hallberg-Rassy and Baltic classes named from the Coast Guard size groups: "straight forward by length"; Baltic also builds custom, so
--    "some might be odd: flag those for curation". Odd ones stay undecided ('new') on the console's Catalog tab, off the pages.
--    Hallberg-Rassy years and hull lengths are the builder's own list (hallberg-rassy.com/yachts/previous-models). Adds no boats.
-- 2. "Leonardo Eagle is a sailboat" (corrects migration 61). Rustler and Spirit stay in "even if empty".
-- 3. Videos and links on a builder or class page.
CREATE TEMP TABLE g (builder text, ft int, y0 int, y1 int, model text) ON COMMIT DROP;   -- model NULL: for curation
INSERT INTO g VALUES
 ('Hallberg-Rassy', 35, 0,    1978, 'Hallberg-Rassy Rasmus 35'), ('Hallberg-Rassy', 35, 1979, 1991, 'Hallberg-Rassy 352'),
 ('Hallberg-Rassy', 37, 0,    1988, NULL), ('Hallberg-Rassy', 37, 1989, 2002, 'Hallberg-Rassy 36'), ('Hallberg-Rassy', 37, 2003, 2003, NULL),
 ('Hallberg-Rassy', 37, 2004, 2008, 'Hallberg-Rassy 37'), ('Hallberg-Rassy', 37, 2009, 9999, NULL),
 ('Hallberg-Rassy', 40, 0,    1990, NULL), ('Hallberg-Rassy', 40, 1991, 2003, 'Hallberg-Rassy 39'),
 ('Hallberg-Rassy', 41, 0,    1981, 'Hallberg-Rassy 41'), ('Hallberg-Rassy', 41, 2002, 2018, 'Hallberg-Rassy 40'),
 ('Hallberg-Rassy', 42, 0,    1989, 'Hallberg-Rassy 42E'), ('Hallberg-Rassy', 43, 1990, 2001, 'Hallberg-Rassy 42F'),
 ('Hallberg-Rassy', 45, 0,    2000, NULL), ('Hallberg-Rassy', 45, 2001, 2016, 'Hallberg-Rassy 43'),
 ('Hallberg-Rassy', 48, 1995, 2005, 'Hallberg-Rassy 46'), ('Hallberg-Rassy', 49, 0, 1994, 'Hallberg-Rassy 49'),
 ('Hallberg-Rassy', 49, 1995, 2005, 'Hallberg-Rassy 46'), ('Hallberg-Rassy', 49, 2006, 2020, 'Hallberg-Rassy 48'),
 ('Hallberg-Rassy', 54, 1992, 2006, 'Hallberg-Rassy 53'),
 ('Baltic Yachts', 35, 0, 9999, 'Baltic 35'), ('Baltic Yachts', 37, 0, 9999, 'Baltic 37'), ('Baltic Yachts', 38, 1982, 1986, 'Baltic 38 DP'),
 ('Baltic Yachts', 39, 0, 1983, 'Baltic 39'), ('Baltic Yachts', 39, 1984, 9999, NULL), ('Baltic Yachts', 42, 0, 9999, 'Baltic 42 DP'),
 ('Baltic Yachts', 43, 0, 9999, 'Baltic 43'), ('Baltic Yachts', 48, 0, 1988, 'Baltic 48 DP'), ('Baltic Yachts', 48, 1989, 9999, NULL);

-- BJ's own decisions, if he made any meanwhile, win: only builder lengths still wholly undecided are touched
DELETE FROM g WHERE NOT EXISTS (SELECT 1 FROM ref.design_cluster c WHERE c.builder = g.builder AND c.length_ft = g.ft)
   OR EXISTS (SELECT 1 FROM ref.design_cluster c WHERE c.builder = g.builder AND c.length_ft = g.ft AND (c.status <> 'new' OR c.year_min > 0 OR c.year_max < 9999));

INSERT INTO core.entity (entity_type, label, created_by)
SELECT DISTINCT 'design', model, 'migration:87' FROM g WHERE model IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'design' AND e.merged_into IS NULL AND lower(e.label) = lower(g.model));

-- the registry's boats of these builders, as the catalog counts them
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT t.builder, round(u.length_ft)::int AS ft, u.build_year AS y, u.length_ft, u.breadth_ft, u.vessel_name
  FROM bronze.uscg_vessel u
  JOIN (VALUES ('Hallberg-Rassy', 'HALLBERGRASS'), ('Baltic Yachts', 'BALTICYACHT')) t(builder, key)
    ON regexp_replace(upper(coalesce(u.builder, '') || coalesce(u.shipyard, '')), '[^A-Z0-9]', '', 'g') LIKE '%' || t.key || '%'
 WHERE u.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot) AND u.length_ft BETWEEN 20 AND 120;

CREATE TEMP TABLE n ON COMMIT DROP AS
SELECT g.*, (SELECT e.entity_id FROM core.entity e WHERE e.entity_type = 'design' AND e.merged_into IS NULL AND lower(e.label) = lower(g.model) LIMIT 1) AS did,
       count(b.builder)::int AS boats, percentile_cont(.5) WITHIN GROUP (ORDER BY b.length_ft)::numeric AS len,
       percentile_cont(.5) WITHIN GROUP (ORDER BY b.breadth_ft)::numeric AS beam, min(b.y) AS yf, max(b.y) AS yt,
       array_to_string((array_agg(b.vessel_name ORDER BY b.y) FILTER (WHERE b.vessel_name IS NOT NULL))[1:5], ', ') AS ex
  FROM g LEFT JOIN b ON b.builder = g.builder AND b.ft = g.ft AND coalesce(b.y, 0) BETWEEN g.y0 AND g.y1
 GROUP BY g.builder, g.ft, g.y0, g.y1, g.model;

DELETE FROM ref.design_cluster c USING (SELECT DISTINCT builder, ft FROM n) x WHERE c.builder = x.builder AND c.length_ft = x.ft;
INSERT INTO ref.design_cluster (builder, length_ft, year_min, year_max, boats, median_len, median_beam, year_from, year_to, examples, source, status, model_name, design_id, decided_by, decided_at)
SELECT builder, ft, y0, y1, boats, round(len, 1), round(beam, 1), yf, yt, ex,
       CASE WHEN model IS NULL THEN 'USCG, odd for her length: for curation (migration 87)' ELSE 'USCG, migration 87' END,
       CASE WHEN model IS NULL THEN 'new' ELSE 'sail' END, model, did, CASE WHEN model IS NOT NULL THEN 'migration:87' END, CASE WHEN model IS NOT NULL THEN now() END
  FROM n WHERE boats > 0;
-- Baltics at lengths with no group of three: perhaps custom, one row each length, for curation
INSERT INTO ref.design_cluster (builder, length_ft, boats, median_len, median_beam, year_from, year_to, examples, source, status)
SELECT builder, ft, count(*), round(percentile_cont(.5) WITHIN GROUP (ORDER BY length_ft)::numeric, 1), round(percentile_cont(.5) WITHIN GROUP (ORDER BY breadth_ft)::numeric, 1),
       min(y), max(y), string_agg(vessel_name, ', ' ORDER BY y), 'USCG, perhaps custom: for curation (migration 87)', 'new'
  FROM b WHERE builder = 'Baltic Yachts' AND ft >= 35 AND NOT EXISTS (SELECT 1 FROM ref.design_cluster c WHERE c.builder = b.builder AND c.length_ft = b.ft)
 GROUP BY builder, ft;

INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT DISTINCT n.did, f.a, to_jsonb(f.v), 'curator_observed', 'migration:87', 'curator', 'curator_observed', 'accepted', 'migration:87', now(), 'catalog group named by length (BJ Dec 3 2026)', now()
  FROM n CROSS JOIN LATERAL (VALUES ('vessel_type', 'sail'), ('design_name', n.model), ('brand', CASE n.builder WHEN 'Baltic Yachts' THEN 'Baltic' ELSE n.builder END)) f(a, v)
 WHERE n.did IS NOT NULL AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = n.did AND c.attribute = f.a AND c.recorded_to IS NULL AND c.status <> 'rejected');
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT DISTINCT n.did, p.entity_id, 'built_by', 'migration:87', 'curator', 'curator_observed', 'accepted', 'migration:87', now(), 'catalog group named by length (BJ Dec 3 2026)'
  FROM n JOIN core.entity p ON p.entity_type = 'party' AND p.label = n.builder AND p.merged_into IS NULL
 WHERE n.did IS NOT NULL AND NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = n.did AND r.to_entity = p.entity_id AND r.rel_type = 'built_by' AND r.recorded_to IS NULL AND r.status <> 'rejected');

-- 2. builders
DELETE FROM ref.power_builder WHERE spelling::text IN ('Leonardo Yachts', 'Leonardo Eagle');
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'T2B-' || v.p, 'builder', v.u, v.p || ' (home page)', v.p, 'YELLOW_OK', now()
  FROM (VALUES ('Leonardo Yachts', 'https://www.leonardoyachts.com/'), ('Rustler Yachts', 'https://www.rustleryachts.com/'), ('Spirit Yachts', 'https://www.spirityachts.com/')) v(p, u)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source s WHERE s.url = v.u);
CREATE TEMP TABLE pf ON COMMIT DROP AS
SELECT e.entity_id AS pid, f.a, f.v, (SELECT min(s.source_id::text) FROM bronze.source s WHERE s.url = v.u) AS src
  FROM (VALUES ('Leonardo Yachts', 'https://www.leonardoyachts.com/', 'The Netherlands'), ('Rustler Yachts', 'https://www.rustleryachts.com/', 'Falmouth, Cornwall, England'),
               ('Spirit Yachts', 'https://www.spirityachts.com/', 'Ipswich, England')) v(p, u, loc)
  JOIN core.entity e ON e.entity_type = 'party' AND e.label = v.p AND e.merged_into IS NULL
  CROSS JOIN LATERAL (VALUES ('party_role', 'builder'), ('party_status', 'active'), ('location', v.loc), ('website', v.u)) f(a, v);
UPDATE core.claim c SET status = 'accepted', decided_by = 'migration:87', decided_at = now(), accepted_at = now(), decision_reason = 'BJ Dec 3 2026: keep in; read on the builder''s site'
  FROM pf WHERE c.entity_id = pf.pid AND c.attribute = pf.a AND c.value_text = pf.v AND c.status = 'proposed' AND c.recorded_to IS NULL;
INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, source_id)
SELECT pf.pid, pf.a, to_jsonb(pf.v), 'curator_observed', 'migration:87', 'curator', 'single_source', 'accepted', 'migration:87', now(), 'BJ Dec 3 2026: keep in; read on the builder''s site', now(), s.source_id
  FROM pf JOIN bronze.source s ON s.source_id::text = pf.src
 WHERE NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = pf.pid AND c.attribute = pf.a AND c.status = 'accepted' AND c.recorded_to IS NULL);

-- 3. videos and links on a builder or class page
CREATE TABLE gold.entity_video (
    entity_id uuid NOT NULL REFERENCES core.entity(entity_id),
    url       text NOT NULL CHECK (url ~ '^https://'),
    channel   text NOT NULL,
    title     text NOT NULL,
    sort      int NOT NULL DEFAULT 0,
    added_at  timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (entity_id, url)
);
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'nala_web') THEN GRANT SELECT ON gold.entity_video TO nala_web; END IF;
END $$;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, v.u, v.ch, v.t, v.s
  FROM (VALUES
   ('party', 'Shannon Yachts', 'https://www.shannonyachts.com/history1.html', 'Shannon Yachts', 'Shannon''s history', 1),
   ('party', 'Shannon Yachts', 'https://shannonyachts.com/brokerage/', 'Shannon Yachts', 'Shannon''s brokerage', 2),
   ('party', 'Shannon Yachts', 'https://www.youtube.com/watch?v=XGVyCP8FV-4', 'Shannon Boat Company', 'Meet Walt Schulz, President of Shannon Boat Company', 3),
   ('party', 'Shannon Yachts', 'https://www.youtube.com/watch?v=T_13Q2CaFAU', 'Yacht Hunters', 'A $10,000 boat is pure joy for legendary boat builder, Walter Schulz (EP03)', 4),
   ('party', 'Shannon Yachts', 'https://www.youtube.com/watch?v=3z3aTeZ-FsI', 'Yacht Hunters', 'The last Shannon sailboat ever, with Walter Schulz (EP129)', 5),
   ('design', 'Shannon 43', 'https://www.youtube.com/watch?v=_oF5fhJLC4w', 'Yacht Hunters', 'A Captain Q favorite: Shannon 43 cutter (EP54)', 1)) v(et, l, u, ch, t, s)
  JOIN core.entity e ON e.entity_type = v.et AND e.label = v.l AND e.merged_into IS NULL;
