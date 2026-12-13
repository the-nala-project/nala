-- BJ Dec 13 2026: "Yes, make them". Mason 43 and Mason 44 as their own classes, with the films he sent. Rerunnable; nothing is deleted.
-- The Masons were filed as "Ta Shing 44", after the yard: every boat there is 43.5-43.9 x 12.1-12.4 ft, a Mason. That class becomes Mason 44 (same record, new name);
-- the boats whose hull number reads 43, or that were built before the 44 came out (1985), move to the new Mason 43.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label IN ('Ta Shing 44', 'Mason 44') AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected exactly one of Ta Shing 44 / Mason 44'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Ta Shing' AND merged_into IS NULL) <> 1 THEN RAISE EXCEPTION 'Ta Shing missing or doubled'; END IF;
END $$;

-- 1. sources, designer, classes
CREATE TEMP TABLE s (tag text, url text, title text, pub text) ON COMMIT DROP;
INSERT INTO s VALUES
  ('SC-MASON43', 'https://www.sailboat-cruising.com/Mason-43.html', 'The Mason 43 Sailboat', 'Sailboat Cruising'),
  ('KI-MASON44', 'https://www.keelindex.com/boat/mason-44', 'Mason 44', 'Keel Index');
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT tag, 'class_data', url, title, pub, 'YELLOW_OK', now() FROM s WHERE NOT EXISTS (SELECT 1 FROM bronze.source b WHERE b.url = s.url);
UPDATE core.entity SET label = 'Mason 44' WHERE entity_type = 'design' AND label = 'Ta Shing 44' AND merged_into IS NULL;
INSERT INTO core.entity (entity_type, label, created_by)
SELECT t, l, 'curator:bj' FROM (VALUES ('party', 'Al Mason'), ('design', 'Mason 43')) v(t, l)
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = t AND e.label = l AND e.merged_into IS NULL);
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Mason 43' AND merged_into IS NULL) AS c43,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Mason 44' AND merged_into IS NULL) AS c44,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Ta Shing' AND merged_into IS NULL) AS yard,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Al Mason' AND merged_into IS NULL) AS am,
       (SELECT min(b.source_id) FROM bronze.source b JOIN s USING (url) WHERE s.tag = 'SC-MASON43') AS s43,
       (SELECT min(b.source_id) FROM bronze.source b JOIN s USING (url) WHERE s.tag = 'KI-MASON44') AS s44;
-- the 44's length and beam were medians of the mixed group: published figures take over
UPDATE core.claim c SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = 'curator:bj', decided_at = clock_timestamp(),
       decision_reason = 'median of Mason 43s and 44s together; published figure used'
  FROM k WHERE c.entity_id = k.c44 AND c.attribute IN ('loa_ft', 'beam_ft') AND c.basis = 'class_proxy' AND c.recorded_to IS NULL;
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT e, a, v, src, b, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Mason 43 and 44, BJ Dec 13 2026', now()
  FROM k CROSS JOIN LATERAL (VALUES
    (am, 'party_name', '"Al Mason"'::jsonb, s43, NULL), (am, 'party_role', '"naval_architect"', s43, NULL),
    (c43, 'design_name', '"Mason 43"', s43, 'designed'), (c43, 'brand', '"Mason"', s43, 'designed'), (c43, 'vessel_type', '"sail"', s43, 'designed'),
    (c43, 'hull_material', '"Fiberglass"', s43, 'designed'), (c43, 'design_year', '1978', s43, 'designed'), (c43, 'loa_ft', '43.83', s43, 'designed'),
    (c43, 'lwl_ft', '31.25', s43, 'designed'), (c43, 'beam_ft', '12.33', s43, 'designed'), (c43, 'draft_max_ft', '6.25', s43, 'designed'), (c43, 'displacement_lb', '25000', s43, 'designed'),
    (c44, 'design_name', '"Mason 44"', s44, 'designed'), (c44, 'brand', '"Mason"', s44, 'designed'), (c44, 'vessel_type', '"sail"', s44, 'designed'),
    (c44, 'hull_material', '"Fiberglass"', s44, 'designed'), (c44, 'design_year', '1985', s44, 'designed'), (c44, 'loa_ft', '43.92', s44, 'designed'),
    (c44, 'lwl_ft', '31.75', s44, 'designed'), (c44, 'beam_ft', '12.25', s44, 'designed'), (c44, 'draft_max_ft', '6.25', s44, 'designed'), (c44, 'displacement_lb', '27400', s44, 'designed')
  ) f(e, a, v, src, b)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL AND x.status = 'accepted');
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, src, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Mason 43 and 44: drawn by Al Mason, built by Ta Shing'
  FROM k CROSS JOIN LATERAL (VALUES (am, c43, 'designed', s43), (am, c44, 'designed', s44), (c43, yard, 'built_by', s43), (c44, yard, 'built_by', s44)) z(f, t, rel, src)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
