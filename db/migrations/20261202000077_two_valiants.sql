-- The Nala Project: migration 77 — two Canadian Valiants left with no model (BJ Dec 2: "Yes, do it").
-- The Canada load linked each twice to Valiant 40 and both copies were rejected as duplicates. The HIN names the model:
--   LIL' GRASSHOPPER VAL40300L192, 1992 -> Valiant 40;  BELLATRIX VAL42163L203, 2003 -> Valiant 42 (2000 on).
-- New links only; the rejected ones stay on record. Decided by BJ, so the boats leave his list.
DO $$
DECLARE x record; h uuid; d uuid; b uuid;
BEGIN
  SELECT entity_id INTO b FROM core.entity WHERE entity_type = 'party' AND label = 'Valiant Yachts' AND merged_into IS NULL;
  FOR x IN SELECT * FROM (VALUES ('VAL40300L192', 'Valiant 40', 'Valiant 40 1992'),
                                 ('VAL42163L203', 'Valiant 42 (2000 on)', 'Valiant 42 2003')) v(hin, design, short) LOOP
    SELECT e.entity_id INTO h FROM core.entity e JOIN core.claim c ON c.entity_id = e.entity_id AND c.attribute = 'hin'
       AND c.recorded_to IS NULL AND c.status = 'accepted' AND upper(c.value_text) = x.hin
     WHERE e.entity_type = 'hull' AND e.merged_into IS NULL AND e.label LIKE '%[Canada %' LIMIT 1;
    SELECT entity_id INTO d FROM core.entity WHERE entity_type = 'design' AND label = x.design AND merged_into IS NULL;
    CONTINUE WHEN h IS NULL OR d IS NULL;
    INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence,
                                   status, decided_by, decided_at, decision_reason, note)
    SELECT h, t.to_id, t.rel, s.source_id, s.locator, 'curator:bj', 'curator', 'curator_observed', 'accepted', 'curator:bj',
           clock_timestamp(), 'HIN ' || x.hin || ' names the model (migration 77)', 'HIN ' || x.hin
      FROM (VALUES (d, 'instance_of_design'), (b, 'hull_built_by')) t(to_id, rel)
      LEFT JOIN LATERAL (SELECT r.source_id, r.locator FROM core.relationship r WHERE r.from_entity = h
                          AND r.rel_type = 'instance_of_design' ORDER BY r.rel_id LIMIT 1) s ON true
     WHERE t.to_id IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = h AND r.rel_type = t.rel
                          AND r.status = 'accepted' AND r.recorded_to IS NULL);
    UPDATE core.entity SET label = regexp_replace(label, 'design to choose \d{4}', x.short) WHERE entity_id = h;
  END LOOP;
END $$;
