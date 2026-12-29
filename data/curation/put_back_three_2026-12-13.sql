-- BJ Dec 13 2026: MOONLIGHT beam back to 11.75; board down and board up both recorded on MOONLIGHT, SIROCCO and REGULUS.
-- draft_max_ft = board down, draft_min_ft = board up. Every value is copied from a listing claim we already hold, with its source.
-- Nothing is deleted: the figure replaced stays in history. Running it twice changes nothing.
\set ON_ERROR_STOP on
BEGIN;
DO $$
DECLARE p record; s core.claim; n bigint; why text := 'BJ Dec 13 2026: draft board down and board up both recorded; beam put back';
BEGIN
  FOR p IN SELECT * FROM (VALUES
      ('17b2df6c-892e-477e-8392-a38c16114647'::uuid, 'MOONLIGHT', 'beam_ft',      11.75, 'beam_ft'),
      ('17b2df6c-892e-477e-8392-a38c16114647',       'MOONLIGHT', 'draft_max_ft',  9.25, 'draft_max_ft'),
      ('17b2df6c-892e-477e-8392-a38c16114647',       'MOONLIGHT', 'draft_max_ft',  4.75, 'draft_min_ft'),
      ('4ce630b1-e5bc-4368-bb19-b8a764512425',       'SIROCCO',   'draft_max_ft', 14.0,  'draft_max_ft'),
      ('4ce630b1-e5bc-4368-bb19-b8a764512425',       'SIROCCO',   'draft_max_ft',  7.17, 'draft_min_ft'),
      ((SELECT DISTINCT entity_id FROM core.claim WHERE claim_id = 92749), 'REGULUS', 'draft_max_ft', 11.0, 'draft_max_ft'),
      ((SELECT DISTINCT entity_id FROM core.claim WHERE claim_id = 92749), 'REGULUS', 'draft_max_ft', 5.92, 'draft_min_ft')
    ) v(id, boat, from_attr, val, to_attr) LOOP
    IF NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_id = p.id AND label LIKE p.boat || ' (%' AND merged_into IS NULL) THEN
      RAISE EXCEPTION '%: boat not as expected, nothing changed', p.boat; END IF;
    CONTINUE WHEN EXISTS (SELECT 1 FROM core.claim WHERE entity_id = p.id AND attribute = p.to_attr AND value_num = p.val
                                                     AND status = 'accepted' AND recorded_to IS NULL);
    -- the listing figure to use: one still waiting in the queue first, else the newest in history
    SELECT * INTO s FROM core.claim WHERE entity_id = p.id AND attribute = p.from_attr AND value_num = p.val AND status <> 'rejected'
     ORDER BY (recorded_to IS NULL) DESC, claim_id DESC LIMIT 1;
    IF s.claim_id IS NULL THEN RAISE EXCEPTION '% %: no listing says %, nothing changed', p.boat, p.from_attr, p.val; END IF;
    IF s.recorded_to IS NULL AND p.from_attr = p.to_attr THEN n := s.claim_id;
    ELSE
      INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind, confidence, note)
      VALUES (s.entity_id, p.to_attr, s.value, s.valid_period, s.source_id, s.locator, s.evidence_type, s.basis, s.asserted_by, s.asserted_kind, s.confidence, s.note)
      RETURNING claim_id INTO n;
    END IF;
    PERFORM core.decide_claim(n, 'accepted', 'curator:bj', why);
  END LOOP;
END $$;
COMMIT;
SELECT left(e.label, 45) AS boat, max(c.value_num) FILTER (WHERE attribute = 'beam_ft') AS beam,
       max(c.value_num) FILTER (WHERE attribute = 'draft_max_ft') AS board_down, max(c.value_num) FILTER (WHERE attribute = 'draft_min_ft') AS board_up
  FROM core.claim c JOIN core.entity e USING (entity_id)
 WHERE c.status = 'accepted' AND c.recorded_to IS NULL
   AND c.entity_id IN ('17b2df6c-892e-477e-8392-a38c16114647', '4ce630b1-e5bc-4368-bb19-b8a764512425', (SELECT entity_id FROM core.claim WHERE claim_id = 92749))
 GROUP BY 1 ORDER BY 1;
