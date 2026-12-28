-- READ-ONLY preview for shannon_51_shamrock.sql: what would move and whether the two SHAMROCKs prove to be one boat.
\set ON_ERROR_STOP on
\echo '== stray Shannon 51 classes that would fold into Shannon 51, and their boats'
SELECT d.label AS stray_class, coalesce(split_part(h.label, ' [', 1), '(no boats)') AS boat
  FROM core.entity d
  LEFT JOIN core.relationship r ON r.to_entity = d.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted'
  LEFT JOIN core.entity h ON h.entity_id = r.from_entity AND h.merged_into IS NULL
 WHERE d.entity_type = 'design' AND d.merged_into IS NULL AND d.label <> 'Shannon 51'
   AND (d.label ILIKE 'Shannon%Aeg%' OR d.label ILIKE 'Shannon 51 %' OR d.label ILIKE 'Shannon Aegan%') AND d.label NOT ILIKE '%(2000 on)%'
 ORDER BY 1, 2;
\echo '== the two SHAMROCK records: their registry numbers, HIN and year'
SELECT h.entity_id, split_part(h.label, ' [', 1) AS label, c.attribute, coalesce(c.value_text, c.value_num::text, c.value::text) AS value
  FROM core.entity h JOIN core.claim c ON c.entity_id = h.entity_id AND c.recorded_to IS NULL AND c.status = 'accepted'
 WHERE h.entity_id IN ('eaa0df0f-0285-4932-8f14-55702d972b8d', '87231582-b808-4f1a-9196-c9ff46ef7b57')
   AND c.attribute IN ('official_number', 'hin', 'year_built', 'hull_no', 'home_port')
 ORDER BY c.attribute, h.entity_id;