-- the size rule that filed them can't tell a 43 from a 44: the next ones go to curation
UPDATE ref.design_cluster SET design_id = NULL FROM k WHERE design_id = k.c44;

-- 2. the boats on file: which are 43s
CREATE TEMP TABLE onclass ON COMMIT DROP AS
SELECT x.*, CASE WHEN x.hn ~ '^(PAI44|PA144)' THEN 44 WHEN x.hn ~ '^(MSNY?|PAI|BIY)43' THEN 43 WHEN x.build_year < 1985 THEN 43 END AS model
  FROM (SELECT r.rel_id, h.entity_id AS hull, h.label, coalesce(v.build_year::int, substring(h.label from ' ([0-9]{4})\)')::int) AS build_year,
               coalesce(nullif(v.hull_number, ''), v.hin, c.value_text, '') AS hn, coalesce('USCG VesselID ' || v.vessel_id, c.locator) AS locator,
               CASE WHEN v.vessel_id IS NULL THEN c.source_id ELSE (SELECT source_id FROM bronze.uscg_snapshot ORDER BY snapshot DESC LIMIT 1) END AS src
          FROM k JOIN core.relationship r ON r.to_entity = k.c44 AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted'
          JOIN core.entity h ON h.entity_id = r.from_entity
          LEFT JOIN bronze.uscg_vessel v ON v.official_number = substring(h.label from '\[USCG ([0-9]+)\]') AND v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot)
          LEFT JOIN LATERAL (SELECT value_text, locator, source_id FROM core.claim WHERE entity_id = h.entity_id AND attribute = 'hin' AND recorded_to IS NULL AND status = 'accepted' LIMIT 1) c ON true) x;
UPDATE core.relationship r SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = 'curator:bj', decided_at = clock_timestamp(),
       decision_reason = 'a Mason 43, by hull number or a build year before the 44 (BJ Dec 13 2026)'
  FROM onclass o WHERE o.rel_id = r.rel_id AND o.model = 43;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT o.hull, k.c43, 'instance_of_design', o.src, o.locator, 'curator:bj', 'curator', 'curator_observed',
       'accepted', 'curator:bj', now(), 'Mason 43: hull number ' || coalesce(nullif(o.hn, ''), 'none') || ', built ' || coalesce(o.build_year::text, 'unknown')
  FROM onclass o, k WHERE o.model = 43;
UPDATE core.entity h SET label = replace(replace(h.label, 'Ta Shing 44', 'Mason ' || o.model), 'design to choose', 'Mason ' || o.model) FROM onclass o WHERE h.entity_id = o.hull AND o.model IS NOT NULL AND h.label ~ '\((Ta Shing 44|design to choose)';

