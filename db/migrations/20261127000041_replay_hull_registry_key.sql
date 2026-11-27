-- The Nala Project: migration 41 — curation replay finds registry hulls by their registry number (prod load, Nov 27).
-- A fleet hull's label carries the design known when it was created: "CHARLIE (Hinckley 37 1998) [USCG 1069167]" on dev,
-- "CHARLIE (design to choose 1998) [USCG 1069167]" on a fresh load where two catalog designs fit. Same boat, other label.
-- When no record has the exact label, a hull label ending in "[USCG n]" or "[Canada n]" matches the one live hull whose
-- label ends the same way; never a guess when there are several.
CREATE OR REPLACE FUNCTION core.live_entity(p_type text, p_label text) RETURNS uuid LANGUAGE sql STABLE AS $f$
  WITH RECURSIVE m AS (
    SELECT entity_id, merged_into, 0 AS hop FROM core.entity WHERE entity_type = p_type AND label = p_label
    UNION ALL
    SELECT e.entity_id, e.merged_into, m.hop + 1 FROM core.entity e JOIN m ON e.entity_id = m.merged_into WHERE m.hop < 10),
  exact AS (SELECT entity_id FROM m WHERE merged_into IS NULL ORDER BY hop LIMIT 1),
  k AS (SELECT substring(p_label from '\[(?:USCG|Canada) [^\]]+\]$') AS key WHERE p_type = 'hull'),
  by_key AS (SELECT min(e.entity_id::text)::uuid AS entity_id FROM core.entity e, k
              WHERE k.key IS NOT NULL AND e.entity_type = 'hull' AND e.merged_into IS NULL AND right(e.label, length(k.key)) = k.key
             HAVING count(*) = 1)
  SELECT coalesce((SELECT entity_id FROM exact), (SELECT entity_id FROM by_key WHERE NOT EXISTS (SELECT 1 FROM exact)))
$f$;
