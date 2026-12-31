-- BJ Dec 30 2026 ("yes absolutely"): WHISPER, 1968 Hinckley 48 yawl (Bill Tripp), from Maine Maritime Academy's 2019 flyer: a donated
-- vessel offered on term charter with option to purchase, $149,000, Salem MA. Her 2019 price is NOT loaded: the site would show it as
-- today's asking price. Adds only; rerunnable. Uses her record if one WHISPER is already in the Hinckley 48 class.
-- Dec 31: engine_year (1991) taken out: it belongs on an engine record, not the hull; the claim check refused it and the load rolled back.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Hinckley 48' AND merged_into IS NULL) <> 1
    THEN RAISE EXCEPTION 'the Hinckley 48 class is missing or doubled'; END IF; END $$;
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'MMA-WHISPER-2019', 'broker', u, 'WHISPER, Hinckley H-48 Yawl (donated vessel, term charter with option to purchase)', 'Maine Maritime Academy', 'YELLOW_OK', now()
  FROM (VALUES ('https://mainemaritime.edu/giving/wp-content/uploads/sites/41/2019/12/Whisper_YWorld_Hinckley-H48-Yawl.pdf')) v(u)
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source b WHERE b.url = v.u);

CREATE TEMP TABLE k ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Hinckley 48' AND merged_into IS NULL) AS c,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://mainemaritime.edu/giving/wp-content/uploads/sites/41/2019/12/Whisper_YWorld_Hinckley-H48-Yawl.pdf') AS s;
CREATE TEMP TABLE w ON COMMIT DROP AS
SELECT e.entity_id AS h FROM core.entity e JOIN core.relationship r ON r.from_entity = e.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL
 JOIN k ON r.to_entity = k.c WHERE e.entity_type = 'hull' AND e.merged_into IS NULL AND e.label ILIKE 'whisper%';
SELECT 'WHISPER already on file: ' || count(*) FROM w;
DO $$ BEGIN IF (SELECT count(*) FROM w) > 1 THEN RAISE EXCEPTION 'more than one WHISPER in the Hinckley 48 class: nothing done'; END IF; END $$;

INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'hull', 'WHISPER (Hinckley 48 1968)', 'curator:bj' WHERE NOT EXISTS (SELECT 1 FROM w)
   AND NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'hull' AND label = 'WHISPER (Hinckley 48 1968)' AND merged_into IS NULL);
INSERT INTO w SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'WHISPER (Hinckley 48 1968)' AND merged_into IS NULL AND NOT EXISTS (SELECT 1 FROM w);

INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT w.h, a, v, k.s, 'broker_claimed', 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'WHISPER, Maine Maritime Academy flyer 2019, BJ Dec 30 2026', now()
  FROM w, k, (VALUES ('name', '"WHISPER"'::jsonb), ('year_built', '1968'), ('rig', '"yawl"'), ('loa_ft', '48'), ('lwl_ft', '34.5'),
                      ('vessel_type', '"sail"')) f(a, v)
 WHERE NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = w.h AND x.attribute = f.a AND x.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT w.h, k.c, 'instance_of_design', k.s, 'curator:bj', 'curator', 'broker_claimed', 'accepted', 'curator:bj', now(), 'a Bill Tripp-designed Hinckley 48 yawl, 1968 (flyer)'
  FROM w, k WHERE NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = w.h AND r.to_entity = k.c AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL);

SELECT e.label || ': ' || (SELECT count(*) FROM core.claim c WHERE c.entity_id = e.entity_id AND c.recorded_to IS NULL) || ' facts' FROM w JOIN core.entity e ON e.entity_id = w.h;
COMMIT;
