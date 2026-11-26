-- The Nala Project: migration 20 — merge a duplicate entity into the one BJ keeps (BJ Nov 26, 2026: "Yes, build it").
-- Use: the same boat listed by two brokers (BELLE at Hinckley and at Wellington).
-- Append-only (decision 25): nothing is edited or deleted. For the duplicate:
--   1. each current claim is COPIED onto the survivor (same value, source, dates, evidence), then the original is retired
--      ('superseded', reason 'merged into …'). An accepted claim stays accepted unless the survivor already has a
--      different accepted value for that fact: then the copy is 'proposed' for the curator to settle.
--      A copy is skipped when the survivor already holds the same value from the same source.
--   2. each current relationship (its listings, design, builder) is re-pointed the same way.
--   3. core.entity.merged_into is set (the change log records 'entities_merged').

CREATE FUNCTION core.merge_entity(p_dup uuid, p_into uuid, p_by text, p_reason text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE
  d core.entity; s core.entity; c core.claim; r core.relationship;
  why text; new_status text;
  n_claims int := 0; n_rels int := 0; n_skipped int := 0; n_to_review int := 0;
BEGIN
  SELECT * INTO d FROM core.entity WHERE entity_id = p_dup FOR UPDATE;
  SELECT * INTO s FROM core.entity WHERE entity_id = p_into FOR UPDATE;
  IF d.entity_id IS NULL OR s.entity_id IS NULL THEN RAISE EXCEPTION 'entity not found'; END IF;
  IF d.entity_id = s.entity_id THEN RAISE EXCEPTION 'cannot merge an entity into itself'; END IF;
  IF d.entity_type <> s.entity_type THEN RAISE EXCEPTION 'cannot merge a % into a %', d.entity_type, s.entity_type; END IF;
  IF d.merged_into IS NOT NULL OR s.merged_into IS NOT NULL THEN RAISE EXCEPTION 'one of them is already merged'; END IF;
  why := format('merged into %s (%s)%s', s.label, s.entity_id, COALESCE(': ' || p_reason, ''));

  -- 1. claims
  FOR c IN SELECT * FROM core.claim WHERE entity_id = p_dup AND recorded_to IS NULL
                                      AND status IN ('proposed','accepted','disputed') ORDER BY claim_id LOOP
    IF EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = p_into AND x.attribute = c.attribute AND x.value = c.value
                  AND x.source_id IS NOT DISTINCT FROM c.source_id AND x.recorded_to IS NULL AND x.status <> 'rejected') THEN
      n_skipped := n_skipped + 1;
    ELSE
      new_status := c.status;
      IF c.status = 'accepted' AND NOT c.multi_valued AND EXISTS (
           SELECT 1 FROM core.claim x WHERE x.entity_id = p_into AND x.attribute = c.attribute AND x.status = 'accepted'
              AND x.recorded_to IS NULL AND x.valid_period && c.valid_period) THEN
        new_status := 'proposed';          -- two accepted values disagree: the curator settles it
        n_to_review := n_to_review + 1;
      END IF;
      INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis,
                              asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason,
                              accepted_at, note)
      VALUES (p_into, c.attribute, c.value, c.valid_period, c.source_id, c.locator, c.evidence_type, c.basis,
              c.asserted_by, c.asserted_kind, c.confidence, new_status,
              CASE WHEN new_status = 'accepted' THEN c.decided_by END,
              CASE WHEN new_status = 'accepted' THEN c.decided_at END,
              CASE WHEN new_status = 'accepted' THEN c.decision_reason END,
              CASE WHEN new_status = 'accepted' THEN c.accepted_at END,
              concat_ws('; ', c.note, format('moved from merged duplicate %s (claim %s)', d.label, c.claim_id)));
      n_claims := n_claims + 1;
    END IF;
    UPDATE core.claim SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = p_by,
                          decided_at = clock_timestamp(), decision_reason = why
     WHERE claim_id = c.claim_id;
  END LOOP;

  -- 2. relationships, both directions
  FOR r IN SELECT * FROM core.relationship WHERE (from_entity = p_dup OR to_entity = p_dup) AND recorded_to IS NULL
                                             AND status IN ('proposed','accepted','disputed') ORDER BY rel_id LOOP
    IF NOT EXISTS (
         SELECT 1 FROM core.relationship x
          WHERE x.from_entity = CASE WHEN r.from_entity = p_dup THEN p_into ELSE r.from_entity END
            AND x.to_entity   = CASE WHEN r.to_entity   = p_dup THEN p_into ELSE r.to_entity END
            AND x.rel_type = r.rel_type AND x.recorded_to IS NULL AND x.status <> 'rejected')
       AND (CASE WHEN r.from_entity = p_dup THEN p_into ELSE r.from_entity END)
           <> (CASE WHEN r.to_entity = p_dup THEN p_into ELSE r.to_entity END) THEN
      INSERT INTO core.relationship (from_entity, to_entity, rel_type, role, valid_period, source_id, locator,
                                     asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, note)
      VALUES (CASE WHEN r.from_entity = p_dup THEN p_into ELSE r.from_entity END,
              CASE WHEN r.to_entity   = p_dup THEN p_into ELSE r.to_entity END,
              r.rel_type, r.role, r.valid_period, r.source_id, r.locator, r.asserted_by, r.asserted_kind, r.confidence,
              r.status, r.decided_by, r.decided_at, r.decision_reason,
              concat_ws('; ', r.note, format('moved from merged duplicate %s (rel %s)', d.label, r.rel_id)));
      n_rels := n_rels + 1;
    ELSE
      n_skipped := n_skipped + 1;
    END IF;
    UPDATE core.relationship SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = p_by,
                                 decided_at = clock_timestamp(), decision_reason = why
     WHERE rel_id = r.rel_id;
  END LOOP;

  -- 3. the duplicate now points at the survivor (logged as 'entities_merged')
  UPDATE core.entity SET merged_into = p_into, merged_at = clock_timestamp() WHERE entity_id = p_dup;

  RETURN jsonb_build_object('kept', s.label, 'merged', d.label, 'claims_moved', n_claims,
                            'relationships_moved', n_rels, 'already_there', n_skipped, 'to_review', n_to_review);
END $$;

COMMENT ON FUNCTION core.merge_entity IS 'Merge duplicate p_dup into p_into: copy current claims/relationships, retire the originals, set merged_into. Append-only (decision 25).';
