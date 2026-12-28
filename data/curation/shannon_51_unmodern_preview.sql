-- READ-ONLY. What came onto Shannon 51 from "Shannon 51 (2000 on)" in this morning's merge (BJ Dec 28 2026). These are taken back.
SELECT 'fact' AS what, c.attribute, coalesce(c.value_text, c.value::text) AS value, c.status FROM core.claim c
  JOIN core.entity d ON d.entity_id = c.entity_id AND d.label = 'Shannon 51' AND d.entity_type = 'design' AND d.merged_into IS NULL
 WHERE c.recorded_to IS NULL AND c.note LIKE '%moved from merged duplicate Shannon 51 (2000 on) (claim %'
UNION ALL
SELECT 'link', r.rel_type, (SELECT label FROM core.entity WHERE entity_id = CASE WHEN r.from_entity = d.entity_id THEN r.to_entity ELSE r.from_entity END), r.status
  FROM core.relationship r JOIN core.entity d ON d.entity_id IN (r.from_entity, r.to_entity) AND d.label = 'Shannon 51' AND d.entity_type = 'design' AND d.merged_into IS NULL
 WHERE r.recorded_to IS NULL AND r.note LIKE '%moved from merged duplicate Shannon 51 (2000 on) (rel %'
ORDER BY 1, 2;
