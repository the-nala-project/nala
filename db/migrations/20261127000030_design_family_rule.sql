-- The Nala Project: migration 30 — design families (decision 61, BJ Nov 27, 2026).
-- "In this echelon a design class is a family: a B-40 can be rigged yawl, sloop or cutter; a Little Harbor 58
--  (Lamlash) was built to 59 ft." The 2 ft rule is "valid in almost all cases": same builder, nominal sizes within
-- 2 ft, overlapping years = ONE model. Rig and actual LOA are facts about the boat, not the design.
-- Exceptions are pairs BJ names as truly different designs, told apart by build year.

CREATE TABLE ref.distinct_designs (
    older_design  text NOT NULL,     -- the design built before split_year
    newer_design  text NOT NULL,     -- the design built from split_year on
    split_year    int  NOT NULL,
    note          text,
    added_by      text NOT NULL DEFAULT 'BJ',
    added_on      date NOT NULL DEFAULT current_date,
    PRIMARY KEY (older_design, newer_design)
);
INSERT INTO ref.distinct_designs (older_design, newer_design, split_year, note, added_on) VALUES
  ('Morris 36', 'Morris M36', 2000, 'BJ: the Morris 36 is a lovely cruising model; the M36 is the S&S "glass slipper" day sailor (from 2004)', '2026-11-27'),
  ('Sabre 36',  'Sabre 363',  1990, 'BJ: the older Sabre 36 and the newer Jim Taylor 363 are different designs', '2026-11-27'),
  ('Sabre 42',  'Sabre 402',  1995, 'Claude (to confirm): Sabre 42 late 1980s, Sabre 402 late 1990s: different designs', '2026-11-27');

