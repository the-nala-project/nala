-- The Nala Project: migration 73 — BJ's Swan rule is 35 to 70 ft (Dec 2 2026). The big Swans that came in from listings
-- (Swan 80, 98, 100 RS, 112) are kept but not admitted, so they leave the public lists. Undo: retire these claims.
INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status,
                        decided_by, decided_at, decision_reason, accepted_at)
SELECT e.entity_id, 'admission_status', '"rejected"', 'curator_observed', 'curator', 'curator', 'curator_observed', 'accepted',
       'curator:bj', now(), 'BJ Dec 2 2026: Swans from 35 to 70 ft only (migration 73)', now()
  FROM core.entity e
 WHERE e.entity_type = 'design' AND e.merged_into IS NULL
   AND e.label IN ('Nautor Swan Swan 80', 'Nautor Swan Swan 98', 'Nautor Swan Swan 100 RS', 'Nautor Swan Swan 112')
   AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = e.entity_id AND c.attribute = 'admission_status' AND c.recorded_to IS NULL);
