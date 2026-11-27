-- The Nala Project: migration 38 — curation replay (decision 71: production starts empty; BJ chose "Replay file").
-- core.replay_curation(file) re-applies dev's decisions to a freshly loaded database. Everything is matched by natural keys
-- (entity type + label, attribute + value, source url + content hash), never database ids. Safe to run again: anything already
-- decided the same way is skipped. Whatever it cannot place is counted and sampled in the result, never guessed.
-- Order: rule tables -> merges -> catalog -> facts -> links.

-- The live record behind a label: the unmerged one, or the one it was merged into (follows merge chains)
CREATE FUNCTION core.live_entity(p_type text, p_label text) RETURNS uuid LANGUAGE sql STABLE AS $f$
  WITH RECURSIVE m AS (
    SELECT entity_id, merged_into, 0 AS hop FROM core.entity WHERE entity_type = p_type AND label = p_label
    UNION ALL
    SELECT e.entity_id, e.merged_into, m.hop + 1 FROM core.entity e JOIN m ON e.entity_id = m.merged_into WHERE m.hop < 10)
  SELECT entity_id FROM m WHERE merged_into IS NULL ORDER BY hop LIMIT 1
$f$;

CREATE FUNCTION core.replay_curation(p jsonb, p_by text DEFAULT 'replay:dev') RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE
  r record; eid uuid; kid uuid; cid bigint; cur text; did uuid; fid uuid; tid uuid; sid bigint; rid bigint;
  out jsonb := '{}'; n_ok int; n_same int; n_miss int; miss jsonb;
