-- Tartan TOCK 41 (Tartan Offshore Cruising Ketch), a class of its own (curator, Dec 13 2026: "yes put it on").
-- Not the Tartan 41: 41.3 x 13.3 ft ketch against 40.6 x 12.3 ft sloop. About 30 built 1975-77.
-- 15 boats of exactly that size from the Coast Guard list, plus APRES SKI (named by the curator from her film; not in the list as a Tartan).
-- Figures: TOCK Sailing blog (BRRR WIND II, hull 25), SailboatLab. Draft is given as 4 ft 10 and 5 ft 11: the deepest is used (curator's rule).
-- Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT t, kd, u, ti, p, 'YELLOW_OK', now() FROM (VALUES
 ('SAILBOATLAB-TOCK', 'press', 'https://sailboatlab.com/data_sheet/7404/0/', 'Tartan 41 passagemaker (TOCK)', 'SailboatLab'),
 ('TOCK-SAILING', 'press', 'http://tock-sailing.blogspot.com/2011/06/tock-specs.html', 'TOCK Specs', 'TOCK Sailing'),
 ('POP-TOCK-237830', 'broker', 'https://www.youtube.com/watch?v=EnptnwjFRcE', 'Used 1977 Tartan TOCK 41 in Green Cove Springs, Florida', 'Pop Yachts')) x(t, kd, u, ti, p)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source s WHERE s.url = x.u);
INSERT INTO core.entity (entity_type, label, created_by) SELECT 'design', 'Tartan TOCK 41', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'design' AND label = 'Tartan TOCK 41' AND merged_into IS NULL);
INSERT INTO core.entity (entity_type, label, created_by) SELECT 'hull', 'APRES SKI (Tartan TOCK 41 1977)', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'hull' AND label = 'APRES SKI (Tartan TOCK 41 1977)' AND merged_into IS NULL);
CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Tartan TOCK 41' AND merged_into IS NULL) cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'APRES SKI (Tartan TOCK 41 1977)' AND merged_into IS NULL) ski,
       '0da9db89-225d-4bac-b345-cbbb354da336'::uuid yard, '061a8577-236a-4b1f-aadc-e08c237e24fe'::uuid ss,
       (SELECT source_id FROM bronze.source WHERE tag = 'TOCK-SAILING' LIMIT 1) blog, (SELECT source_id FROM bronze.source WHERE tag = 'SAILBOATLAB-TOCK' LIMIT 1) lab, (SELECT source_id FROM bronze.source WHERE tag = 'POP-TOCK-237830' LIMIT 1) pop;
DO $$ BEGIN IF (SELECT count(*) FROM core.entity, k WHERE entity_id IN (yard, ss) AND merged_into IS NULL) <> 2 THEN RAISE EXCEPTION 'Tartan Marine or S&S is missing'; END IF; END $$;

-- 1. the class
INSERT INTO core.claim (entity_id, attribute, value, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, accepted_at, note)
SELECT cls, a, v, CASE WHEN a IN ('loa_ft', 'lwl_ft', 'beam_ft', 'displacement_lb') THEN lab ELSE blog END, 'text', 'designed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), now(), n FROM k, (VALUES
 ('design_name', '"Tartan TOCK 41"'::jsonb, 'Tartan Offshore Cruising Ketch'), ('brand', '"Tartan"', NULL), ('vessel_type', '"sail"', NULL), ('design_year', '1975', 'first boats on the Coast Guard list'),
 ('hull_material', '"Fiberglass"', NULL), ('loa_ft', '41.33', NULL), ('lwl_ft', '32.33', NULL), ('beam_ft', '13.33', NULL),
 ('displacement_lb', '24300', 'an owner gives 26,300'), ('draft_max_ft', '5.92', 'given as 4 ft 10 and 5 ft 11: the deepest is used')) f(a, v, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = cls AND x.attribute = a AND x.recorded_to IS NULL AND x.status = 'accepted');
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at)
SELECT f, t, r, blog, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now() FROM k, LATERAL (VALUES (cls, yard, 'built_by'), (ss, cls, 'designed')) l(f, t, r)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = r AND x.recorded_to IS NULL);

