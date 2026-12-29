-- Jim Taylor as designer of the sailing Sabres he drew (curator, Dec 14 2026: "Yes, use them"). Source: his own office's list,
-- tayloryachtdesigns.com/designs/sabre-yachts/ (362, 402, 452, 426, 386, Spirit). Adds only; nothing is changed or removed.
BEGIN;
INSERT INTO core.entity (entity_type, label, created_by)
SELECT 'party', 'Jim Taylor', 'curator:bj' WHERE NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'party' AND label = 'Jim Taylor' AND merged_into IS NULL);
INSERT INTO core.claim (entity_id, attribute, value, evidence_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, multi_valued)
SELECT e.entity_id, 'party_role', '"naval_architect"', 'text', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), true
  FROM core.entity e WHERE e.entity_type = 'party' AND e.label = 'Jim Taylor' AND e.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = e.entity_id AND c.attribute = 'party_role' AND c.recorded_to IS NULL);
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT p.entity_id, d.entity_id, 'designed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(), 'Jim Taylor Yacht Designs'' own list of Sabre designs, tayloryachtdesigns.com/designs/sabre-yachts/'
  FROM core.entity p, core.entity d
 WHERE p.entity_type = 'party' AND p.label = 'Jim Taylor' AND p.merged_into IS NULL AND d.entity_type = 'design' AND d.merged_into IS NULL
   AND d.label IN ('Sabre 362', 'Sabre 362 (2000 on)', 'Sabre 386', 'Sabre 402', 'Sabre 402 (2000 on)', 'Sabre 426', 'Sabre 452', 'Sabre Spirit')
   AND NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.to_entity = d.entity_id AND x.rel_type = 'designed' AND x.recorded_to IS NULL AND x.status = 'accepted');
SELECT d.label AS class, p.label AS designer FROM core.relationship r JOIN core.entity p ON p.entity_id = r.from_entity JOIN core.entity d ON d.entity_id = r.to_entity
 WHERE r.rel_type = 'designed' AND r.recorded_to IS NULL AND r.status = 'accepted' AND p.label = 'Jim Taylor' ORDER BY 1;
COMMIT;