BEGIN
  -- 1. rule tables: production gets exactly dev's lists (names, power list, builder codes, exceptions, distinct designs)
  DELETE FROM ref.name_alias;          INSERT INTO ref.name_alias          SELECT * FROM jsonb_populate_recordset(NULL::ref.name_alias, p->'ref'->'name_alias');
  DELETE FROM ref.power_exclusion;     INSERT INTO ref.power_exclusion     SELECT * FROM jsonb_populate_recordset(NULL::ref.power_exclusion, p->'ref'->'power_exclusion');
  DELETE FROM ref.admission_exception; INSERT INTO ref.admission_exception SELECT * FROM jsonb_populate_recordset(NULL::ref.admission_exception, p->'ref'->'admission_exception');
  DELETE FROM ref.builder_mic;         INSERT INTO ref.builder_mic         SELECT * FROM jsonb_populate_recordset(NULL::ref.builder_mic, p->'ref'->'builder_mic');
  DELETE FROM ref.distinct_designs;    INSERT INTO ref.distinct_designs    SELECT * FROM jsonb_populate_recordset(NULL::ref.distinct_designs, p->'ref'->'distinct_designs');
  out := out || jsonb_build_object('rule_tables', 'mirrored');

  -- 2. merges (duplicate boats BJ merged)
  n_ok := 0; n_same := 0; n_miss := 0; miss := '[]';
  FOR r IN SELECT * FROM jsonb_to_recordset(p->'merges') AS x(t text, dup text, "into" text) LOOP
    SELECT entity_id INTO eid FROM core.entity WHERE entity_type = r.t AND label = r.dup AND merged_into IS NULL;
    kid := core.live_entity(r.t, r."into");
    IF eid IS NULL AND EXISTS (SELECT 1 FROM core.entity WHERE entity_type = r.t AND label = r.dup AND merged_into IS NOT NULL) THEN n_same := n_same + 1;
    ELSIF eid IS NULL OR kid IS NULL THEN n_miss := n_miss + 1; miss := miss || to_jsonb(r.dup || ' -> ' || r."into");
    ELSIF eid = kid THEN n_same := n_same + 1;
    ELSE PERFORM core.merge_entity(eid, kid, p_by, 'replay of a dev merge'); n_ok := n_ok + 1; END IF;
  END LOOP;
  out := out || jsonb_build_object('merges', jsonb_build_object('applied', n_ok, 'already', n_same, 'missing', n_miss, 'examples', jsonb_path_query_array(miss, '$[0 to 9]')));

  -- 3. catalog: BJ's names, sail/power/skip and year splits, by builder + length + first year
  n_ok := 0; n_miss := 0;
  FOR r IN SELECT * FROM jsonb_to_recordset(p->'catalog') AS x(builder text, length_ft int, year_min int, year_max int, boats int,
             median_len numeric, median_beam numeric, year_from int, year_to int, examples text, source text, status text,
             model_name text, design text, decided_by text) LOOP
    did := core.live_entity('design', r.design);
    IF r.design IS NOT NULL AND did IS NULL THEN n_miss := n_miss + 1; END IF;
    INSERT INTO ref.design_cluster (builder, length_ft, year_min, year_max, boats, median_len, median_beam, year_from, year_to,
                                    examples, source, status, model_name, design_id, decided_by, decided_at)
    VALUES (r.builder, r.length_ft, r.year_min, r.year_max, r.boats, r.median_len, r.median_beam, r.year_from, r.year_to,
            r.examples, r.source, r.status, r.model_name, did, coalesce(r.decided_by, p_by), now())
    ON CONFLICT (builder, length_ft, year_min) DO UPDATE SET year_max = EXCLUDED.year_max, status = EXCLUDED.status,
            model_name = EXCLUDED.model_name, design_id = coalesce(EXCLUDED.design_id, ref.design_cluster.design_id),
            decided_by = EXCLUDED.decided_by, decided_at = now()
      WHERE (ref.design_cluster.status, ref.design_cluster.model_name, ref.design_cluster.year_max, ref.design_cluster.design_id)
            IS DISTINCT FROM (EXCLUDED.status, EXCLUDED.model_name, EXCLUDED.year_max, coalesce(EXCLUDED.design_id, ref.design_cluster.design_id));
    n_ok := n_ok + 1;
  END LOOP;
  out := out || jsonb_build_object('catalog', jsonb_build_object('groups', n_ok, 'design_not_found', n_miss));

  -- 4. facts: find the same fact (entity, attribute, value, source); give it dev's status. Curator-made facts are created if absent.
  n_ok := 0; n_same := 0; n_miss := 0; miss := '[]';
  FOR r IN SELECT * FROM jsonb_to_recordset(p->'claims') AS x(t text, l text, attr text, value jsonb, url text, hash text, status text,
             "by" text, reason text, kind text, basis text, confidence text, note text, "from" date) LOOP
    eid := core.live_entity(r.t, r.l);
    IF eid IS NULL AND r.kind = 'curator' THEN
      INSERT INTO core.entity (entity_type, label) VALUES (r.t, r.l) RETURNING entity_id INTO eid;
    END IF;
    IF eid IS NULL THEN n_miss := n_miss + 1; miss := miss || to_jsonb(r.l || ' / ' || r.attr); CONTINUE; END IF;
    sid := (SELECT source_id FROM bronze.source WHERE url IS NOT DISTINCT FROM r.url AND content_hash IS NOT DISTINCT FROM r.hash ORDER BY source_id LIMIT 1);
    SELECT claim_id, status INTO cid, cur FROM core.claim
     WHERE entity_id = eid AND attribute = r.attr AND value = r.value AND recorded_to IS NULL
       AND (source_id IS NOT DISTINCT FROM sid OR r.url IS NULL) ORDER BY claim_id LIMIT 1;
    IF cid IS NULL AND r.kind = 'curator' THEN
      INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, basis, asserted_by, asserted_kind, confidence, note)
      VALUES (eid, r.attr, r.value, daterange(r."from", NULL), sid, coalesce(r.basis, 'curator_observed'), p_by, 'curator',
              coalesce(r.confidence, 'curator_observed'), r.note)
      RETURNING claim_id, status INTO cid, cur;
    END IF;
    IF cid IS NULL THEN n_miss := n_miss + 1; miss := miss || to_jsonb(r.l || ' / ' || r.attr); CONTINUE; END IF;
    IF cur = r.status THEN n_same := n_same + 1; CONTINUE; END IF;
    PERFORM core.decide_claim(cid, r.status, coalesce(r."by", p_by), coalesce(r.reason, 'replay of a dev decision'));
    n_ok := n_ok + 1;
  END LOOP;
  out := out || jsonb_build_object('facts', jsonb_build_object('applied', n_ok, 'already', n_same, 'missing', n_miss, 'examples', jsonb_path_query_array(miss, '$[0 to 9]')));

  -- 5. links: same idea (from, to, type, role, source)
  n_ok := 0; n_same := 0; n_miss := 0; miss := '[]';
  FOR r IN SELECT * FROM jsonb_to_recordset(p->'rels') AS x(ft text, fl text, tt text, tl text, rel text, role text, url text, hash text,
             status text, "by" text, reason text, kind text) LOOP
    fid := core.live_entity(r.ft, r.fl);
    tid := core.live_entity(r.tt, r.tl);
    IF r.kind = 'curator' THEN
      IF fid IS NULL THEN INSERT INTO core.entity (entity_type, label) VALUES (r.ft, r.fl) RETURNING entity_id INTO fid; END IF;
      IF tid IS NULL THEN INSERT INTO core.entity (entity_type, label) VALUES (r.tt, r.tl) RETURNING entity_id INTO tid; END IF;
    END IF;
    IF fid IS NULL OR tid IS NULL THEN n_miss := n_miss + 1; miss := miss || to_jsonb(r.fl || ' ' || r.rel || ' ' || r.tl); CONTINUE; END IF;
    sid := (SELECT source_id FROM bronze.source WHERE url IS NOT DISTINCT FROM r.url AND content_hash IS NOT DISTINCT FROM r.hash ORDER BY source_id LIMIT 1);
    SELECT rel_id, status INTO rid, cur FROM core.relationship
     WHERE from_entity = fid AND to_entity = tid AND rel_type = r.rel AND role IS NOT DISTINCT FROM r.role AND recorded_to IS NULL
     ORDER BY rel_id LIMIT 1;
    IF rid IS NULL AND r.kind = 'curator' THEN
      INSERT INTO core.relationship (from_entity, to_entity, rel_type, role, source_id, asserted_by, asserted_kind)
      VALUES (fid, tid, r.rel, r.role, sid, p_by, 'curator') RETURNING rel_id, status INTO rid, cur;
    END IF;
    IF rid IS NULL THEN n_miss := n_miss + 1; miss := miss || to_jsonb(r.fl || ' ' || r.rel || ' ' || r.tl); CONTINUE; END IF;
    IF cur = r.status THEN n_same := n_same + 1; CONTINUE; END IF;
    UPDATE core.relationship SET status = r.status, decided_by = coalesce(r."by", p_by), decided_at = clock_timestamp(),
           decision_reason = coalesce(r.reason, 'replay of a dev decision') WHERE rel_id = rid;
    n_ok := n_ok + 1;
  END LOOP;
  out := out || jsonb_build_object('links', jsonb_build_object('applied', n_ok, 'already', n_same, 'missing', n_miss, 'examples', jsonb_path_query_array(miss, '$[0 to 9]')));
  RETURN out;
END $$;

COMMENT ON FUNCTION core.replay_curation(jsonb, text) IS 'Re-applies a curation export (db/curation/export.sql) by natural keys; decision 71';
