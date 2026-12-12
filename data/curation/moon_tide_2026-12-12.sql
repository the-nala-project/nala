-- BJ Dec 12 2026: "Yes, add her" -- MOON TIDE (USCG 1218913, TMY38007J809, 2009) is Morris 38 hull no. 7 by her hull number.
-- She moves from the hidden twin "Morris 37 (2000 on)" to Morris 38: an exception to the 1999 split (migration 69).
-- A re-run of gold.split_modern would move her off again; check her after one. The old link is retired, not deleted. Rerunnable.
\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE mt ON COMMIT DROP AS
SELECT r.rel_id, r.from_entity hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Morris 38' AND merged_into IS NULL) m38
  FROM core.relationship r
  JOIN core.entity d ON d.entity_id = r.to_entity AND d.entity_type = 'design' AND d.label = 'Morris 37 (2000 on)'
  JOIN core.claim c ON c.entity_id = r.from_entity AND c.attribute = 'official_number' AND c.recorded_to IS NULL
 WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND c.value_text = '1218913';
UPDATE core.relationship r SET recorded_to = now(), decided_by = 'curator:bj', decided_at = now(),
       decision_reason = 'BJ Dec 12 2026: moved to Morris 38, hull no. 7 by her HIN TMY38007J809'
  FROM mt WHERE r.rel_id = mt.rel_id;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, m38, 'instance_of_design', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(),
       'BJ Dec 12 2026: Morris 38 hull no. 7 by her HIN TMY38007J809; kept on the main class although built 2009'
  FROM mt WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = mt.hull AND x.to_entity = mt.m38
                               AND x.rel_type = 'instance_of_design' AND x.recorded_to IS NULL);
SELECT d.label, count(*) FROM core.relationship r JOIN core.entity d ON d.entity_id = r.to_entity
 WHERE d.label IN ('Morris 38', 'Morris 37 (2000 on)') AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL GROUP BY 1;
COMMIT;