-- 2. the Coast Guard boats
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT v.*, s.source_id AS src, CASE WHEN v.hin ~ '^TAR40' THEN v.hin WHEN v.hull_number ~ '^TAR40' THEN v.hull_number END AS full_hin,
       CASE WHEN v.official_number = '1230731' THEN 1977 ELSE v.build_year END AS yr, NULL::uuid AS hull
  FROM bronze.uscg_vessel v JOIN bronze.uscg_snapshot s ON s.snapshot = v.snapshot
 WHERE v.official_number IN ('573718','589528','571555','570547','582788','573501','628908','574294','587287','578750','578363','579458','964978','586099','1230731')
   AND v.length_ft = 41.3 AND v.breadth_ft = 13.3 AND v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot);
DO $$ BEGIN IF (SELECT count(*) FROM b) <> 15 THEN RAISE EXCEPTION 'expected 15 boats'; END IF; END $$;
UPDATE b SET hull = (SELECT c.entity_id FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id AND e.merged_into IS NULL AND e.entity_type = 'hull'
                      WHERE c.attribute = 'official_number' AND c.value_text = b.official_number AND c.recorded_to IS NULL AND c.status <> 'rejected' LIMIT 1);
UPDATE b SET hull = gen_random_uuid() WHERE hull IS NULL;
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', format('%s (Tartan TOCK 41 %s) [USCG %s]', vessel_name, yr, official_number), 'curator:bj' FROM b
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_id = hull);
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, v, p, src, 'USCG VesselID ' || vessel_id, 'registry', 'registry', 'extractor:uscg-fleet-v1', 'agent', 'single_source', 'accepted', 'curator:bj', now(), 'Coast Guard record, snapshot ' || snapshot
  FROM b, LATERAL (VALUES
    ('official_number', to_jsonb(official_number), '(,)'::daterange), ('name', to_jsonb(vessel_name), daterange((snapshot || '-01')::date, NULL)),
    ('year_built', to_jsonb(yr), '(,)'::daterange), ('hin', to_jsonb(full_hin), '(,)'::daterange), ('call_sign', to_jsonb(call_sign), '(,)'::daterange),
    ('loa_ft', to_jsonb(length_ft), '(,)'::daterange), ('beam_ft', to_jsonb(breadth_ft), '(,)'::daterange),
    ('home_port', to_jsonb(hailing_port || ', ' || hailing_port_state), daterange((snapshot || '-01')::date, NULL)),
    ('uscg_status', to_jsonb('documented'::text), daterange((snapshot || '-01')::date, NULL))) f(a, v, p)
 WHERE v IS NOT NULL AND v <> 'null'::jsonb
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = hull AND x.attribute = a AND x.recorded_to IS NULL AND x.status = 'accepted');
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, src, 'USCG VesselID ' || vessel_id, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), 'registered 41.3 x 13.3 ft, the TOCK''s size'
  FROM b, k, LATERAL (VALUES (cls, 'instance_of_design'), (yard, 'hull_built_by')) l(t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = hull AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);

-- 3. APRES SKI, and her film on her page and the class
INSERT INTO core.claim (entity_id, attribute, value, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, accepted_at, note)
SELECT ski, a, v, pop, 'video', bs, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), now(), n FROM k, (VALUES
 ('name', '"APRES SKI"'::jsonb, 'curator_observed', 'named by the curator; the film shows the end of it on her transom'), ('year_built', '1977', 'broker_claimed', NULL)) f(a, v, bs, n)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = ski AND x.attribute = a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at)
SELECT ski, t, r, pop, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now() FROM k, LATERAL (VALUES (cls, 'instance_of_design'), (yard, 'hull_built_by')) l(t, r)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = ski AND x.to_entity = t AND x.rel_type = r AND x.recorded_to IS NULL);
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT cls, 'https://www.youtube.com/watch?v=EnptnwjFRcE', 'Pop Yachts', 'APRES SKI, 1977 Tartan TOCK 41 in Green Cove Springs, Florida [SOLD]', 0 FROM k
 WHERE NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = cls AND v.url LIKE '%EnptnwjFRcE%');
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
SELECT ski, 'https://www.youtube.com/watch?v=EnptnwjFRcE', 'Pop Yachts', 'Used 1977 Tartan TOCK 41 in Green Cove Springs, Florida', 'Named by the curator, Dec 13 2026' FROM k
 WHERE NOT EXISTS (SELECT 1 FROM gold.hull_video v WHERE v.hull_id = ski AND v.url LIKE '%EnptnwjFRcE%');
SELECT h.label FROM k JOIN core.relationship r ON r.to_entity = cls AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL JOIN core.entity h ON h.entity_id = r.from_entity ORDER BY 1;
COMMIT;