-- 3. Masons in the Coast Guard file that were not on the site (no builder given there), by hull number and beam
CREATE TEMP TABLE nb ON COMMIT DROP AS
SELECT gen_random_uuid() AS hull, v.*, CASE WHEN v.h ~ '^PAI44' THEN 'Mason 44' ELSE 'Mason 43' END AS cls, CASE WHEN v.h ~ '^PAI44' THEN k.c44 ELSE k.c43 END AS c, k.yard, n.source_id AS usrc,
       'Mason by hull number and size in the Coast Guard file, snapshot ' || v.snapshot AS why
  FROM k, (SELECT u.*, coalesce(nullif(u.hull_number, ''), u.hin, '') AS h FROM bronze.uscg_vessel u) v JOIN bronze.uscg_snapshot n ON n.snapshot = v.snapshot
 WHERE v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot) AND v.official_number IS NOT NULL
   AND v.h ~ '^(MSNY?43|PAI4[34])' AND v.length_ft BETWEEN 42.5 AND 44.2 AND v.breadth_ft BETWEEN 12 AND 12.6
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.attribute = 'official_number' AND x.value_text = v.official_number AND x.recorded_to IS NULL AND x.status <> 'rejected');
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', vessel_name || ' (' || cls || coalesce(' ' || build_year, '') || ') [USCG ' || official_number || ']', 'curator:bj' FROM nb;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, v, p, usrc, 'USCG VesselID ' || vessel_id, 'registry', 'registry', 'extractor:uscg-fleet-v1', 'agent', 'single_source', 'accepted', 'curator:bj', now(), why
  FROM nb, LATERAL (VALUES
    ('official_number', to_jsonb(official_number), '(,)'::daterange),
    ('name',        to_jsonb(vessel_name), daterange((snapshot || '-01')::date, NULL)),
    ('year_built',  to_jsonb(build_year),  '(,)'::daterange),
    ('hin',         to_jsonb(h), '(,)'::daterange),
    ('call_sign',   to_jsonb(nullif(call_sign, '')), '(,)'::daterange),
    ('home_port',   to_jsonb(hailing_port || ', ' || hailing_port_state), daterange((snapshot || '-01')::date, NULL)),
    ('uscg_status', to_jsonb('documented'::text), daterange((snapshot || '-01')::date, NULL))) f(a, v, p)
 WHERE v IS NOT NULL;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, usrc, 'USCG VesselID ' || vessel_id, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), why
  FROM nb, LATERAL (VALUES (c, 'instance_of_design'), (yard, 'hull_built_by')) l(t, rel);

-- 4. the films BJ sent Dec 13 (Manitou IV and Morris Service go on pages already live)
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e, 'https://www.youtube.com/watch?v=' || id, ch, ti, n FROM (
  SELECT c43 e, 'scUJgzcFWeY' id, 'YaZu Yachting' ch, 'Outrageous, a 1981 Mason 43' ti, 1 n FROM k UNION ALL
  SELECT c43, 'dt-nVA_AHCM', 'The Brokerage', 'Moxie, a Mason 43: a walk through', 2 FROM k UNION ALL
  SELECT c43, 'yNuBGKKHc7s', 'Integrity Yacht Sales', 'Daystar, a Mason 43 ketch', 3 FROM k UNION ALL
  SELECT c44, '8GIwG2TWH8M', 'Broker With The Beard', 'A 1991 Mason 44 cutter: a walk through', 1 FROM k UNION ALL
  SELECT c44, 'XY4EvnNFREg', 'NorthstarYachtSales', '1988 Mason 44: the interior', 2 FROM k UNION ALL
  SELECT c44, 'wB_KoJw1V9I', 'Charles H.', 'Dark Star, a 1988 Mason 44', 3 FROM k UNION ALL
  SELECT entity_id, 't86vRajutEA', 'YaZu Yachting', 'Manitou IV, a 1986 Bristol 38.8', 5 FROM core.entity WHERE entity_type = 'design' AND label = 'Bristol 38.8' AND merged_into IS NULL UNION ALL
  SELECT entity_id, 'ytSnBj-j1Mo', 'EZIYACHT', 'Gossamer, a 1983 Bristol 38.8 in Brisbane, Australia', 6 FROM core.entity WHERE entity_type = 'design' AND label = 'Bristol 38.8' AND merged_into IS NULL UNION ALL
  SELECT entity_id, 'NMg7D3ESJBc', 'MorrisYachts', 'Morris Service: the yard', 7 FROM core.entity WHERE entity_type = 'party' AND label = 'Morris Yachts' AND merged_into IS NULL) q
ON CONFLICT DO NOTHING;

SELECT (SELECT count(*) FROM onclass) AS were_on_class, (SELECT count(*) FROM onclass WHERE model = 43) AS moved_to_43, (SELECT count(*) FROM onclass WHERE model IS NULL) AS unsorted, (SELECT count(*) FROM nb) AS added_now,
       (SELECT count(*) FROM k JOIN core.relationship r ON r.to_entity = k.c43 AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted') AS boats_43,
       (SELECT count(*) FROM k JOIN core.relationship r ON r.to_entity = k.c44 AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted') AS boats_44;
SELECT label, build_year, hn FROM onclass WHERE model IS NULL OR hn !~ '^(MSN|PAI)4[34]' ORDER BY 1;
COMMIT;
