\i migrations/20261127000037_block_island_40.sql
\pset footer off
SELECT f.label AS from_, r.rel_type, t.label AS to_, r.status FROM core.relationship r
  JOIN core.entity f ON f.entity_id = r.from_entity JOIN core.entity t ON t.entity_id = r.to_entity
 WHERE t.label = 'Block Island 40' ORDER BY 2, 1;
