-- GOOD 2: 10 hulls with home port Newport: name, year, port, HIN (one attribute per claim row, read by index, only for the hulls kept)
WITH ports AS (
  SELECT c.entity_id, c.value_text AS home_port
  FROM core.claim c
  WHERE c.attribute = 'home_port' AND c.recorded_to IS NULL AND c.value_text ILIKE 'newport%'
)
SELECT e.entity_id, e.label, max(c.value_text) FILTER (WHERE c.attribute = 'year_built') AS year_built,
       min(p.home_port) AS home_port, max(c.value_text) FILTER (WHERE c.attribute = 'hin') AS hin
FROM ports p
JOIN core.entity e ON e.entity_id = p.entity_id AND e.entity_type = 'hull' AND e.merged_into IS NULL
LEFT JOIN core.claim c ON c.entity_id = e.entity_id AND c.recorded_to IS NULL AND c.attribute IN ('year_built','hin')
GROUP BY e.entity_id, e.label
ORDER BY e.label, e.entity_id
LIMIT 10;
