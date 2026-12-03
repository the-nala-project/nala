-- The Nala Project: migration 89 — Little Harbor 58 (BJ Dec 3 2026: "yes to the little habor 58 move").
-- The fleet load filed seven 58s (hull ids LHB58001 to LHB58007, 1989-91) as Little Harbor 60 by measured length (59.3 ft). They move to a
-- new class. The 60's length and beam were the median of those seven, so they go too. Beau Geste (1994) stays a 60.
-- Lamlash (1990) is added as a customized 58 (BJ): hull made in Taiwan, yard not confirmed, so no builder-of-hull link. No hull id on file.
CREATE TEMP TABLE _v (onum text, nm text) ON COMMIT DROP;
INSERT INTO _v VALUES ('956607','ENTERTAINER'), ('952415','LIFE UNCHARTED'), ('957407','SUGAR'), ('966562','INTEGRITY'),
  ('970446','SOVEREIGNTY'), ('974302','MAGIC'), ('974238','TYCHE');

DO $$
DECLARE d60 uuid; d58 uuid; lh uuid; hood uuid; gob bigint; yat bigint; lam uuid; n int; b uuid;
BEGIN
  SELECT entity_id INTO d60 FROM core.entity WHERE entity_type = 'design' AND label = 'Little Harbor 60' AND merged_into IS NULL;
  IF d60 IS NULL THEN RAISE NOTICE 'Little Harbor 60 not on file: nothing to do'; RETURN; END IF;
  SELECT entity_id INTO lh FROM core.entity WHERE entity_type = 'party' AND label = 'Little Harbor' AND merged_into IS NULL;
  SELECT entity_id INTO hood FROM core.entity WHERE entity_type = 'party' AND label = 'Ted Hood Design Group' AND merged_into IS NULL;
  INSERT INTO bronze.source (tag, kind, url, title, publisher, fetched_at)
  SELECT x.tag, x.k, x.url, x.t, x.p, now() FROM (VALUES
    ('GOB-LH58', 'class_data', 'https://goodoldboat.com/saildata/boat/little-harbor-58/', 'Little Harbor 58', 'Good Old Boat'),
    ('YAT-LAMLASH', 'broker', 'https://www.yatco.com/yachts/lamlash-little-harbor-1990-272424/', 'Lamlash, Little Harbor, 1990', 'YATCO')) x(tag, k, url, t, p)
   WHERE NOT EXISTS (SELECT 1 FROM bronze.source s WHERE s.tag = x.tag);
  SELECT source_id INTO gob FROM bronze.source WHERE tag = 'GOB-LH58'; SELECT source_id INTO yat FROM bronze.source WHERE tag = 'YAT-LAMLASH';

  INSERT INTO core.entity (entity_type, label, created_by) VALUES ('design', 'Little Harbor 58', 'migration:89') RETURNING entity_id INTO d58;
  INSERT INTO core.claim (entity_id, attribute, value, source_id, locator, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
  SELECT d58, a, x, gob, 'class figure: https://goodoldboat.com/saildata/boat/little-harbor-58/', 'designed', 'migration:89', 'system', 'single_source', 'accepted',
         'migration:89', clock_timestamp(), 'Little Harbor 58 (BJ)', clock_timestamp()
    FROM (VALUES ('design_name', '"Little Harbor 58"'::jsonb), ('brand', '"Little Harbor"'), ('vessel_type', '"sail"'), ('design_era', '"classic"'), ('loa_ft', '58.0'),
      ('lwl_ft', '47.75'), ('beam_ft', '16.17'), ('draft_min_ft', '5.17'), ('draft_max_ft', '12.0'), ('displacement_lb', '66000'), ('ballast_lb', '19000'),
      ('hull_material', '"Fiberglass"')) q(a, x);
  INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason)
  SELECT f, t, r, gob, 'migration:89', 'system', 'single_source', 'accepted', 'migration:89', clock_timestamp(), 'Little Harbor 58 (BJ)'
    FROM (VALUES (hood, d58, 'designed'), (d58, lh, 'built_by')) q(f, t, r) WHERE f IS NOT NULL AND t IS NOT NULL;

  -- the seven, by official number and name together
  n := 0;
  FOR b IN SELECT e.entity_id FROM core.entity e JOIN _v v ON e.label LIKE v.nm || ' (Little Harbor 60 %) [USCG ' || v.onum || ']'
            WHERE e.entity_type = 'hull' AND e.merged_into IS NULL LOOP
    INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason)
    SELECT b, d58, 'instance_of_design', r.source_id, r.locator, 'migration:89', 'system', 'single_source', 'accepted', 'migration:89', clock_timestamp(),
           'hull id LHB58: a Little Harbor 58 (BJ)'
      FROM core.relationship r WHERE r.from_entity = b AND r.to_entity = d60 AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted';
    UPDATE core.relationship SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = 'migration:89', decided_at = clock_timestamp(),
           decision_reason = 'hull id LHB58: a Little Harbor 58, not a 60 (BJ)'
     WHERE from_entity = b AND to_entity = d60 AND rel_type = 'instance_of_design' AND recorded_to IS NULL AND status = 'accepted';
    UPDATE core.entity SET label = replace(label, 'Little Harbor 60', 'Little Harbor 58') WHERE entity_id = b;
    n := n + 1;
  END LOOP;
  IF n <> 7 THEN RAISE EXCEPTION 'expected seven Little Harbor 58s, found %', n; END IF;

  -- the figures and the catalog group follow the boats
  UPDATE core.claim SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = 'migration:89', decided_at = clock_timestamp(),
         decision_reason = 'median of the seven 58s, not of a 60'
   WHERE entity_id = d60 AND asserted_by = 'computed:class_figures' AND attribute IN ('beam_ft', 'loa_ft') AND recorded_to IS NULL AND status = 'accepted';
  UPDATE ref.design_cluster SET design_id = d58, model_name = 'Little Harbor 58' WHERE design_id = d60 AND builder = 'Little Harbor' AND length_ft = 59;

  IF NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_type = 'hull' AND merged_into IS NULL AND label LIKE 'LAMLASH (%') THEN
    INSERT INTO core.entity (entity_type, label, created_by) VALUES ('hull', 'LAMLASH (Little Harbor 58 1990) [YATCO 272424]', 'migration:89') RETURNING entity_id INTO lam;
    INSERT INTO core.claim (entity_id, attribute, value, source_id, locator, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at)
    SELECT lam, a, x, yat, 'YATCO 272424', 'broker_claimed', 'migration:89', 'system', 'broker_claimed', 'accepted', 'migration:89', clock_timestamp(), 'Lamlash (BJ)', clock_timestamp()
      FROM (VALUES ('name', '"LAMLASH"'::jsonb), ('year_built', '1990'), ('loa_ft', '59.0'), ('beam_ft', '16.17'), ('displacement_lb', '70500')) q(a, x);
    -- her drafts were only seen quoted in search results: pending, off the pages
    INSERT INTO core.claim (entity_id, attribute, value, locator, basis, asserted_by, asserted_kind, confidence, status)
    SELECT lam, a, x, 'broker text quoted in search results, Nov 25 2026', 'broker_claimed', 'migration:89', 'system', 'broker_claimed', 'proposed'
      FROM (VALUES ('draft_min_ft', '4.5'::jsonb), ('draft_max_ft', '11.5')) q(a, x);
    INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, note)
    VALUES (lam, d58, 'instance_of_design', yat, 'YATCO 272424', 'curator', 'curator', 'single_source', 'accepted', 'curator:bj', clock_timestamp(),
            'a Little Harbor 58, customized: not a class of her own (BJ)', 'customized: shallow underbody and one extra foot of length');
  END IF;
END $$;
