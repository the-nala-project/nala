-- BJ Dec 11 2026: "move the morris to their new slot" -- the five 1994-97 boats on the catalog group "Morris 37"
-- (37 ft Morris Yachts) are Chuck Paine's Morris 38 (EVENTIDE 37.4 x 11.6 ft vs Morris 38 specs 37.42 x 11.58).
-- ARVILLA ANN (1948) is not a Paine boat and stays where she is. The 37 ft catalog group now points at Morris 38,
-- so later registry boats of that size land there. Rerunnable.
\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE m38 ON COMMIT DROP AS
SELECT r.rel_id, r.from_entity hull,
       (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Morris 38' AND merged_into IS NULL) m38
  FROM core.relationship r
  JOIN core.entity d ON d.entity_id = r.to_entity AND d.entity_type = 'design' AND d.label = 'Morris 37'
  JOIN core.claim c ON c.entity_id = r.from_entity AND c.attribute = 'official_number' AND c.recorded_to IS NULL
 WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL
   AND c.value_text IN ('999782', '1028088', '1049386', '1060566', '1054471');   -- EVENTIDE ACADIEN SALTY WINGS SECOND WIND
UPDATE core.relationship r SET recorded_to = now() FROM m38 WHERE r.rel_id = m38.rel_id;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT hull, m38, 'instance_of_design', 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj', now(),
       'BJ Dec 11 2026: a Morris 38 (Paine); registry size fits, was on the catalog group "Morris 37"'
  FROM m38 WHERE NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = m38.hull AND x.to_entity = m38.m38
                                AND x.rel_type = 'instance_of_design' AND x.recorded_to IS NULL);
UPDATE ref.design_cluster SET design_id = (SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = 'Morris 38' AND merged_into IS NULL)
 WHERE builder = 'Morris Yachts' AND length_ft = 37 AND year_min = 0 AND year_max = 9999;
SELECT 'Morris 38 hulls: ' || count(*) FROM core.relationship r JOIN core.entity d ON d.entity_id = r.to_entity
 WHERE d.label = 'Morris 38' AND d.entity_type = 'design' AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL;
COMMIT;
