-- The Nala Project: migration 76 — Sabre class names (BJ Dec 2: his Sabre guide, "Yes, apply").
-- Three digits = sail; plain two digits = older sail; two digits + cabin style or Sabreline = power. The fleet load named
-- classes by registered length, so later sailboats sat under the older boat's number.
--   Sabre 363 -> Sabre 362 (and its "(2000 on)" twin); Sabre 38 (2000 on) -> Sabre 386; Sabre 42 (2000 on) -> Sabre 426;
--   Sabre 36 (2000 on) -> Sabre Spirit; Sabre 44 -> Sabreline 43, power (hull numbers HWSL3, 43.5 ft), with its twin;
--   the 1983 HWS38 hull on Sabre 38 Express -> Sabre 38.
-- Not touched, for BJ: Sabre 45, 47, 53, Mk I / Mk II, the strays.
CREATE FUNCTION pg_temp.d(p text) RETURNS uuid LANGUAGE sql AS
$$ SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = p AND merged_into IS NULL $$;

DO $$
DECLARE a uuid; b uuid;
BEGIN
  -- 363 -> 362: fold the empty 362 into the fleet class, then swap the labels
  a := pg_temp.d('Sabre 362'); b := pg_temp.d('Sabre 363');
  IF b IS NOT NULL THEN
    IF a IS NOT NULL THEN
      PERFORM core.merge_entity(a, b, 'migration:76', 'the Sabre 363 is the Sabre 362 (BJ)');
      UPDATE core.entity SET label = 'Sabre 363' WHERE entity_id = a;
    END IF;
    UPDATE core.entity SET label = 'Sabre 362' WHERE entity_id = b;
    UPDATE core.entity SET label = 'Sabre 362 (2000 on)' WHERE entity_id = pg_temp.d('Sabre 363 (2000 on)');
    UPDATE ref.distinct_designs SET newer_design = 'Sabre 362' WHERE newer_design = 'Sabre 363';
  END IF;
  -- later sailboats under an older number
  FOR a, b IN SELECT pg_temp.d(x.f), pg_temp.d(x.t) FROM (VALUES ('Sabre 38 (2000 on)', 'Sabre 386'),
      ('Sabre 42 (2000 on)', 'Sabre 426'), ('Sabre 36 (2000 on)', 'Sabre Spirit')) x(f, t) LOOP
    IF a IS NOT NULL AND b IS NOT NULL THEN PERFORM core.merge_entity(a, b, 'migration:76', 'BJ''s Sabre guide'); END IF;
  END LOOP;
  -- 44 -> Sabreline 43, power
  UPDATE core.entity SET label = 'Sabreline 43' WHERE entity_id = pg_temp.d('Sabre 44');
  UPDATE core.entity SET label = 'Sabreline 43 (2000 on)' WHERE entity_id = pg_temp.d('Sabre 44 (2000 on)');
  FOR a IN SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND merged_into IS NULL
            AND label IN ('Sabreline 43', 'Sabreline 43 (2000 on)') LOOP
    UPDATE core.claim SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = 'migration:76',
           decided_at = clock_timestamp(), decision_reason = 'power, not sail: Sabreline 43 (BJ''s Sabre guide; HIN HWSL3)'
     WHERE entity_id = a AND attribute = 'vessel_type' AND recorded_to IS NULL AND status = 'accepted' AND value_text = 'sail';
    INSERT INTO core.claim (entity_id, attribute, value, valid_period, evidence_type, basis, asserted_by, asserted_kind,
                            confidence, status, decided_by, decided_at, decision_reason, accepted_at)
    SELECT a, 'vessel_type', c.value, c.valid_period, c.evidence_type, c.basis, 'curator', 'curator', 'curator_observed',
           'accepted', 'migration:76', clock_timestamp(), 'Sabreline 43 (BJ''s Sabre guide; HIN HWSL3)', clock_timestamp()
      FROM core.claim c WHERE c.entity_id = pg_temp.d('Sabre 38 Express') AND c.attribute = 'vessel_type'
       AND c.status = 'accepted' AND c.recorded_to IS NULL
       AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = a AND x.attribute = 'vessel_type' AND x.value_text = 'power'
                          AND x.status = 'accepted' AND x.recorded_to IS NULL);
  END LOOP;
  -- the 1983 HWS38 hull is a sailboat
  a := pg_temp.d('Sabre 38 Express'); b := pg_temp.d('Sabre 38');
  IF a IS NOT NULL AND b IS NOT NULL THEN
    WITH mv AS (
      UPDATE core.relationship r SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = 'migration:76',
             decided_at = clock_timestamp(), decision_reason = 'moved to Sabre 38: built before 1989, HIN HWS38'
       WHERE r.to_entity = a AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted'
         AND EXISTS (SELECT 1 FROM core.claim h WHERE h.entity_id = r.from_entity AND h.attribute = 'hin' AND h.status = 'accepted'
                        AND h.recorded_to IS NULL AND upper(h.value_text) LIKE 'HWS38%')
         AND EXISTS (SELECT 1 FROM core.claim y WHERE y.entity_id = r.from_entity AND y.attribute = 'year_built' AND y.status = 'accepted'
                        AND y.recorded_to IS NULL AND y.value_num < 1989)
      RETURNING r.*)
    INSERT INTO core.relationship (from_entity, to_entity, rel_type, role, valid_period, source_id, locator, asserted_by, asserted_kind,
                                   confidence, status, decided_by, decided_at, decision_reason, note)
    SELECT from_entity, b, 'instance_of_design', role, valid_period, source_id, locator, asserted_by, asserted_kind, confidence,
           'accepted', 'migration:76', clock_timestamp(), 'built before 1989, HIN HWS38', concat_ws('; ', note, 'moved from Sabre 38 Express')
      FROM mv;
  END IF;
END $$;
