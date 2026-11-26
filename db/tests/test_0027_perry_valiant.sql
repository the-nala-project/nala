-- Test migration 27 (rolled back)
\i migrations/20261126000027_perry_valiant.sql
\pset footer off
SELECT fe.label AS from_, r.rel_type, te.label AS to_, r.status FROM core.relationship r
  JOIN core.entity fe ON fe.entity_id = r.from_entity JOIN core.entity te ON te.entity_id = r.to_entity
 WHERE fe.label IN ('Robert Perry','Valiant 40','Valiant 42','Valiant 32') AND r.recorded_to IS NULL ORDER BY 1, 3;
SELECT subject, design_id IS NOT NULL AS linked FROM bronze.image WHERE subject = 'Valiant 40';
SELECT mic, builder, status FROM ref.builder_mic WHERE mic = 'VAL';
