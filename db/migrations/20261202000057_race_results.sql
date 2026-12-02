-- The Nala Project: migration 57 — race history (Newport Bermuda Race first; others later). Published results only.
-- bronze.race_result holds the results as published (yacht name, sail number, design as entered, division, places).
-- gold.hull_race links a result to one of our hulls: 'proposed' by the matcher (name + design), shown on a dossier only
-- once BJ accepts it on the console's Races tab. Skippers and crews are people: never loaded.
CREATE TABLE bronze.race_result (
    result_id   bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    race        text NOT NULL,            -- 'Newport Bermuda Race'
    year        int  NOT NULL CHECK (year BETWEEN 1900 AND 2100),
    yacht       text NOT NULL,
    sail_no     text,
    design      text,                      -- as entered, e.g. 'Hinckley Bermuda 40', 'B-40'
    division    text,
    place_div   int,
    place_all   int,
    finished    boolean NOT NULL DEFAULT true,   -- false = retired / DNF
    source      text NOT NULL,             -- the published document, e.g. 'bermudarace.com 2018_N2B_ORR_Results.pdf'
    UNIQUE (race, year, yacht, sail_no)
);
CREATE TABLE gold.hull_race (
    hull_id    uuid NOT NULL REFERENCES core.entity(entity_id),
    result_id  bigint NOT NULL REFERENCES bronze.race_result(result_id),
    method     text NOT NULL,             -- how it was matched, e.g. 'name + design'
    status     text NOT NULL DEFAULT 'proposed' CHECK (status IN ('proposed', 'accepted', 'rejected')),
    decided_at timestamptz,
    PRIMARY KEY (hull_id, result_id)
);
-- the matcher: same yacht name as a hull, and the design entered names her class (or its builder + length)
CREATE FUNCTION gold.propose_race_matches() RETURNS int LANGUAGE sql AS $$
  WITH names AS (
    SELECT c.entity_id AS hull_id, upper(regexp_replace(c.value_text, '[^A-Za-z0-9]', '', 'g')) AS nm
      FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id AND e.entity_type = 'hull' AND e.merged_into IS NULL
     WHERE c.attribute = 'name' AND c.status <> 'rejected' AND c.value_text <> ''
  ), cls AS (
    SELECT r.from_entity AS hull_id, d.label AS design FROM core.relationship r JOIN core.entity d ON d.entity_id = r.to_entity
     WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
  ), m AS (
    SELECT DISTINCT n.hull_id, rr.result_id
      FROM bronze.race_result rr JOIN names n ON n.nm = upper(regexp_replace(rr.yacht, '[^A-Za-z0-9]', '', 'g'))
      JOIN cls ON cls.hull_id = n.hull_id
     WHERE rr.design IS NOT NULL AND (
           upper(regexp_replace(rr.design, '[^A-Za-z0-9]', '', 'g')) LIKE '%' || upper(regexp_replace(regexp_replace(cls.design, '^\S+\s+', ''), '[^A-Za-z0-9]', '', 'g')) || '%'
        OR upper(regexp_replace(cls.design, '[^A-Za-z0-9]', '', 'g')) LIKE '%' || upper(regexp_replace(rr.design, '[^A-Za-z0-9]', '', 'g')) || '%')
  ), ins AS (
    INSERT INTO gold.hull_race (hull_id, result_id, method) SELECT hull_id, result_id, 'name + design' FROM m ON CONFLICT DO NOTHING RETURNING 1
  ) SELECT count(*)::int FROM ins;
$$;
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'nala_web') THEN
    GRANT SELECT ON bronze.race_result, gold.hull_race TO nala_web;
  END IF;
END $$;
