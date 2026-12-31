-- OTTER, Concordia yawl No. 19, a Concordia 41, built 1954 by Abeking & Rasmussen (yard no. 4923), and BJ's header picture for the
-- Concordia 41 class (BJ Dec 31 2026). Facts from the Concordia owners' registry page, concordiaboats.com/yawls/19.
-- Former names Sly Mongoose III (1954) and Edelweiss (1966). Home port Rockport, ME. No owner names (site rule). Adds only. Safe to repeat.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Concordia 41' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Concordia 41 class'; END IF;
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Abeking & Rasmussen' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Abeking & Rasmussen'; END IF;
END $$;
-- she may already be on file as Concordia No. 19 (from the Coast Guard match): then add nothing
CREATE TEMP TABLE have ON COMMIT DROP AS
SELECT c.entity_id FROM core.claim c JOIN core.relationship r ON r.from_entity = c.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL
  JOIN core.entity d ON d.entity_id = r.to_entity AND d.label IN ('Concordia 39', 'Concordia 41')
 WHERE c.attribute = 'hull_no' AND c.value = '"19"'::jsonb AND c.recorded_to IS NULL;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'CONCORDIA-REGISTRY-19', 'registry', 'https://www.concordiaboats.com/yawls/19', 'OTTER, Concordia Yawl No. 19 (owners'' registry)', 'concordiaboats.com', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = 'https://www.concordiaboats.com/yawls/19');
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'hull', 'OTTER (Concordia 41 1954) [No. 19]', 'curator:bj'
 WHERE NOT EXISTS (SELECT 1 FROM have)
   AND NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'hull' AND label = 'OTTER (Concordia 41 1954) [No. 19]' AND merged_into IS NULL);
CREATE TEMP TABLE b ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'OTTER (Concordia 41 1954) [No. 19]' AND merged_into IS NULL) AS hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Concordia 41' AND merged_into IS NULL) AS cls,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = 'Abeking & Rasmussen' AND merged_into IS NULL) AS yard,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.concordiaboats.com/yawls/19') AS reg;
INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, evidence_type, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, note)
SELECT e, a, v, '(,)'::daterange, reg, 'text', 'registry', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'OTTER, BJ Dec 31 2026', now(), n
  FROM b CROSS JOIN LATERAL (VALUES
    (hull, 'name', '"OTTER"'::jsonb, NULL::text),
    (hull, 'hull_no', '"19"'::jsonb, 'Concordia No. 19 in the owners'' registry'),
    (hull, 'year_built', '1954'::jsonb, 'Launched 1954; Abeking & Rasmussen yard no. 4923'),
    (hull, 'home_port', '"Rockport, ME"'::jsonb, 'Owners'' registry, latest entry'),
    (hull, 'former_name', '"SLY MONGOOSE III"'::jsonb, 'Her name when new, 1954'),
    (hull, 'former_name', '"EDELWEISS"'::jsonb, 'Her name from 1966')) f(e, a, v, n)
 WHERE hull IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.value = v AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT f, t, rel, reg, 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'OTTER, BJ Dec 31 2026'
  FROM b CROSS JOIN LATERAL (VALUES (hull, cls, 'instance_of_design'), (hull, yard, 'hull_built_by')) z(f, t, rel)
 WHERE hull IS NOT NULL
   AND NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = rel AND x.recorded_to IS NULL);
SELECT (SELECT count(*) FROM have) AS already_on_file_as_no_19, hull, (SELECT count(*) FROM core.claim WHERE entity_id = hull) AS facts FROM b;
COMMIT;
