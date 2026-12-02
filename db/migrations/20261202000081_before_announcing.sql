-- The Nala Project: migration 81 — before announcing (BJ Dec 2: "Yes, fix them").
-- 1. KISMET (Sou'wester 51, 1992, official number 979884) came in twice, once from each broker: one boat, two listings.
-- 2. Wooden work boats filed as Morris Yachts by a builder's surname (Morris Duet, J. Scott Morris, D. L. Morris, Morris Carlson), and a
--    1942 wooden Hinckley filed as the fiberglass 38: out of those classes, on BJ's list (rule-rejected, off the pages).
DO $$
DECLARE a uuid; b uuid; e uuid;
BEGIN
  SELECT entity_id INTO a FROM core.entity WHERE entity_type = 'hull' AND merged_into IS NULL AND label LIKE 'KISMET (Hinckley Sou''wester 51 1992) [Wellington%' AND label NOT LIKE '%engine';
  SELECT entity_id INTO b FROM core.entity WHERE entity_type = 'hull' AND merged_into IS NULL AND label = 'KISMET (Hinckley Sou''wester 51 1992) [Curtis Stokes 2860860]';
  IF a IS NOT NULL AND b IS NOT NULL THEN PERFORM core.merge_entity(b, a, 'migration:81', 'same boat, official number 979884, two brokers'); END IF;
  FOR e IN SELECT x.entity_id FROM core.entity x JOIN core.claim c ON c.entity_id = x.entity_id AND c.attribute = 'official_number' AND c.recorded_to IS NULL
             AND c.status = 'accepted' WHERE x.entity_type = 'hull' AND x.merged_into IS NULL
             AND c.value_text IN ('254005', '255787', '267419', '298208', '509845', '258845') LOOP
    UPDATE core.relationship SET status = 'rejected', decided_by = 'rule:not-this-yard', decided_at = clock_timestamp(),
           decision_reason = 'wooden, before the yard built this class: BJ to choose'
     WHERE from_entity = e AND rel_type = 'instance_of_design' AND recorded_to IS NULL AND status = 'accepted';
    -- the builder link goes too, except RICLAUMAR, which Hinckley did build
    UPDATE core.relationship r SET status = 'rejected', decided_by = 'rule:not-this-yard', decided_at = clock_timestamp(),
           decision_reason = 'another builder named Morris'
      FROM core.entity p WHERE p.entity_id = r.to_entity AND p.label LIKE 'Morris%' AND r.from_entity = e AND r.rel_type = 'hull_built_by'
       AND r.recorded_to IS NULL AND r.status = 'accepted';
  END LOOP;
END $$;
