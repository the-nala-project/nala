-- Ted Hood as designer on the sailing Little Harbor pages (BJ Dec 14 2026: "Yes, all of them").
-- Run AFTER little_harbor_44.sql and hood_51.sql. Adds only. Safe to repeat.
-- Left out on purpose:
--   Little Harbor 36: its 49 boats are all Union Yacht Co hulls, 1975-1988, 11.3 ft beam, with no Little Harbor hull number (the Union 36).
--   Little Harbor 42 (2000 on): jet boats (hull numbers LHB42J...). Little Harbor 40: no boats, jet-sized placeholder. All WhisperJets.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Ted Hood Design Group' AND merged_into IS NULL) <> 1
  THEN RAISE EXCEPTION 'expected one Ted Hood Design Group'; END IF;
END $$;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT h.entity_id, d.entity_id, 'designed', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(), 'All the sailing Little Harbors, BJ Dec 14 2026'
  FROM core.entity h JOIN core.entity d ON d.entity_type = 'design' AND d.merged_into IS NULL
   AND d.label IN ('Little Harbor 37', 'Little Harbor 38', 'Little Harbor 42', 'Little Harbor 43', 'Little Harbor 46', 'Little Harbor 48',
                   'Little Harbor 50', 'Little Harbor 51', 'Little Harbor 53', 'Little Harbor 53 Ketch Rig', 'Little Harbor 54',
                   'Little Harbor 60', 'Little Harbor 62', 'Little Harbor 63', 'Little Harbor 68', 'Little Harbor 70', 'Little Harbor Custom')
 WHERE h.entity_type = 'party' AND h.label = 'Ted Hood Design Group' AND h.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.to_entity = d.entity_id AND x.rel_type = 'designed' AND x.recorded_to IS NULL AND x.status = 'accepted');
SELECT d.label, coalesce(string_agg(p.label, ', '), '(none)') AS designer
  FROM core.entity d LEFT JOIN core.relationship r ON r.to_entity = d.entity_id AND r.rel_type = 'designed' AND r.recorded_to IS NULL AND r.status = 'accepted'
  LEFT JOIN core.entity p ON p.entity_id = r.from_entity
 WHERE d.entity_type = 'design' AND d.merged_into IS NULL AND d.label LIKE 'Little Harbor%' GROUP BY 1 ORDER BY 1;
COMMIT;
