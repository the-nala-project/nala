-- The 44 Little Harbor sailboats the registry load missed (curator, Dec 13 2026: "Yes, add them").
-- They are in the Coast Guard list under the building yards' names (Lien Hwa, Union, Alexander, American Marine in Singapore),
-- Ted Hood Yacht Builders, or misspellings. The hull number (LHB + model + sequence) decides the class, with the groupings the
-- curator already made: 52, 53 and 54 are the Little Harbor 53 page; 58 and 60 are the Little Harbor 60 page.
-- New classes: 43, 48, 62, 63, 68, 70. AMERICAN PROMISE is a one-off: Little Harbor Custom.
-- A registered length more than 3 ft away from the model's number is not loaded: see little_harbor_44_pending.md.
-- BEAU GESTE is on file from brokers' ads: the registry record is attached to that boat, nothing new is made.
-- Append-only, nothing deleted, nothing moved. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE pick (num text PRIMARY KEY, boat text, cls text, model int) ON COMMIT DROP;
INSERT INTO pick VALUES
 ('623243','PURITAN','Little Harbor 38',38), ('1099259','RUBY K','Little Harbor 38',38), ('629662','SOLSTICE','Little Harbor 38',38),
 ('629445','HERITAGE','Little Harbor 38',38), ('629570','SALT KETTLE','Little Harbor 38',38), ('1020388','TRUE LOVE','Little Harbor 38',38),
 ('648430','WEATHERLY','Little Harbor 38',38), ('687339','PROMISE','Little Harbor 38',38), ('664430','SAFARI','Little Harbor 38',38),
 ('951457','SPIRIT','Little Harbor 43',43),
 ('1224554','ATALANTA','Little Harbor 44',44), ('661035','ALICE','Little Harbor 44',44), ('661954','ARIADNE III','Little Harbor 44',44),
 ('673762','CALYPSO','Little Harbor 44',44), ('696839','AMELIA','Little Harbor 44',44), ('680022','ESPRIT','Little Harbor 44',44),
 ('694757','BLUE STAR','Little Harbor 44',44), ('907950','TEMPE TRES','Little Harbor 44',44), ('698129','ISURUS','Little Harbor 44',44),
 ('918699','SEANCHAI','Little Harbor 44',44), ('927317','INTRIGUE','Little Harbor 44',44),
 ('973149','BRIZO','Little Harbor 48',48), ('668161','BEAM REACH','Little Harbor 50',50),
 ('1034014','HIGH COTTON','Little Harbor 53',52), ('697106','CASHEW','Little Harbor 53',53), ('931482','MAZU','Little Harbor 53',53),
 ('1046402','KIPUKA','Little Harbor 53',53), ('965985','ARABELLA','Little Harbor 53',54), ('1029020','GIOIA','Little Harbor 53',54),
 ('683985','AMERICAN PROMISE','Little Harbor Custom',60), ('1183696','BELLA','Little Harbor 60',60), ('1226311','MOONRACER','Little Harbor 60',60),
 ('1024231','BEAU GESTE','Little Harbor 60',60), ('1027107','BEAU','Little Harbor 60',60), ('1043817','PATINA','Little Harbor 60',60),
 ('662096','SUMMERLAND','Little Harbor 62',62),
 ('917401','KARUNA','Little Harbor 63',63), ('923776','ELPHIE','Little Harbor 63',63), ('946449','SPRAY','Little Harbor 63',63),
 ('1020074','MACHBUSTER','Little Harbor 68',68), ('1036689','WILD THING','Little Harbor 70',70),
 ('974960','PALAWAN','Little Harbor 75',75), ('663842','KAHUNA','Little Harbor 75',75), ('940997','HEARTBREAKER','Little Harbor 75',75);

CREATE TEMP TABLE yard ON COMMIT DROP AS
SELECT entity_id AS id FROM core.entity WHERE entity_type = 'party' AND label = 'Little Harbor' AND merged_into IS NULL;

-- 1. the classes not on file yet
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'design', 'Little Harbor ' || n, 'curator:bj' FROM unnest(ARRAY[43, 48, 62, 63, 68, 70]) n
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_type = 'design' AND e.label = 'Little Harbor ' || n AND e.merged_into IS NULL);
CREATE TEMP TABLE cls ON COMMIT DROP AS
SELECT DISTINCT p.cls, d.entity_id AS id FROM pick p JOIN core.entity d ON d.entity_type = 'design' AND d.label = p.cls AND d.merged_into IS NULL;
DO $$ BEGIN
  IF (SELECT count(*) FROM pick) <> 44 OR (SELECT count(*) FROM yard) <> 1
     OR (SELECT count(*) FROM cls) <> (SELECT count(DISTINCT p.cls) FROM pick p) THEN RAISE EXCEPTION 'a class or the yard is missing or doubled'; END IF;
