-- The Nala Project: migration 80 — Hinckley 48, 49 and Sou'wester 50 (BJ Dec 2: "Yes, apply it").
-- The fleet load filed every 48-49 ft Hinckley as "Hinckley 49". Coast Guard measurements separate the models:
--   48 (Tripp, 1965-75): 48.4 x 13.0.  49 (center-cockpit ketch, 1971-77): 48.4-48.5 x 13.4.  Sou'wester 50 (Hank Hinckley, drawn
--   from Tripp's 48; 1975 on): 50.6-50.7 x 13.0; 16 of them were not on file. Two Sou'wester 51s (HIN HRH51) added.
-- Doubtful boats (GRACE 1970, GRACE O'MALLEY, RANSOM, ALCHEMIST) leave the class as rule-rejected: BJ's curation items, off the pages.
CREATE FUNCTION pg_temp.d(p text) RETURNS uuid LANGUAGE sql AS
$$ SELECT entity_id FROM core.entity WHERE entity_type = 'design' AND label = p AND merged_into IS NULL $$;
CREATE FUNCTION pg_temp.p(x text) RETURNS uuid LANGUAGE sql AS
$$ SELECT entity_id FROM core.entity WHERE entity_type = 'party' AND label = x AND merged_into IS NULL LIMIT 1 $$;
-- official numbers on file, once (looking each one up in core.claim took minutes)
CREATE TEMP TABLE _hn AS SELECT c.value_text AS onum, e.entity_id FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id
   AND e.entity_type = 'hull' AND e.merged_into IS NULL WHERE c.attribute = 'official_number' AND c.recorded_to IS NULL AND c.status = 'accepted';
CREATE INDEX ON _hn (onum);
CREATE FUNCTION pg_temp.h(o text) RETURNS uuid LANGUAGE sql AS $$ SELECT entity_id FROM _hn WHERE onum = o LIMIT 1 $$;
CREATE FUNCTION pg_temp.fact(e uuid, a text, v jsonb, b text, src bigint, loc text, period daterange, why text) RETURNS void LANGUAGE sql AS $$
  INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by, asserted_kind,
                          confidence, status, decided_by, decided_at, decision_reason, accepted_at)
  SELECT e, a, v, period, src, loc, CASE WHEN b = 'registry' THEN 'registry' ELSE 'text' END, b, 'migration:80', 'system', 'single_source',
         'accepted', 'migration:80', clock_timestamp(), why, clock_timestamp()
   WHERE v IS NOT NULL AND v <> 'null'::jsonb
     AND NOT EXISTS (SELECT 1 FROM core.claim x WHERE x.entity_id = e AND x.attribute = a AND x.recorded_to IS NULL AND x.status = 'accepted') $$;
CREATE FUNCTION pg_temp.link(f uuid, t uuid, r text, src bigint, loc text, why text) RETURNS void LANGUAGE sql AS $$
  INSERT INTO core.relationship (from_entity, to_entity, rel_type, source_id, locator, asserted_by, asserted_kind, confidence, status,
                                 decided_by, decided_at, decision_reason)
  SELECT f, t, r, src, loc, 'migration:80', 'system', 'single_source', 'accepted', 'migration:80', clock_timestamp(), why
   WHERE f IS NOT NULL AND t IS NOT NULL
     AND NOT EXISTS (SELECT 1 FROM core.relationship x WHERE x.from_entity = f AND x.to_entity = t AND x.rel_type = r AND x.recorded_to IS NULL AND x.status = 'accepted') $$;

