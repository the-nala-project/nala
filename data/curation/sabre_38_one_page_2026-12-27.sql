-- BJ Dec 27 2026: "one page showing both changes were incremental" -> one Sabre 38 page, Mark I and Mark II on it.
-- 1. Four stray classes with no sizes (Sabre 38 MkI, Sabre 38 Mk Ii, Sabre 38 MK II, Sabre Sabre 38 Mk Ii) merge into Sabre 38,
--    with core.merge_entity (append-only: originals retired, not deleted). Their boats move to the Sabre 38 page.
-- 2. Sabre 38's sizes (38.6 x 12.7) are the Sabre 386's, not the 38's: superseded by the Mark I's published figures.
--    The Mark II's figures are in the class note's table (code/console/editorial/class_notes.md).
-- Sabre 386, Sabre 38 Express, Sabre 38 Express (2000 on) and Sabre 38 Salon Express are other boats: untouched.
-- MERGE = destructive by the standing rules: complete backup BEFORE (BEFORE=1), BJ sees the boat list first. Rerunnable.
\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE m ON COMMIT DROP AS
SELECT e.entity_id AS dup, e.label FROM core.entity e
 WHERE e.entity_type = 'design' AND e.merged_into IS NULL
   AND e.label IN ('Sabre 38 MkI', 'Sabre 38 Mk Ii', 'Sabre 38 MK II', 'Sabre Sabre 38 Mk Ii');
DO $$
DECLARE k uuid; r record;
BEGIN
  SELECT entity_id INTO k FROM core.entity WHERE entity_type = 'design' AND label = 'Sabre 38' AND merged_into IS NULL;
  IF k IS NULL OR (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Sabre 38' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected exactly one Sabre 38'; END IF;
  FOR r IN SELECT * FROM m LOOP
    PERFORM core.merge_entity(r.dup, k, 'curator:bj', 'one Sabre 38 page for Mark I and Mark II, BJ Dec 27 2026');
  END LOOP;
END $$;

-- the boats that moved (the list BJ sees)
SELECT m.label AS was_on, h.label AS boat
  FROM m JOIN core.relationship rr ON rr.to_entity = m.dup AND rr.rel_type = 'instance_of_design'
  JOIN core.entity h ON h.entity_id = rr.from_entity ORDER BY 1, 2;

-- 2. sizes
INSERT INTO bronze.source (tag, kind, url, title, publisher, policy_verdict, fetched_at)
SELECT 'GOB-SABRE38-I', 'press', 'https://www.goodoldboat.com/saildata/boat/sabre-38-series-i/', 'Sabre 38 Series I sail data', 'Good Old Boat', 'YELLOW_OK', now()
 WHERE NOT EXISTS (SELECT 1 FROM bronze.source WHERE url = 'https://www.goodoldboat.com/saildata/boat/sabre-38-series-i/');
UPDATE core.claim c SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = 'curator:bj', decided_at = clock_timestamp(),
       decision_reason = 'Sabre 386 figures on the Sabre 38 page; replaced by the Mark I published figures (BJ Dec 27 2026)'
  FROM core.entity e
 WHERE c.entity_id = e.entity_id AND e.entity_type = 'design' AND e.label = 'Sabre 38' AND e.merged_into IS NULL
   AND c.attribute IN ('loa_ft', 'beam_ft') AND c.recorded_to IS NULL AND c.value_num IN (38.60, 12.70);
INSERT INTO core.claim (entity_id, attribute, value, source_id, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
SELECT e.entity_id, a, v, (SELECT min(source_id) FROM bronze.source WHERE url = 'https://www.goodoldboat.com/saildata/boat/sabre-38-series-i/'),
       'designed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Sabre 38 Mark I published figures, BJ Dec 27 2026', now()
  FROM core.entity e, (VALUES ('loa_ft', '37.83'::jsonb), ('lwl_ft', '31.17'), ('beam_ft', '11.5'), ('displacement_lb', '15200'), ('design_year', '1981')) f(a, v)
 WHERE e.entity_type = 'design' AND e.label = 'Sabre 38' AND e.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e.entity_id AND x.attribute = f.a AND x.recorded_to IS NULL);

SELECT e.label, c.attribute, c.value_num FROM core.entity e JOIN core.claim c ON c.entity_id = e.entity_id AND c.recorded_to IS NULL
 WHERE e.entity_type = 'design' AND e.label = 'Sabre 38' AND e.merged_into IS NULL AND c.attribute IN ('loa_ft', 'lwl_ft', 'beam_ft', 'displacement_lb', 'design_year') ORDER BY 2;
SELECT count(*) AS boats_on_sabre_38 FROM core.relationship r JOIN core.entity e ON e.entity_id = r.to_entity
 WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND e.label = 'Sabre 38' AND e.merged_into IS NULL;
COMMIT;
