-- The Nala Project: migration 29 — auto-review policy for initial loads (decision 60, BJ Nov 27, 2026:
-- "no human can reasonably verify 13k ... automate that with some standard criteria for the initial load").
-- Rules accept facts that meet a clear standard; only true exceptions are left for BJ. Every automatic decision goes
-- through core.decide_claim (same history as a click) and records decided_by = p_by and the rule in decision_reason.
--   R1 government record: registry facts (USCG, Transport Canada) on boats with at most one candidate model
--   R2 one model:         a boat's model + builder links when it has exactly one candidate model
--   R3 strong match:      USCG facts matched to a broker boat by name + year + builder (not the "VERIFY" ones)
-- Never automatic: two candidate models, "VERIFY" matches, a value that contradicts one BJ already accepted.

CREATE FUNCTION core.auto_review(p_by text DEFAULT 'rule:initial-load-v1')
RETURNS TABLE (rule text, accepted bigint) LANGUAGE plpgsql AS $$
DECLARE c record; r1 bigint := 0; r2 bigint := 0; r3 bigint := 0; held bigint := 0;
BEGIN
  -- boats with at most one candidate model (two or more = BJ picks)
  CREATE TEMP TABLE _one_model ON COMMIT DROP AS
  SELECT h.entity_id FROM core.entity h
   WHERE h.entity_type = 'hull' AND h.merged_into IS NULL
     AND (SELECT count(*) FROM core.relationship r WHERE r.from_entity = h.entity_id AND r.rel_type = 'instance_of_design'
                                                  AND r.recorded_to IS NULL AND r.status <> 'rejected') <= 1;

  -- R1 + R3: registry facts
  FOR c IN
    SELECT cl.claim_id, cl.entity_id, cl.attribute, cl.value, cl.valid_period, cl.multi_valued, cl.asserted_by
      FROM core.claim cl JOIN _one_model o ON o.entity_id = cl.entity_id
     WHERE cl.status = 'proposed' AND cl.recorded_to IS NULL AND cl.basis = 'registry'
       AND coalesce(cl.note, '') NOT LIKE '%VERIFY%'
     ORDER BY cl.claim_id
  LOOP
    -- a different value BJ (or a rule) already accepted for the same fact and dates: leave it for BJ
    IF NOT c.multi_valued AND EXISTS (
         SELECT 1 FROM core.claim x WHERE x.entity_id = c.entity_id AND x.attribute = c.attribute AND x.status = 'accepted'
            AND x.recorded_to IS NULL AND x.valid_period && c.valid_period AND x.value <> c.value) THEN
      held := held + 1;
      CONTINUE;
    END IF;
    PERFORM core.decide_claim(c.claim_id, 'accepted', p_by,
      CASE WHEN c.asserted_by = 'extractor:uscg-v1' THEN 'R3 strong registry match (name + year + builder)'
           ELSE 'R1 government record (registry)' END);
    IF c.asserted_by = 'extractor:uscg-v1' THEN r3 := r3 + 1; ELSE r1 := r1 + 1; END IF;
  END LOOP;

  -- R2: model + builder links of boats with exactly one candidate model
  UPDATE core.relationship r
     SET status = 'accepted', decided_by = p_by, decided_at = clock_timestamp(), decision_reason = 'R2 one candidate model'
   WHERE r.status = 'proposed' AND r.recorded_to IS NULL AND r.rel_type IN ('instance_of_design', 'hull_built_by')
     AND r.from_entity IN (SELECT entity_id FROM _one_model)
     AND r.asserted_by IN ('extractor:uscg-fleet-v1', 'extractor:canada-v1');
  GET DIAGNOSTICS r2 = ROW_COUNT;

  RETURN QUERY VALUES ('R1 government record', r1), ('R2 one candidate model', r2),
                      ('R3 strong registry match', r3), ('held: contradicts an accepted value', held);
END $$;

COMMENT ON FUNCTION core.auto_review IS 'Initial-load auto-review policy v1 (decision 60): R1 registry facts, R2 single-model links, R3 strong USCG matches; exceptions left for the curator.';
