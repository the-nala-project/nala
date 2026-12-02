-- The Nala Project: migration 69 — classic vs modern (BJ Dec 2 2026): "ALL boats with similar or same names from the same
-- manufacturer: built before 1999 [through 1999] we call them the class; after 1999 the modern version. It's arbitrary but
-- generally will make a good differentiation. The Hinckleys are the problem child: their runs of the same design are epic long."
-- Modern versions are set aside for now (not deleted):
--   * a class whose hulls on file are ALL built 2000 or later is marked design_era = 'modern'
--   * a class with hulls on both sides gets a twin "<class> (2000 on)", marked modern, with the class's own facts and links copied;
--     its 2000+ hulls move to the twin (the old link is retired, a new one recorded: undoable, nothing deleted)
--   * hulls with no build year stay in the classic class
-- Modern classes are left out of gold.design_production, so out of the home, Sail and Power lists, the Buyer's Guide, search,
-- State of the Fleet and the builder/designer pages; their pages and their hulls' dossiers still open by direct link.
-- The split is NOT run by this migration: run  SELECT * FROM gold.split_modern(2000, 'rule:1999-split');  (staging first).

INSERT INTO core.attribute_def (attribute, entity_types, datatype, unit, multi_valued, description) VALUES
  ('design_era', '{design}', 'text', NULL, false, 'classic | modern: modern versions (built 2000 on) are set aside for now (migration 69, BJ Dec 2 2026)')
ON CONFLICT (attribute) DO NOTHING;

CREATE FUNCTION gold.is_modern(p_design uuid) RETURNS boolean LANGUAGE sql STABLE AS $$
  SELECT EXISTS (SELECT 1 FROM core.claim WHERE entity_id = p_design AND attribute = 'design_era' AND value_text = 'modern'
                   AND status = 'accepted' AND recorded_to IS NULL)
$$;

CREATE OR REPLACE VIEW gold.design_production AS
WITH h AS (
         SELECT r.to_entity AS design_id,
            r.from_entity AS hull_id,
            ( SELECT (c.value_num)::integer AS value_num
                   FROM core.claim c
                  WHERE ((c.entity_id = r.from_entity) AND (c.attribute = 'year_built'::text) AND (c.status = 'accepted'::text) AND (c.recorded_to IS NULL))
                 LIMIT 1) AS year_built,
            ( SELECT c.value_text
                   FROM core.claim c
                  WHERE ((c.entity_id = r.from_entity) AND (c.attribute = 'hull_no'::text) AND (c.status = 'accepted'::text) AND (c.recorded_to IS NULL))
                 LIMIT 1) AS hull_no
           FROM (core.relationship r
             JOIN core.entity e ON (((e.entity_id = r.from_entity) AND (e.merged_into IS NULL))))
          WHERE ((r.rel_type = 'instance_of_design'::text) AND (r.status = 'accepted'::text) AND (r.recorded_to IS NULL) AND (NOT (EXISTS ( SELECT 1
                   FROM core.claim a
                  WHERE ((a.entity_id = r.from_entity) AND (a.attribute = 'admission_status'::text) AND (a.value_text = 'rejected'::text) AND (a.status = 'accepted'::text) AND (a.recorded_to IS NULL))))))
        )
 SELECT d.entity_id AS design_id,
    d.label AS design,
    count(*) AS hulls_on_file,
    min(h.year_built) AS first_year,
    max(h.year_built) AS last_year,
    ( SELECT jsonb_object_agg(z."dec", z.n) AS jsonb_object_agg
           FROM ( SELECT COALESCE(((((h2.year_built / 10) * 10))::text || 's'::text), 'unknown'::text) AS "dec",
                    count(*) AS n
                   FROM h h2
                  WHERE (h2.design_id = d.entity_id)
                  GROUP BY COALESCE(((((h2.year_built / 10) * 10))::text || 's'::text), 'unknown'::text)) z) AS by_decade,
    array_remove(array_agg(DISTINCT h.hull_no), NULL::text) AS hull_numbers
   FROM (h
     JOIN core.entity d ON (((d.entity_id = h.design_id) AND (d.merged_into IS NULL) AND (NOT gold.is_modern(d.entity_id)))))
  GROUP BY d.entity_id, d.label;

-- The split. Returns one row per class it touched. Safe to run again (it only acts on hulls still in a classic class).
CREATE FUNCTION gold.split_modern(p_cut int, p_by text)
RETURNS TABLE (design text, action text, hulls_moved int, twin text)
LANGUAGE plpgsql AS $$
DECLARE
  d record; tw uuid; n int;
