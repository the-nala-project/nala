-- AVALON (1993) is on file twice in the Shannon Custom Downeast 36: her Coast Guard record (label with [USCG ...]) and the record from
-- her HMY listing ("Avalon", asking $249,900). Same boat. BJ Jan 1 2027 00:19: "yes" to merging them, after a complete backup (BEFORE=1).
-- core.merge_entity keeps the Coast Guard record and folds the listing record into it (claims copied, originals retired, merged_into set).
-- Stops with no change unless exactly two live hulls are in the class, both named AVALON, both 1993, exactly one with [USCG in its label.
\set ON_ERROR_STOP on
BEGIN;
DO $$
DECLARE cls uuid; keep uuid; dup uuid; n int;
BEGIN
  SELECT entity_id INTO cls FROM core.entity WHERE entity_type = 'design' AND label = 'Shannon Custom Downeast 36' AND merged_into IS NULL;
  IF cls IS NULL THEN RAISE EXCEPTION 'no Shannon Custom Downeast 36 class: nothing changed'; END IF;
  CREATE TEMP TABLE h ON COMMIT DROP AS
  SELECT DISTINCT e.entity_id, e.label, e.created_at FROM core.relationship r JOIN core.entity e ON e.entity_id = r.from_entity AND e.merged_into IS NULL AND e.entity_type = 'hull'
   WHERE r.to_entity = cls AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected';
  SELECT count(*) INTO n FROM h;
  IF n = 1 THEN RAISE NOTICE 'only one AVALON left in the class: already merged, nothing to do'; RETURN; END IF;
  IF n <> 2 THEN RAISE EXCEPTION 'expected 2 hulls in the class, found %: nothing changed, ask BJ', n; END IF;
  IF (SELECT count(*) FROM h WHERE EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = h.entity_id AND c.attribute = 'name'
        AND c.recorded_to IS NULL AND upper(c.value_text) IN ('AVALON', '"AVALON"'))) <> 2
    AND (SELECT count(*) FROM h WHERE upper(label) LIKE 'AVALON%') <> 2
  THEN RAISE EXCEPTION 'the two hulls are not both AVALON: nothing changed, ask BJ'; END IF;
  SELECT entity_id INTO keep FROM h WHERE label LIKE '%[USCG%';
  SELECT entity_id INTO dup FROM h WHERE label NOT LIKE '%[USCG%';
  IF keep IS NULL OR dup IS NULL OR (SELECT count(*) FROM h WHERE label LIKE '%[USCG%') <> 1 THEN RAISE EXCEPTION 'expected exactly one Coast Guard record: nothing changed, ask BJ'; END IF;
  RAISE NOTICE 'keeping %, merging %', (SELECT label FROM h WHERE entity_id = keep), (SELECT label FROM h WHERE entity_id = dup);
  PERFORM core.merge_entity(dup, keep, 'curator:bj', 'same boat: AVALON 1993, Coast Guard record and HMY listing (BJ Jan 1 2027)');
END $$;
COMMIT;