-- R4, run before R1-R3: settle boats with more than one candidate model
CREATE FUNCTION core.settle_models(p_by text) RETURNS TABLE (step text, n bigint) LANGUAGE plpgsql AS $$
DECLARE p record; merged bigint := 0; dups bigint := 0; by_year bigint := 0;
BEGIN
  -- 1. family merge: ONE pass, every pair judged on the catalog groups as they are before any merge, so a merge
  --    can never widen a model's years and pull in a third model (no chains)
  CREATE TEMP TABLE _fam ON COMMIT DROP AS
    SELECT dc.design_id, dc.builder, avg(dc.median_len) AS len, min(dc.year_from) AS y1, max(dc.year_to) AS y2, sum(dc.boats) AS boats
      FROM ref.design_cluster dc JOIN core.entity e ON e.entity_id = dc.design_id AND e.merged_into IS NULL
     WHERE dc.status = 'sail' GROUP BY 1, 2;
  FOR p IN
      WITH cand AS (       -- the model pairs boats are torn between
        SELECT DISTINCT least(r1.to_entity::text, r2.to_entity::text)::uuid AS a, greatest(r1.to_entity::text, r2.to_entity::text)::uuid AS b
          FROM core.relationship r1 JOIN core.relationship r2 ON r2.from_entity = r1.from_entity AND r2.to_entity <> r1.to_entity
         WHERE r1.rel_type = 'instance_of_design' AND r2.rel_type = 'instance_of_design'
           AND r1.recorded_to IS NULL AND r2.recorded_to IS NULL AND r1.status <> 'rejected' AND r2.status <> 'rejected')
      SELECT CASE WHEN fa.boats >= fb.boats THEN c.b ELSE c.a END AS dup,
             CASE WHEN fa.boats >= fb.boats THEN c.a ELSE c.b END AS keep
        FROM cand c JOIN _fam fa ON fa.design_id = c.a JOIN _fam fb ON fb.design_id = c.b
        JOIN core.entity ea ON ea.entity_id = c.a JOIN core.entity eb ON eb.entity_id = c.b
       WHERE fa.builder = fb.builder AND abs(fa.len - fb.len) <= 2.0
         AND fa.y1 <= fb.y2 AND fb.y1 <= fa.y2                                     -- years overlap
         AND NOT EXISTS (SELECT 1 FROM ref.distinct_designs x
                          WHERE (x.older_design, x.newer_design) IN ((ea.label, eb.label), (eb.label, ea.label)))
    LOOP
      IF (SELECT merged_into FROM core.entity WHERE entity_id = p.dup) IS NULL
         AND (SELECT merged_into FROM core.entity WHERE entity_id = p.keep) IS NULL THEN
        PERFORM core.merge_entity(p.dup, p.keep, p_by, 'R4 design family: same builder, within 2 ft, overlapping years');
        UPDATE ref.design_cluster SET design_id = p.keep WHERE design_id = p.dup;
        merged := merged + 1;
      END IF;
  END LOOP;

  -- 2. the same model linked twice: keep the oldest link, reject the extras
  WITH extra AS (
    SELECT rel_id FROM (
      SELECT rel_id, row_number() OVER (PARTITION BY from_entity, to_entity ORDER BY rel_id) AS k
        FROM core.relationship WHERE rel_type = 'instance_of_design' AND recorded_to IS NULL AND status <> 'rejected') z
     WHERE k > 1)
  UPDATE core.relationship r SET status = 'rejected', decided_by = p_by, decided_at = clock_timestamp(),
         decision_reason = 'R4 duplicate link to the same model'
    FROM extra WHERE r.rel_id = extra.rel_id;
  GET DIAGNOSTICS dups = ROW_COUNT;

  -- 3. BJ's distinct pairs: keep the model that matches the boat's build year, reject the other
  WITH pick AS (
    SELECT r.rel_id
      FROM core.relationship r
      JOIN core.entity d ON d.entity_id = r.to_entity
      JOIN ref.distinct_designs x ON d.label IN (x.older_design, x.newer_design)
      JOIN LATERAL (SELECT c.value_num::int AS y FROM core.claim c WHERE c.entity_id = r.from_entity AND c.attribute = 'year_built'
                      AND c.recorded_to IS NULL AND c.status <> 'rejected' LIMIT 1) yb ON true
     WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
       AND EXISTS (SELECT 1 FROM core.relationship r2 JOIN core.entity d2 ON d2.entity_id = r2.to_entity
                    WHERE r2.from_entity = r.from_entity AND r2.rel_type = 'instance_of_design' AND r2.recorded_to IS NULL
                      AND r2.status <> 'rejected' AND r2.rel_id <> r.rel_id AND d2.label IN (x.older_design, x.newer_design))
       AND d.label <> CASE WHEN yb.y < x.split_year THEN x.older_design ELSE x.newer_design END)
  UPDATE core.relationship r SET status = 'rejected', decided_by = p_by, decided_at = clock_timestamp(),
         decision_reason = 'R4 distinct designs: build year picks the other model'
    FROM pick WHERE r.rel_id = pick.rel_id;
  GET DIAGNOSTICS by_year = ROW_COUNT;

  RETURN QUERY VALUES ('R4 models merged as one family', merged), ('R4 duplicate links removed', dups),
                      ('R4 distinct pair settled by year', by_year);
END $$;

-- auto_review now settles models first (R4), then R1-R3
ALTER FUNCTION core.auto_review(text) RENAME TO auto_review_r1_r3;
CREATE FUNCTION core.auto_review(p_by text DEFAULT 'rule:initial-load-v1')
RETURNS TABLE (rule text, accepted bigint) LANGUAGE sql AS $$
  SELECT * FROM core.settle_models(p_by)
  UNION ALL
  SELECT * FROM core.auto_review_r1_r3(p_by)
$$;

-- BJ Nov 27: "keep SW51s/52s in the same class: absolutely none are the same boat in one way or another"
-- (Airborne in England: an SW51 with a carbon rig and 12 ft draft; Courageous in Marblehead: an old-school 51).
-- Differences live on the boat (rig, draft, refit); the class is one design. Merge the 52 into the 51.
DO $$ DECLARE a uuid; b uuid; BEGIN
  SELECT entity_id INTO a FROM core.entity WHERE entity_type = 'design' AND label = 'Hinckley Sou''wester 52' AND merged_into IS NULL;
  SELECT entity_id INTO b FROM core.entity WHERE entity_type = 'design' AND label = 'Hinckley Sou''wester 51' AND merged_into IS NULL;
  IF a IS NOT NULL AND b IS NOT NULL THEN
    PERFORM core.merge_entity(a, b, 'curator:bj', 'BJ: SW51 and SW52 are one class; differences are per boat');
    UPDATE ref.design_cluster SET design_id = b WHERE design_id = a;
  END IF;
END $$;
