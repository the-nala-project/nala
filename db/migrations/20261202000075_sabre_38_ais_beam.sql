-- The Nala Project: migration 75 — demo readiness (BJ Dec 2): a class name and wrong beams.
-- 1. "Sabre 39" is the Sabre 38. The fleet load names a class by builder + registered length (38.7 ft -> "39"), and the
--    Sabre 38 class was merged into it on Dec 1. 71 of the 74 hull numbers on it start HWS38. Labels swapped, so the merged
--    entity keeps the old name. The "(2000 on)" twin follows (its name must be the class's + " (2000 on)").
-- 2. AIS beams are what someone typed into the set. Retire an accepted AIS beam more than 25% off the Coast Guard's
--    registered breadth for the same official number. The MMSI itself is left alone.
DO $$
DECLARE k uuid; o uuid;
BEGIN
  SELECT entity_id INTO k FROM core.entity WHERE entity_type = 'design' AND label = 'Sabre 39' AND merged_into IS NULL;
  IF k IS NULL THEN RAISE NOTICE 'no Sabre 39: nothing to rename'; RETURN; END IF;
  SELECT entity_id INTO o FROM core.entity WHERE entity_type = 'design' AND label = 'Sabre 38' AND merged_into = k;
  IF EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'design' AND label IN ('Sabre 38', 'Sabre 38 (2000 on)') AND merged_into IS NULL) THEN
    RAISE EXCEPTION 'a live Sabre 38 exists: look before renaming';
  END IF;
  UPDATE core.entity SET label = 'Sabre 39' WHERE entity_id = o;
  UPDATE core.entity SET label = 'Sabre 38' WHERE entity_id = k;
  UPDATE core.entity SET label = 'Sabre 38 (2000 on)' WHERE entity_type = 'design' AND label = 'Sabre 39 (2000 on)' AND merged_into IS NULL;
END $$;

WITH bad AS (
  SELECT c.claim_id, c.value_num AS bm, max(v.breadth_ft::numeric) AS ub
    FROM core.claim c
    JOIN core.claim o ON o.entity_id = c.entity_id AND o.attribute = 'official_number' AND o.status = 'accepted' AND o.recorded_to IS NULL
    JOIN bronze.uscg_vessel v ON v.official_number = o.value_text AND v.breadth_ft::text ~ '^[0-9.]+$'
   WHERE c.attribute = 'beam_ft' AND c.asserted_by LIKE 'ais:%' AND c.status = 'accepted' AND c.recorded_to IS NULL
   GROUP BY 1, 2 HAVING max(v.breadth_ft::numeric) > 3)
UPDATE core.claim c SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = 'migration:75', decided_at = clock_timestamp(),
       decision_reason = format('AIS beam %s ft is over 25%% off the registered breadth %s ft (migration 75)', bad.bm, bad.ub)
  FROM bad WHERE c.claim_id = bad.claim_id AND abs(bad.bm - bad.ub) / bad.ub > 0.25;