END $$;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT c.id, a, v, '(,)'::daterange, 'curator_observed', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), 'Model taken from the Coast Guard hull numbers'
  FROM cls c, LATERAL (VALUES ('design_name', to_jsonb(c.cls)), ('brand', to_jsonb('Little Harbor'::text)), ('vessel_type', to_jsonb('sail'::text))) f(a, v)
 WHERE c.cls IN ('Little Harbor 43','Little Harbor 48','Little Harbor 62','Little Harbor 63','Little Harbor 68','Little Harbor 70')
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = c.id AND x.attribute = a AND x.recorded_to IS NULL AND x.status = 'accepted');
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT c.id, y.id, 'built_by', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), 'Little Harbor hull numbers' FROM cls c, yard y
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = c.id AND x.rel_type = 'built_by' AND x.recorded_to IS NULL);

-- 2. the Coast Guard record of each boat
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT v.*, s.source_id AS src, p.cls, p.model, c.id AS class_id, coalesce(nullif(v.hin, ''), v.hull_number) AS full_hin, NULL::uuid AS hull,
       -- the registry gives no year for two of them; the hull number does (TRUE LOVE 1280, KIPUKA H888)
       coalesce(v.build_year, CASE v.official_number WHEN '1020388' THEN 1980 WHEN '1046402' THEN 1988 END) AS yr
  FROM pick p JOIN cls c ON c.cls = p.cls JOIN bronze.uscg_vessel v ON v.official_number = p.num AND v.vessel_name = p.boat
  JOIN bronze.uscg_snapshot s ON s.snapshot = v.snapshot
 WHERE v.snapshot = (SELECT max(snapshot) FROM bronze.uscg_snapshot);
DO $$ BEGIN
  IF (SELECT count(*) FROM b) <> 44 OR EXISTS (SELECT 1 FROM b WHERE full_hin !~ '^LHB' OR yr IS NULL)
  THEN RAISE EXCEPTION 'expected 44 Little Harbor records, each with a hull number and a year'; END IF;
END $$;
UPDATE b SET hull = (SELECT c.entity_id FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id AND e.merged_into IS NULL AND e.entity_type = 'hull'
                      WHERE c.attribute = 'official_number' AND c.value_text = b.official_number AND c.recorded_to IS NULL AND c.status <> 'rejected' LIMIT 1);
UPDATE b SET hull = (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND merged_into IS NULL
                      AND label = 'BEAU GESTE (Little Harbor 60 1994) [Wellington 1994-little-harbor-60-beau-geste]') WHERE official_number = '1024231' AND hull IS NULL;
DO $$ BEGIN IF (SELECT hull IS NULL FROM b WHERE official_number = '1024231') THEN RAISE EXCEPTION 'BEAU GESTE is not on file'; END IF; END $$;
UPDATE b SET hull = gen_random_uuid() WHERE hull IS NULL;
INSERT INTO core.entity (entity_id, entity_type, label, created_by)
SELECT hull, 'hull', format('%s (%s %s) [USCG %s]', vessel_name, cls, yr, official_number), 'curator:bj' FROM b
 WHERE NOT EXISTS (SELECT 1 FROM core.entity e WHERE e.entity_id = hull);
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, a, v, p, src, 'USCG VesselID ' || vessel_id, 'registry', 'registry', 'extractor:uscg-fleet-v1', 'agent', 'single_source',
       'accepted', 'curator:bj', now(),
       CASE WHEN a = 'year_built' AND build_year IS NULL THEN 'Year read from the hull number. ' ELSE '' END
         || 'Coast Guard record, snapshot ' || snapshot
  FROM b, LATERAL (VALUES
    ('official_number', to_jsonb(official_number), '(,)'::daterange, true),
    ('name',        to_jsonb(vessel_name), daterange((snapshot || '-01')::date, NULL), true),
    ('year_built',  to_jsonb(yr),          '(,)'::daterange, true),
    ('hin',         to_jsonb(full_hin),    '(,)'::daterange, true),
    ('call_sign',   to_jsonb(call_sign),   '(,)'::daterange, true),
    ('loa_ft',      to_jsonb(length_ft),   '(,)'::daterange, abs(length_ft - model) <= 3),
    ('beam_ft',     to_jsonb(breadth_ft),  '(,)'::daterange, true),
    ('home_port',   to_jsonb(hailing_port || ', ' || hailing_port_state), daterange((snapshot || '-01')::date, NULL), true),
    ('uscg_status', to_jsonb('documented'::text), daterange((snapshot || '-01')::date, NULL), true)) f(a, v, p, ok)
 WHERE ok AND v IS NOT NULL AND v <> 'null'::jsonb
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = hull AND x.attribute = a AND x.recorded_to IS NULL AND x.status = 'accepted');
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, t, rel, src, 'USCG VesselID ' || vessel_id, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), 'Hull number ' || full_hin
  FROM b, yard y, LATERAL (VALUES (class_id, 'instance_of_design'), (y.id, 'hull_built_by')) l(t, rel)
 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = hull AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);

SELECT b.cls AS class, count(*) AS of_the_44,
       (SELECT count(*) FROM core.relationship r JOIN core.entity h ON h.entity_id = r.from_entity AND h.merged_into IS NULL
         WHERE r.to_entity = b.class_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted') AS on_the_page
  FROM b GROUP BY b.cls, b.class_id ORDER BY 1;
COMMIT;
