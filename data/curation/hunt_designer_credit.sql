-- C. Raymond Hunt Associates credited as designer on six Hunt Yachts classes that had none (BJ Dec 16 2026). Add only.
BEGIN;
INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
SELECT '268d31a3-c251-40ba-982c-6a77b26369e3'::uuid, e.entity_id, 'designed', 'curator:bj', 'curator', 'single_source', 'accepted', 'curator:bj', now(),
       'Hunt Yachts was founded to build the designs of C. Raymond Hunt Associates'
  FROM core.entity e
 WHERE e.entity_type = 'design' AND e.merged_into IS NULL
   AND e.entity_id IN ('ec19a6b1-7ff6-438e-9e10-4a07a4e7c5f1', 'e7a34460-20d1-4456-b06a-762d4748e6cb', 'fd4fa21d-70ee-4cad-9513-63ea00e73d3b',
                       '9d297ca3-4cb7-42d7-abff-c2c9f8254f93', 'a3f171b4-df47-4104-b12c-308f921f3b0a', 'beff5478-9f8a-400c-9141-e363acb2ec73')
   AND NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.to_entity = e.entity_id AND x.rel_type = 'designed' AND x.recorded_to IS NULL);
SELECT e.label AS credited FROM core.relationship r JOIN core.entity e ON e.entity_id = r.to_entity
 WHERE r.from_entity = '268d31a3-c251-40ba-982c-6a77b26369e3' AND r.rel_type = 'designed' AND r.status = 'accepted' AND r.recorded_to IS NULL ORDER BY 1;
COMMIT;
