-- The Nala Project: migration 48 — reported boating accidents (BJ Dec 1 2026: "I didn't know my Tartan was dismasted").
-- Source: USCG Boating Accident Report Database (BARD), the public FOIA release 2009-2023 obtained by the Data Liberation
-- Project (files in bronze_local/bard, loaded by infra/envs/live/load_accidents.sh). Only boats with a Coast Guard
-- documentation number or a HIN are kept, and only what describes the boat and the accident. Deliberately NOT kept:
-- operator age, gender, experience, alcohol/drugs, BAC, the narrative. The USCG release already removed personal data.
-- Coverage: only REPORTABLE accidents (death, injury beyond first aid, damage over $2,000, or loss), 2009-2023, and some
-- states withhold their records. No record here does not mean no accident.

CREATE TABLE bronze.accident (
    bard_id      text NOT NULL,
    year         int  NOT NULL,
    vessel_id    text NOT NULL,           -- A, B, C... within one accident
    accident_date date,
    state        text,
    water        text,                    -- name of the body of water
    events       text,                    -- what happened to this boat, "; "-joined (Grounding, Sail dismasting, ...)
    causes       text,                    -- contributing causes for this boat
    damage       text,                    -- the damage description as reported
    total_damage numeric,                 -- the accident's reported damage in dollars (all boats)
    vessel_lost  boolean,
    doc_no       text,                    -- USCG documentation (official) number, digits only, no leading zeros
    hin          text,                    -- hull identification number, letters and digits only
    vessel_name  text,
    manufacturer text,
    model        text,
    model_year   int,
    vessel_type  text,
    length_ft    numeric,
    PRIMARY KEY (bard_id, year, vessel_id)
);
CREATE INDEX accident_doc ON bronze.accident (doc_no) WHERE doc_no IS NOT NULL;
CREATE INDEX accident_hin ON bronze.accident (hin) WHERE hin IS NOT NULL;
COMMENT ON TABLE bronze.accident IS 'USCG BARD reported accidents 2009-2023 (FOIA release via Data Liberation Project), boats with doc number or HIN only; no operator data (migration 48)';

-- A hull's reported accidents: matched on its Coast Guard number, or on its HIN (12+ characters, to avoid loose matches)
CREATE OR REPLACE FUNCTION gold.hull_accidents(p_hull uuid)
RETURNS SETOF bronze.accident LANGUAGE sql STABLE AS $$
  WITH ids AS (
    SELECT c.attribute, upper(regexp_replace(c.value_text, '[^A-Za-z0-9]', '', 'g')) AS v
      FROM core.claim c
     WHERE c.entity_id = p_hull AND c.attribute IN ('official_number', 'hin') AND c.status <> 'rejected' AND c.recorded_to IS NULL)
  SELECT DISTINCT a.* FROM bronze.accident a
    JOIN ids ON (ids.attribute = 'official_number' AND a.doc_no = ltrim(ids.v, '0'))
             OR (ids.attribute = 'hin' AND length(ids.v) >= 12 AND a.hin = ids.v)
   ORDER BY a.accident_date DESC NULLS LAST
$$;

DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'nala_web') THEN
    GRANT SELECT ON bronze.accident TO nala_web;
    GRANT EXECUTE ON FUNCTION gold.hull_accidents(uuid) TO nala_web;
  END IF;
END $$;
