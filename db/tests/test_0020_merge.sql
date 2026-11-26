-- Test migration 20 inside run_one.sh's transaction (rolled back): merge Wellington BELLE into Hinckley Belle.
\i migrations/20261126000020_merge_entity.sql
SELECT core.merge_entity(
  (SELECT entity_id FROM core.entity WHERE entity_type='hull' AND label LIKE 'BELLE (Morris 36 2006) [Wellington%'),
  (SELECT entity_id FROM core.entity WHERE entity_type='hull' AND label LIKE 'Belle (Morris 36 2006) [Hinckley%'),
  'curator:test', 'same boat, two brokers') AS result;
-- survivor: its listings and facts now
SELECT r.rel_type, e.label FROM core.relationship r JOIN core.entity e ON e.entity_id = r.from_entity
 WHERE r.to_entity = (SELECT entity_id FROM core.entity WHERE label LIKE 'Belle (Morris 36 2006) [Hinckley%')
   AND r.rel_type = 'listing_of' AND r.recorded_to IS NULL;
SELECT attribute, value_text, status FROM core.claim
 WHERE entity_id = (SELECT entity_id FROM core.entity WHERE label LIKE 'Belle (Morris 36 2006) [Hinckley%')
   AND recorded_to IS NULL ORDER BY attribute, status;
-- the duplicate: nothing current left, merged_into set, logged
SELECT (SELECT count(*) FROM core.claim WHERE entity_id = e.entity_id AND recorded_to IS NULL) AS current_claims,
       merged_into IS NOT NULL AS merged,
       (SELECT count(*) FROM core.change_log WHERE entity_id = e.entity_id AND event_type = 'entities_merged') AS logged
  FROM core.entity e WHERE label LIKE 'BELLE (Morris 36 2006) [Wellington%';
