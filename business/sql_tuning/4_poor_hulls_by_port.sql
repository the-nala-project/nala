-- POOR version of GOOD 2: same rows, written badly on purpose
SELECT DISTINCT e.entity_id, e.label,
  (SELECT max(c.value_text) FROM core.claim c WHERE c.entity_id::text = e.entity_id::text   -- cast on the key: index unusable
      AND lower(c.attribute) = 'year_built' AND c.recorded_to IS NULL) AS year_built,
  (SELECT min(c.value_text) FROM core.claim c WHERE c.entity_id::text = e.entity_id::text
      AND lower(c.attribute) = 'home_port' AND c.recorded_to IS NULL AND lower(c.value_text) LIKE 'newport%') AS home_port,
  (SELECT max(c.value_text) FROM core.claim c WHERE c.entity_id::text = e.entity_id::text
      AND lower(c.attribute) = 'hin' AND c.recorded_to IS NULL) AS hin                       -- the whole table read again for each hull
FROM core.entity e
WHERE lower(e.entity_type) = 'hull' AND e.merged_into IS NULL
  AND e.entity_id::text IN (SELECT c.entity_id::text FROM core.claim c
      WHERE lower(c.attribute) = 'home_port' AND c.recorded_to IS NULL AND lower(c.value_text) LIKE 'newport%')
ORDER BY e.label, e.entity_id
LIMIT 10;