BEGIN
  FOR d IN
    WITH h AS (
      SELECT r.to_entity AS did, r.rel_id,
             (SELECT c.value_num::int FROM core.claim c WHERE c.entity_id = r.from_entity AND c.attribute = 'year_built'
                AND c.recorded_to IS NULL AND c.status <> 'rejected' ORDER BY c.status = 'accepted' DESC, c.recorded_from DESC LIMIT 1) AS y
        FROM core.relationship r JOIN core.entity e ON e.entity_id = r.from_entity AND e.merged_into IS NULL
       WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected')
    SELECT x.entity_id, x.label, count(*) FILTER (WHERE h.y < p_cut) AS old, count(*) FILTER (WHERE h.y >= p_cut) AS new,
           count(*) FILTER (WHERE h.y IS NULL) AS unknown
      FROM h JOIN core.entity x ON x.entity_id = h.did AND x.entity_type = 'design' AND x.merged_into IS NULL
     WHERE NOT gold.is_modern(x.entity_id)
     GROUP BY x.entity_id, x.label
    HAVING count(*) FILTER (WHERE h.y >= p_cut) > 0
  LOOP
    IF d.old = 0 AND d.unknown = 0 THEN
      -- every hull on file is modern: the class itself is the modern version
      INSERT INTO core.claim (entity_id, attribute, value, valid_period, basis, asserted_by, asserted_kind, confidence, status,
                              decided_by, decided_at, accepted_at, note)
      VALUES (d.entity_id, 'design_era', to_jsonb('modern'::text), daterange(current_date, NULL), 'curator_observed', p_by, 'curator',
              'curator_observed', 'accepted', p_by, now(), now(), format('all %s hulls on file built %s or later', d.new, p_cut));
      design := d.label; action := 'marked modern'; hulls_moved := 0; twin := NULL; RETURN NEXT;
      CONTINUE;
    END IF;
    -- the twin "<class> (2000 on)": found again on a re-run, else made with the class's facts and links
    SELECT e.entity_id INTO tw FROM core.entity e WHERE e.entity_type = 'design' AND e.merged_into IS NULL
       AND e.label = d.label || ' (' || p_cut || ' on)' LIMIT 1;
    IF tw IS NULL THEN
      INSERT INTO core.entity (entity_type, label, created_by) VALUES ('design', d.label || ' (' || p_cut || ' on)', p_by)
      RETURNING entity_id INTO tw;
      INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, locator, evidence_type, basis, asserted_by,
                              asserted_kind, confidence, status, decided_by, decided_at, accepted_at, multi_valued, note)
      SELECT tw, c.attribute, c.value, c.valid_period, c.source_id, c.locator, c.evidence_type, c.basis, p_by, c.asserted_kind,
             c.confidence, c.status, CASE WHEN c.status = 'accepted' THEN p_by END, CASE WHEN c.status = 'accepted' THEN now() END,
             CASE WHEN c.status = 'accepted' THEN now() END, c.multi_valued, coalesce(c.note || ' · ', '') || 'copied from ' || d.label
        FROM core.claim c WHERE c.entity_id = d.entity_id AND c.recorded_to IS NULL AND c.status <> 'rejected'
         AND c.attribute NOT IN ('design_era', 'hulls_built');
      INSERT INTO core.claim (entity_id, attribute, value, valid_period, basis, asserted_by, asserted_kind, confidence, status,
                              decided_by, decided_at, accepted_at, note)
      VALUES (tw, 'design_era', to_jsonb('modern'::text), daterange(current_date, NULL), 'curator_observed', p_by, 'curator',
              'curator_observed', 'accepted', p_by, now(), now(), format('the %s-on version of %s', p_cut, d.label));
      -- links: built by / derived from (out of the class) and designed / derived from (into it)
      INSERT INTO core.relationship (from_entity, to_entity, rel_type, role, valid_period, source_id, locator, asserted_by, asserted_kind,
                                     confidence, status, decided_by, decided_at, note)
      SELECT tw, r.to_entity, r.rel_type, r.role, r.valid_period, r.source_id, r.locator, p_by, r.asserted_kind, r.confidence, r.status,
             CASE WHEN r.status = 'accepted' THEN p_by END, CASE WHEN r.status = 'accepted' THEN now() END, 'copied from ' || d.label
        FROM core.relationship r WHERE r.from_entity = d.entity_id AND r.recorded_to IS NULL AND r.status <> 'rejected'
         AND r.rel_type IN ('built_by', 'derived_from')
      UNION ALL
      SELECT r.from_entity, tw, r.rel_type, r.role, r.valid_period, r.source_id, r.locator, p_by, r.asserted_kind, r.confidence, r.status,
             CASE WHEN r.status = 'accepted' THEN p_by END, CASE WHEN r.status = 'accepted' THEN now() END, 'copied from ' || d.label
        FROM core.relationship r WHERE r.to_entity = d.entity_id AND r.recorded_to IS NULL AND r.status <> 'rejected'
         AND r.rel_type IN ('designed', 'derived_from');
    END IF;
    -- move the modern hulls: retire each link to the class and record the same link to the twin
    WITH mv AS (
      UPDATE core.relationship r SET recorded_to = now(), decided_by = p_by, decided_at = now(),
             decision_reason = format('built %s or later: moved to %s (%s)', p_cut, d.label || ' (' || p_cut || ' on)', p_by)
       WHERE r.to_entity = d.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
         AND (SELECT c.value_num::int FROM core.claim c WHERE c.entity_id = r.from_entity AND c.attribute = 'year_built'
                AND c.recorded_to IS NULL AND c.status <> 'rejected' ORDER BY c.status = 'accepted' DESC, c.recorded_from DESC LIMIT 1) >= p_cut
      RETURNING r.*)
    INSERT INTO core.relationship (from_entity, to_entity, rel_type, role, valid_period, source_id, locator, asserted_by, asserted_kind,
                                   confidence, status, decided_by, decided_at, note)
    SELECT mv.from_entity, tw, 'instance_of_design', mv.role, mv.valid_period, mv.source_id, mv.locator, p_by, mv.asserted_kind,
           mv.confidence, mv.status, CASE WHEN mv.status = 'accepted' THEN p_by END, CASE WHEN mv.status = 'accepted' THEN now() END,
           'moved from ' || d.label || ' (built ' || p_cut || ' or later)'
      FROM mv;
    GET DIAGNOSTICS n = ROW_COUNT;
    design := d.label; action := 'split'; hulls_moved := n; twin := d.label || ' (' || p_cut || ' on)'; RETURN NEXT;
    tw := NULL;
  END LOOP;
END $$;
