-- BJ Dec 29 2026: the 2013 Spirit 42 gaff yawl is SPIRIT OF CALLISTO ("her name is Spirit of Calisto, I've seen her video").
-- Adds her name only; the record and its facts stay as they are. Rerunnable. Stops if the boat is missing or doubled.
\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE sc ON COMMIT DROP AS
SELECT (SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND label = 'Spirit 42 gaff yawl (2013) [Wooden Ships ref 31270]' AND merged_into IS NULL) AS h,
       (SELECT count(*) FROM core.entity WHERE entity_type = 'hull' AND label = 'Spirit 42 gaff yawl (2013) [Wooden Ships ref 31270]' AND merged_into IS NULL) AS n,
       (SELECT min(source_id) FROM bronze.source WHERE url = 'https://woodenships.co.uk/sailing-yacht/spirit-yachts-42-gaff-yawl/') AS src;
DO $$ BEGIN IF (SELECT n <> 1 OR src IS NULL FROM sc) THEN RAISE EXCEPTION 'Spirit 42 gaff yawl missing or doubled'; END IF; END $$;
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT sc.h, 'name', '"SPIRIT OF CALLISTO"'::jsonb, sc.src, 'as_built', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(),
       'her name, BJ Dec 29 2026 (from her film)', now()
  FROM sc WHERE NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = sc.h AND c.attribute = 'name' AND c.recorded_to IS NULL);
SELECT 'name on the Spirit 42 gaff yawl: ' || coalesce((SELECT c.value_text FROM core.claim c, sc WHERE c.entity_id = sc.h AND c.attribute = 'name' AND c.recorded_to IS NULL), 'none');
COMMIT;