DO $$
DECLARE d49 uuid; d48 uuid; d50 uuid; d51 uuid; dup uuid; hk uuid; s48 bigint; s50 bigint; n int; v record; e uuid; o text; loc text; m daterange; uscg bigint; snap text;
BEGIN
  d49 := pg_temp.d('Hinckley 49'); d50 := pg_temp.d('Hinckley 50 Sou''wester'); dup := pg_temp.d('Hinckley 50 Souwester');
  d51 := pg_temp.d('Hinckley Sou''wester 51'); hk := pg_temp.p('Hinckley');
  IF d49 IS NULL OR d50 IS NULL THEN RAISE NOTICE 'classes not on file: nothing to do'; RETURN; END IF;
  SELECT max(snapshot) INTO snap FROM bronze.uscg_snapshot; SELECT source_id INTO uscg FROM bronze.uscg_snapshot WHERE snapshot = snap;
  m := daterange((snap || '-01')::date, NULL);
  INSERT INTO bronze.source (tag, kind, url, title, publisher, fetched_at)
  SELECT x.tag, 'class_data', x.url, x.t, 'Good Old Boat', now() FROM (VALUES
    ('GOB-HINCKLEY48', 'https://goodoldboat.com/saildata/boat/hinckley-48/', 'Hinckley 48'),
    ('GOB-SW50', 'https://www.goodoldboat.com/saildata/boat/hinckley-souwester-50-yawl', 'Hinckley Sou''wester 50')) x(tag, url, t)
   WHERE NOT EXISTS (SELECT 1 FROM bronze.source s WHERE s.tag = x.tag);
  SELECT source_id INTO s48 FROM bronze.source WHERE tag = 'GOB-HINCKLEY48'; SELECT source_id INTO s50 FROM bronze.source WHERE tag = 'GOB-SW50';

  -- 48
  d48 := pg_temp.d('Hinckley 48');
  IF d48 IS NULL THEN INSERT INTO core.entity (entity_type, label, created_by) VALUES ('design', 'Hinckley 48', 'migration:80') RETURNING entity_id INTO d48; END IF;
  PERFORM pg_temp.fact(d48, a, x, 'designed', s48, 'class figure: https://goodoldboat.com/saildata/boat/hinckley-48/', '(,)', 'Hinckley 48 (BJ)')
     FROM (VALUES ('design_name', '"Hinckley 48"'::jsonb), ('brand', '"Hinckley"'), ('vessel_type', '"sail"'), ('design_era', '"classic"'), ('design_year', '1965'), ('loa_ft', '48.25'),
                  ('lwl_ft', '34.17'), ('beam_ft', '13.0'), ('draft_min_ft', '5.17'), ('draft_max_ft', '11.75'), ('displacement_lb', '36000'), ('hulls_built', '8')) q(a, x);
  PERFORM pg_temp.link(pg_temp.p('Bill Tripp Jr.'), d48, 'designed', s48, NULL, 'Hinckley 48: W. H. Tripp Jr.');
  PERFORM pg_temp.link(d48, hk, 'built_by', s48, NULL, 'Hinckley 48');
  FOREACH o IN ARRAY ARRAY['522821','537603','561096','564073','563972'] LOOP   -- HALCYON MAGGIE ARGYLL VALKYRIE DARK STAR
    e := pg_temp.h(o); CONTINUE WHEN e IS NULL;
    UPDATE core.relationship SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = 'migration:80', decided_at = clock_timestamp(),
           decision_reason = 'a Hinckley 48, not a 49: registered beam 13.0 ft (BJ)'
     WHERE from_entity = e AND to_entity = d49 AND rel_type = 'instance_of_design' AND recorded_to IS NULL AND status = 'accepted';
    PERFORM pg_temp.link(e, d48, 'instance_of_design', uscg, 'USCG O.N. ' || o, 'registered 48.4 x 13.0 ft: Hinckley 48 (BJ)');
    UPDATE core.entity SET label = replace(label, 'design to choose', 'Hinckley 48') WHERE entity_id = e;
  END LOOP;
  -- 49 stays; its boats are settled
  FOREACH o IN ARRAY ARRAY['954904','543883','542430','538535','544029','553223','553464','549868','547722','550560','558382','577387','584642'] LOOP
    UPDATE core.entity SET label = replace(label, 'design to choose', 'Hinckley 49') WHERE entity_id = pg_temp.h(o);
  END LOOP;
  -- doubtful: out of the class, on BJ's list
  FOR e IN SELECT pg_temp.h(x) FROM unnest(ARRAY['529553','999634','978163']) x UNION ALL
           SELECT entity_id FROM core.entity WHERE entity_type = 'hull' AND merged_into IS NULL AND label LIKE 'RANSOM%[Canada 845774]' LOOP
    UPDATE core.relationship SET status = 'rejected', decided_by = 'rule:hinckley-48-49', decided_at = clock_timestamp(),
           decision_reason = 'not clearly a Hinckley 49: BJ to choose the class'
     WHERE from_entity = e AND to_entity = d49 AND rel_type = 'instance_of_design' AND recorded_to IS NULL AND status = 'accepted';
  END LOOP;
  -- the 49's figures came from a mixed size group (beam 15.3)
  UPDATE ref.design_cluster SET design_id = NULL WHERE design_id = d49 AND builder = 'Hinckley' AND length_ft = 49;
  UPDATE core.claim SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = 'migration:80', decided_at = clock_timestamp(),
         decision_reason = 'median of a mixed size group'
   WHERE entity_id = d49 AND asserted_by = 'computed:class_figures' AND attribute IN ('beam_ft', 'loa_ft') AND recorded_to IS NULL AND status = 'accepted';
  INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, decision_reason, accepted_at, locator)
  SELECT d49, 'beam_ft', '13.4', 'class_proxy', 'migration:80', 'system', 'proxy', 'accepted', 'migration:80', clock_timestamp(), 'registered beams', clock_timestamp(),
         'median of 13 boats registered with the U.S. Coast Guard'
   WHERE NOT EXISTS (SELECT 1 FROM core.claim WHERE entity_id = d49 AND attribute = 'beam_ft' AND recorded_to IS NULL AND status = 'accepted');

  -- 50: one class, the two spellings merged
  IF dup IS NOT NULL THEN PERFORM core.merge_entity(dup, d50, 'migration:80', 'one class, two spellings (BJ)'); END IF;
  UPDATE core.entity SET label = 'Hinckley Sou''wester 50' WHERE entity_id = d50;
  UPDATE core.claim SET status = 'superseded', recorded_to = clock_timestamp(), decided_by = 'migration:80', decided_at = clock_timestamp(), decision_reason = 'class renamed'
   WHERE entity_id = d50 AND attribute = 'design_name' AND recorded_to IS NULL AND status IN ('accepted', 'proposed');
  PERFORM pg_temp.fact(d50, a, x, 'designed', s50, 'class figure: https://www.goodoldboat.com/saildata/boat/hinckley-souwester-50-yawl', '(,)', 'Sou''wester 50 (BJ)')
     FROM (VALUES ('design_name', '"Hinckley Sou''wester 50"'::jsonb), ('vessel_type', '"sail"'), ('design_era', '"classic"'), ('loa_ft', '50.67'), ('lwl_ft', '36.42'),
                  ('beam_ft', '13.0'), ('draft_min_ft', '5.75'), ('draft_max_ft', '10.0'), ('displacement_lb', '36600'), ('hulls_built', '25')) q(a, x);
  PERFORM pg_temp.link(d50, d48, 'derived_from', s50, NULL, 'drawn from the Tripp 48, about two feet longer (BJ; Good Old Boat)');
  PERFORM pg_temp.link(d50, hk, 'built_by', s50, NULL, 'Sou''wester 50');
  UPDATE core.relationship r SET status = 'accepted', decided_by = 'migration:80', decided_at = clock_timestamp(), decision_reason = 'registered 50.7 x 13.0 ft (BJ)'
    FROM core.entity x WHERE x.entity_id = r.from_entity AND x.label LIKE 'GRACE (Hinckley 50 Sou''wester 1976)%' AND r.to_entity = d50
     AND r.rel_type = 'instance_of_design' AND r.status = 'proposed' AND r.recorded_to IS NULL;

  -- boats not on file: 16 Sou'wester 50s and two 51s
  FOR v IN SELECT u.*, k.cls FROM bronze.uscg_vessel u JOIN (SELECT x, '50' AS cls FROM unnest(ARRAY['569270','572342','572567','632796','580036','596834','591562','600846','611256',
              '611528','619707','619553','634379','633922','639922','918619']) x UNION ALL SELECT x, '51' FROM unnest(ARRAY['685750','902713']) x) k ON k.x = u.official_number
            WHERE u.snapshot = snap AND NOT EXISTS (SELECT 1 FROM _hn WHERE onum = u.official_number) LOOP
    INSERT INTO core.entity (entity_type, label, created_by) VALUES ('hull', format('%s (Hinckley Sou''wester %s %s) [USCG %s]', v.vessel_name, v.cls, v.build_year, v.official_number), 'migration:80')
      RETURNING entity_id INTO e;
    loc := 'USCG VesselID ' || v.vessel_id;
    PERFORM pg_temp.fact(e, 'official_number', to_jsonb(v.official_number::text), 'registry', uscg, loc, '(,)', 'Coast Guard file');
    PERFORM pg_temp.fact(e, 'name', to_jsonb(v.vessel_name::text), 'registry', uscg, loc, m, 'Coast Guard file');
    PERFORM pg_temp.fact(e, 'year_built', to_jsonb(v.build_year::int), 'registry', uscg, loc, '(,)', 'Coast Guard file');
    PERFORM pg_temp.fact(e, 'hin', to_jsonb(coalesce(nullif(v.hin, ''), CASE WHEN v.hull_number LIKE 'HRH%' THEN v.hull_number END)::text), 'registry', uscg, loc, '(,)', 'Coast Guard file');
    PERFORM pg_temp.fact(e, 'hull_no', to_jsonb(CASE WHEN v.hull_number NOT LIKE 'HRH%' THEN nullif(v.hull_number, '') END::text), 'registry', uscg, loc, '(,)', 'Coast Guard file');
    PERFORM pg_temp.fact(e, 'call_sign', to_jsonb(nullif(v.call_sign, '')::text), 'registry', uscg, loc, '(,)', 'Coast Guard file');
    PERFORM pg_temp.fact(e, 'home_port', to_jsonb(concat_ws(', ', nullif(v.hailing_port, ''), nullif(v.hailing_port_state, ''))::text), 'registry', uscg, loc, m, 'Coast Guard file');
    PERFORM pg_temp.fact(e, 'uscg_status', '"documented"', 'registry', uscg, 'USCG monthly file', m, 'Coast Guard file');
    PERFORM pg_temp.link(e, CASE v.cls WHEN '50' THEN d50 ELSE d51 END, 'instance_of_design', uscg, loc,
            CASE v.cls WHEN '50' THEN 'registered 50-50.7 x 13.0 ft: Sou''wester 50 (BJ)' ELSE 'HIN HRH51: Sou''wester 51 (BJ)' END);
    PERFORM pg_temp.link(e, hk, 'hull_built_by', uscg, loc, 'Coast Guard file');
  END LOOP;
END $$;

-- the boats that were "design to choose" never got their builder
SELECT pg_temp.link(pg_temp.h(x), pg_temp.p('Hinckley'), 'hull_built_by', (SELECT source_id FROM bronze.uscg_snapshot ORDER BY snapshot DESC LIMIT 1), 'USCG O.N. ' || x, 'Coast Guard file')
  FROM unnest(ARRAY['522821','537603','561096','564073','563972','954904','543883','542430','538535','544029','553223','553464','549868','547722','550560','558382','577387','584642']) x;
DROP TABLE _hn;
