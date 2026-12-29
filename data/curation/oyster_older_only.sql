-- BJ Dec 14 2026: "Yes, older ones only". Oysters under 50 ft built before 2000 stay (40, 46, 48, 485, 49); the other classes
-- leave the public lists. Nothing is deleted. Same pattern as migration 73. Undo: retire these claims.
\set ON_ERROR_STOP on
BEGIN;
INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at)
SELECT e.entity_id, 'admission_status', '"rejected"', 'curator_observed', 'curator', 'curator', 'curator_observed', 'accepted',
       'curator:bj', now(), 'BJ Dec 14 2026: Oysters under 50 ft built before 2000 only', now()
  FROM core.entity e
 WHERE e.entity_type = 'design' AND e.merged_into IS NULL
   AND e.label IN ('Oyster 48 (2000 on)','Oyster 49 (2000 on)','Oyster 53','Oyster 53 (2000 on)','Oyster 55','Oyster 56 Deck Saloon',
                   'Oyster 56 Deck Saloon (2000 on)','Oyster 56 G5 Deck Saloon','Oyster 62','Oyster 625','Oyster 82',
                   'Oyster Yachts Oyster 825','Oyster Yachts Oyster 885','Oyster Yachts Yachts')
   AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = e.entity_id AND c.attribute = 'admission_status' AND c.recorded_to IS NULL);
DO $$ BEGIN
  IF (SELECT count(DISTINCT e.entity_id) FROM core.entity e JOIN core.claim c ON c.entity_id = e.entity_id
       WHERE e.entity_type = 'design' AND e.merged_into IS NULL AND e.label ILIKE '%oyster%'
         AND c.attribute = 'admission_status' AND c.value = '"rejected"' AND c.status = 'accepted' AND c.recorded_to IS NULL) <> 14
  THEN RAISE EXCEPTION 'expected 14 Oyster classes hidden'; END IF;
END $$;
COMMIT;
