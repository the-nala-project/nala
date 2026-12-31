-- WINNIE (ex WINNIE OF BOURNE), Concordia yawl No. 11, a Concordia 39, built 1952 by Abeking & Rasmussen; her picture is BJ's header
-- for the Concordia 39 class (BJ Dec 31 2026). Facts from the Concordia Company's brokerage page (sold; asked $150,000).
-- Rebuilt 1990 (Peter Gallant, Portsmouth NH) and 2015 (Rockport Marine). No owner names (site rule). Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Concordia 39' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Concordia 39 class'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Abeking & Rasmussen' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Abeking & Rasmussen'; END IF;
END $$;
-- she may already be on file as Concordia No. 11 (from the Coast Guard match): then add nothing
CREATE TEMP TABLE have ON COMMIT DROP AS
SELECT c.entity_id FROM core.claim c JOIN core.relationship r ON r.from_entity = c.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL
  JOIN core.entity d ON d.entity_id = r.to_entity AND d.label IN ('Concordia 39', 'Concordia 41')
 WHERE c.attribute = 'hull_no' AND c.value = '"11"'::jsonb AND c.recorded_to IS NULL;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'CONCORDIA-BROKERAGE-WINNIE', 'broker', 'https://www.concordiaboats.com/brokerage/winnie', 'WINNIE, Concordia Yawl No. 11 (brokerage, sold)', 'Concordia Company', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = 'https://www.concordiaboats.com/brokerage/winnie');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'hull', 'WINNIE (Concordia 39 1952) [No. 11]', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM have)
   AND NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'hull' AND label = 'WINNIE (Concordia 39 1952) [No. 11]' AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'WINNIE (Concordia 39 1952) [No. 11]' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Concordia 39' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Abeking & Rasmussen' AND merged_into IS NULL) AS yard,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.concordiaboats.com/brokerage/winnie') AS reg;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, '(,)'::daterange, reg, 'text', 'broker_claimed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'WINNIE, BJ Dec 31 2026', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (hull, 'name', '"WINNIE"'::jsonb, NULL::text),
    (hull, 'hull_no', '"11"'::jsonb, 'Concordia Yawl No. 11'),
    (hull, 'year_built', '1952'::jsonb, 'Built 1952 by Abeking & Rasmussen'),
    (hull, 'former_name', '"WINNIE OF BOURNE"'::jsonb, 'Her earlier name, per the brokerage page')) f(e, a, v, n)
 WHERE hull IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.value = v AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, reg, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'WINNIE, BJ Dec 31 2026'
  FROM b CROSS JOIN LATERAL (VALUES (hull, cls, 'instance_of_design'), (hull, yard, 'hull_built_by')) z(f, t, rel)
 WHERE hull IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
SELECT (SELECT count(*) FROM have) AS already_on_file_as_no_19, hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts FROM b;
COMMIT;
