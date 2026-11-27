-- Curation replay EXPORT (decision 71): every curator / rule decision on dev, keyed by things that are the same in any
-- rebuilt database: entity (type, label), attribute + value, source (url, content hash). Never database ids.
-- Run: db/curation/replay.sh export   (writes data/curation/replay.json)
\pset tuples_only on
\pset format unaligned
WITH ent AS (SELECT entity_id, entity_type AS t, label AS l FROM core.entity WHERE merged_into IS NULL)
SELECT jsonb_build_object(
  'made_at', now(),
  'ref', jsonb_build_object(
     'name_alias',          (SELECT coalesce(jsonb_agg(to_jsonb(x)), '[]') FROM ref.name_alias x),
     'power_exclusion',     (SELECT coalesce(jsonb_agg(to_jsonb(x)), '[]') FROM ref.power_exclusion x),
     'admission_exception', (SELECT coalesce(jsonb_agg(to_jsonb(x)), '[]') FROM ref.admission_exception x),
     'builder_mic',         (SELECT coalesce(jsonb_agg(to_jsonb(x)), '[]') FROM ref.builder_mic x),
     'distinct_designs',    (SELECT coalesce(jsonb_agg(to_jsonb(x)), '[]') FROM ref.distinct_designs x)),
  'catalog', (SELECT coalesce(jsonb_agg(jsonb_build_object('builder', c.builder, 'length_ft', c.length_ft, 'year_min', c.year_min,
                 'year_max', c.year_max, 'boats', c.boats, 'median_len', c.median_len, 'median_beam', c.median_beam,
                 'year_from', c.year_from, 'year_to', c.year_to, 'examples', c.examples, 'source', c.source,
                 'status', c.status, 'model_name', c.model_name, 'design', d.l, 'decided_by', c.decided_by)), '[]')
                FROM ref.design_cluster c LEFT JOIN ent d ON d.entity_id = c.design_id),
  'claims', (SELECT coalesce(jsonb_agg(jsonb_build_object('t', e.t, 'l', e.l, 'attr', c.attribute, 'value', c.value,
                 'url', s.url, 'hash', s.content_hash, 'status', c.status, 'by', c.decided_by, 'reason', c.decision_reason,
                 'kind', c.asserted_kind, 'basis', c.basis, 'confidence', c.confidence, 'note', c.note,
                 'from', lower(c.valid_period))), '[]')
               FROM core.claim c JOIN ent e ON e.entity_id = c.entity_id LEFT JOIN bronze.source s ON s.source_id = c.source_id
              WHERE c.recorded_to IS NULL AND c.status <> 'proposed'),
  'rels', (SELECT coalesce(jsonb_agg(jsonb_build_object('ft', f.t, 'fl', f.l, 'tt', t.t, 'tl', t.l, 'rel', r.rel_type, 'role', r.role,
                 'url', s.url, 'hash', s.content_hash, 'status', r.status, 'by', r.decided_by, 'reason', r.decision_reason,
                 'kind', r.asserted_kind)), '[]')
             FROM core.relationship r JOIN ent f ON f.entity_id = r.from_entity JOIN ent t ON t.entity_id = r.to_entity
             LEFT JOIN bronze.source s ON s.source_id = r.source_id
            WHERE r.recorded_to IS NULL AND r.status <> 'proposed'),
  'merges', (SELECT coalesce(jsonb_agg(jsonb_build_object('t', d.entity_type, 'dup', d.label, 'into', k.label)), '[]')
               FROM core.entity d JOIN core.entity k ON k.entity_id = d.merged_into
              -- merges are replayed by label: skip one whose label also has a live record on dev (BJ re-created the
              -- design after the merge, e.g. Sabre 35 on Nov 26 21:00), or prod would merge the live one (found Nov 27)
              WHERE NOT EXISTS (SELECT 1 FROM core.entity l WHERE l.entity_type = d.entity_type AND l.label = d.label
                                AND l.merged_into IS NULL))
);
