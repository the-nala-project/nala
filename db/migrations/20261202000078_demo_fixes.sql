-- The Nala Project: migration 78 — before showing the site (BJ Dec 2: "Yes, fix them").
-- 1. SEA TURTLE (2005, USCG 1228886) is a Talaria 40: HIN THC40049G405, like the 65 other THC40 hulls there. The fleet load put
--    her on the Bermuda 40 by size. 2. The three "Credit pending" Sou'wester 42 photos (broker pictures) go back to waiting.
DO $$
DECLARE h uuid; t uuid;
BEGIN
  SELECT e.entity_id INTO h FROM core.entity e JOIN core.claim c ON c.entity_id = e.entity_id AND c.attribute = 'hin' AND c.recorded_to IS NULL
     AND c.status = 'accepted' AND upper(c.value_text) = 'THC40049G405' WHERE e.entity_type = 'hull' AND e.merged_into IS NULL LIMIT 1;
  SELECT entity_id INTO t FROM core.entity WHERE entity_type = 'design' AND label = 'Hinckley Talaria 40' AND merged_into IS NULL;
  IF h IS NOT NULL AND t IS NOT NULL AND NOT EXISTS (SELECT 1 FROM core.relationship WHERE from_entity = h AND to_entity = t
       AND rel_type = 'instance_of_design' AND status = 'accepted' AND recorded_to IS NULL) THEN
    INSERT INTO core.relationship (from_entity, to_entity, rel_type, valid_period, source_id, locator, asserted_by, asserted_kind, confidence,
                                   status, decided_by, decided_at, decision_reason, note)
    SELECT h, t, 'instance_of_design', r.valid_period, r.source_id, r.locator, 'migration:78', 'system', 'single_source', 'accepted', 'migration:78',
           clock_timestamp(), 'HIN THC40: Talaria 40', concat_ws('; ', r.note, 'HIN THC40049G405 is a Talaria 40')
      FROM core.relationship r WHERE r.from_entity = h AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted'
     ORDER BY r.rel_id LIMIT 1;
    UPDATE core.relationship SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = 'migration:78',
           decided_at = clock_timestamp(), decision_reason = 'not a Bermuda 40: HIN THC40049G405 is a Talaria 40 (2005)'
     WHERE from_entity = h AND to_entity <> t AND rel_type = 'instance_of_design' AND recorded_to IS NULL AND status = 'accepted';
    UPDATE core.entity SET label = replace(label, 'Hinckley Bermuda 40', 'Hinckley Talaria 40') WHERE entity_id = h;
  END IF;
END $$;
UPDATE bronze.image SET status = 'proposed', decided_by = 'migration:78', decided_at = now()
 WHERE license = 'Credit pending' AND status = 'accepted' AND role = 'gallery' AND design_id IN
   (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Hinckley Sou''wester 42' AND merged_into IS NULL);
