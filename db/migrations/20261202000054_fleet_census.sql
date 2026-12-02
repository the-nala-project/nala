-- The Nala Project: migration 54 — State of the Fleet, the annual survivor report (business/STATE_OF_THE_FLEET.md).
-- gold.fleet_census_live counts every class now; gold.publish_fleet_edition(year, note) freezes it into gold.fleet_census
-- once (an edition is never recomputed; corrections go to gold.fleet_erratum). Counts only: no owners, no locations.
-- Silence never means lost (decision 66): only a documented total loss (lost_on) counts as lost.
CREATE VIEW gold.fleet_census_live AS
WITH h AS (
  SELECT r.to_entity AS design_id, r.from_entity AS hull_id
    FROM core.relationship r JOIN core.entity e ON e.entity_id = r.from_entity AND e.merged_into IS NULL
   WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
     AND NOT EXISTS (SELECT 1 FROM core.claim a WHERE a.entity_id = r.from_entity AND a.attribute = 'admission_status'
                      AND a.value_text = 'rejected' AND a.status = 'accepted' AND a.recorded_to IS NULL)
)
SELECT g.design_id, g.design,
       CASE WHEN EXISTS (SELECT 1 FROM core.claim v WHERE v.entity_id = g.design_id AND v.attribute = 'vessel_type' AND v.value_text = 'power'
                          AND v.status = 'accepted' AND v.recorded_to IS NULL) THEN 'power' ELSE 'sail' END AS kind,
       g.first_year, g.last_year,
       count(DISTINCT h.hull_id)::int AS on_file,
       count(DISTINCT h.hull_id) FILTER (WHERE EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = h.hull_id AND c.attribute = 'uscg_status'
                          AND c.value_text = 'documented' AND c.recorded_to IS NULL AND c.status <> 'rejected'))::int AS documented_us,
       count(DISTINCT h.hull_id) FILTER (WHERE EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = h.hull_id AND c.attribute = 'registration'
                          AND c.value->>'registry' = 'CA-TC' AND c.recorded_to IS NULL AND c.status <> 'rejected'))::int AS registered_ca,
       count(DISTINCT h.hull_id) FILTER (WHERE s.survival = 'Active')::int  AS active,
       count(DISTINCT h.hull_id) FILTER (WHERE s.survival = 'Stored')::int  AS stored,
       count(DISTINCT h.hull_id) FILTER (WHERE s.survival = 'Dormant')::int AS dormant,
       count(DISTINCT h.hull_id) FILTER (WHERE s.survival = 'Lost')::int    AS lost,
       count(DISTINCT h.hull_id) FILTER (WHERE s.survival = 'Unknown' OR s.survival IS NULL)::int AS unknown,
       count(DISTINCT h.hull_id) FILTER (WHERE EXISTS (SELECT 1 FROM gold.hull_accidents(h.hull_id)))::int AS accidents,  -- hulls with a reported USCG accident
       round(percentile_cont(.5) WITHIN GROUP (ORDER BY extract(year FROM current_date) - y.yr)::numeric, 0)::int AS median_age
  FROM gold.design_production g
  JOIN h ON h.design_id = g.design_id
  LEFT JOIN gold.hull_survival s ON s.hull_id = h.hull_id
  LEFT JOIN LATERAL (SELECT c.value_num AS yr FROM core.claim c WHERE c.entity_id = h.hull_id AND c.attribute = 'year_built'
                      AND c.recorded_to IS NULL AND c.status <> 'rejected' ORDER BY c.status = 'accepted' DESC LIMIT 1) y ON true
 GROUP BY g.design_id, g.design, g.first_year, g.last_year;

CREATE TABLE gold.fleet_edition (
    edition      int PRIMARY KEY CHECK (edition BETWEEN 2026 AND 2100),
    published_at timestamptz NOT NULL DEFAULT now(),
    published_by text NOT NULL DEFAULT CURRENT_USER,
    sources      text NOT NULL,      -- e.g. 'USCG Merchant Vessels file, December 2026; Transport Canada register, December 2026'
    headline     text                -- BJ's words for the year's findings (optional; the page writes its own otherwise)
);
CREATE TABLE gold.fleet_census (
    edition int NOT NULL REFERENCES gold.fleet_edition(edition),
    design_id uuid NOT NULL, design text NOT NULL, kind text NOT NULL, first_year int, last_year int,
    on_file int NOT NULL, documented_us int NOT NULL, registered_ca int NOT NULL, active int NOT NULL, stored int NOT NULL,
    dormant int NOT NULL, lost int NOT NULL, unknown int NOT NULL, accidents int NOT NULL, median_age int,
    PRIMARY KEY (edition, design_id)
);
CREATE TABLE gold.fleet_erratum (
    erratum_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    edition int NOT NULL REFERENCES gold.fleet_edition(edition),
    noted_on date NOT NULL DEFAULT current_date,
    text text NOT NULL
);
-- frozen: an edition's rows never change once written
CREATE FUNCTION gold.fleet_frozen() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN RAISE EXCEPTION 'a published State of the Fleet edition is frozen; add an erratum instead'; END $$;
CREATE TRIGGER fleet_census_frozen BEFORE UPDATE OR DELETE ON gold.fleet_census FOR EACH ROW EXECUTE FUNCTION gold.fleet_frozen();

CREATE FUNCTION gold.publish_fleet_edition(p_edition int, p_sources text, p_headline text DEFAULT NULL) RETURNS int
LANGUAGE plpgsql AS $$
DECLARE n int;
BEGIN
  IF EXISTS (SELECT 1 FROM gold.fleet_edition WHERE edition = p_edition) THEN
    RAISE EXCEPTION 'edition % is already published (frozen)', p_edition;
  END IF;
  INSERT INTO gold.fleet_edition (edition, sources, headline) VALUES (p_edition, p_sources, p_headline);
  INSERT INTO gold.fleet_census SELECT p_edition, design_id, design, kind, first_year, last_year, on_file, documented_us, registered_ca,
         active, stored, dormant, lost, unknown, accidents, median_age FROM gold.fleet_census_live WHERE on_file > 0;
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END $$;

DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'nala_web') THEN
    GRANT SELECT ON gold.fleet_census_live, gold.fleet_edition, gold.fleet_census, gold.fleet_erratum TO nala_web;
  END IF;
END $$;
