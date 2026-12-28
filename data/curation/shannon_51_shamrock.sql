-- BJ Dec 28 2026 (two YachtWorld listings of 1984 Shannon Aegean 51s; Aegean 51 is Shannon's name for the 51).
-- 1. Stray Shannon 51 classes ("Shannon 51 Aegan Center Cockpit Ketch" and the like) merge into Shannon 51, boats and all.
-- 2. SHAMROCK is on file twice: the Coast Guard's (USCG 684811) and a Curtis Stokes listing's. They merge into the Coast Guard's
--    ONLY if the listing record carries the same official number or HIN; otherwise nothing is merged and the reason is printed.
-- MERGES = destructive by the standing rules: complete backup BEFORE (BEFORE=1), BJ sees the preview and types yes. Append-only, rerunnable.
\set ON_ERROR_STOP on
BEGIN;
DO $$
DECLARE k uuid; r record; uscg constant uuid := 'eaa0df0f-0285-4932-8f14-55702d972b8d'; lst constant uuid := '87231582-b808-4f1a-9196-c9ff46ef7b57';
BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND label = 'Shannon 51' AND merged_into IS NULL) <> 1 THEN RAISE EXCEPTION 'expected exactly one Shannon 51'; END IF;
  SELECT entity_id INTO k FROM core.entity WHERE entity_type = 'design' AND label = 'Shannon 51' AND merged_into IS NULL;
  FOR r IN SELECT entity_id, label FROM core.entity d WHERE d.entity_type = 'design' AND d.merged_into IS NULL AND d.label <> 'Shannon 51' AND d.label NOT ILIKE '%(2000 on)%'
             AND (d.label ILIKE 'Shannon%Aeg%' OR d.label ILIKE 'Shannon 51 %' OR d.label ILIKE 'Shannon Aegan%') LOOP
    PERFORM core.merge_entity(r.entity_id, k, 'curator:bj', 'Aegean 51 is the Shannon 51; one page (BJ Dec 28 2026)');
    RAISE NOTICE 'class merged into Shannon 51: %', r.label;
  END LOOP;
  IF (SELECT merged_into FROM core.entity WHERE entity_id = lst) IS NOT NULL THEN RAISE NOTICE 'SHAMROCK already merged'; RETURN; END IF;
  IF EXISTS (SELECT 1 FROM core.claim a JOIN core.claim b ON b.attribute = a.attribute AND b.recorded_to IS NULL AND b.status = 'accepted'
               AND upper(regexp_replace(coalesce(b.value_text, b.value::text), '[^A-Za-z0-9]', '', 'g')) = upper(regexp_replace(coalesce(a.value_text, a.value::text), '[^A-Za-z0-9]', '', 'g'))
              WHERE a.entity_id = uscg AND b.entity_id = lst AND a.attribute IN ('official_number', 'hin') AND a.recorded_to IS NULL AND a.status = 'accepted') THEN
    PERFORM core.merge_entity(lst, uscg, 'curator:bj', 'same boat: the listing carries her Coast Guard number or HIN (BJ Dec 28 2026)');
    RAISE NOTICE 'SHAMROCK: the listing record merged into the Coast Guard record';
  ELSE
    RAISE NOTICE 'SHAMROCK NOT merged: the listing record does not carry USCG 684811 or the same HIN. Both stay, both on the Shannon 51 page.';
  END IF;
END $$;
SELECT split_part(h.label, ' [', 1) AS boat_on_shannon_51 FROM core.relationship r JOIN core.entity d ON d.entity_id = r.to_entity AND d.label = 'Shannon 51' AND d.merged_into IS NULL
  JOIN core.entity h ON h.entity_id = r.from_entity AND h.merged_into IS NULL WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted' ORDER BY 1;
COMMIT;
