-- The Nala Project: migration 25 — split a catalog group by build year (BJ Nov 26, 2026).
-- One size group can hold two different boats by era (Hinckley 36 ft: sail before 1990, Picnic Boats after;
-- Sabre 38 ft: the sailboat in the 1980s, the Express in the 2010s). Each group now covers a year range; a split
-- turns one row into two, each named and decided on its own. Fleet registers only match boats inside the range.

ALTER TABLE ref.design_cluster
  ADD COLUMN year_min int NOT NULL DEFAULT 0,      -- first build year this group covers (0 = no lower bound)
  ADD COLUMN year_max int NOT NULL DEFAULT 9999;   -- last build year (9999 = no upper bound)

ALTER TABLE ref.design_cluster DROP CONSTRAINT design_cluster_builder_length_ft_key;
ALTER TABLE ref.design_cluster ADD CONSTRAINT design_cluster_era_key UNIQUE (builder, length_ft, year_min);
ALTER TABLE ref.design_cluster ADD CONSTRAINT design_cluster_era_check CHECK (year_min <= year_max);

-- Split group p_id at year p_year: the group keeps years before p_year; a new group gets p_year onward (status 'new').
-- Counts are refreshed by the next catalog build (console "Refresh catalog").
CREATE FUNCTION ref.split_design_cluster(p_id bigint, p_year int, p_by text) RETURNS bigint LANGUAGE plpgsql AS $$
DECLARE c ref.design_cluster; new_id bigint;
BEGIN
  SELECT * INTO c FROM ref.design_cluster WHERE cluster_id = p_id FOR UPDATE;
  IF c.cluster_id IS NULL THEN RAISE EXCEPTION 'catalog group % not found', p_id; END IF;
  IF p_year <= c.year_min OR p_year > c.year_max THEN
    RAISE EXCEPTION 'split year % must be inside the group''s years (% to %)', p_year, c.year_min, c.year_max;
  END IF;
  UPDATE ref.design_cluster SET year_max = p_year - 1 WHERE cluster_id = p_id;
  INSERT INTO ref.design_cluster (builder, length_ft, year_min, year_max, boats, source, status, decided_by, decided_at)
  VALUES (c.builder, c.length_ft, p_year, c.year_max, 0, 'split by ' || p_by || ' at ' || p_year, 'new', NULL, NULL)
  RETURNING cluster_id INTO new_id;
  RETURN new_id;
END $$;

-- Power-list exceptions (BJ Nov 26, 2026: "one exception to Nordhavn (there always is): they built a ~50 ft motorsailer").
-- except_when: comma-separated words; when a listing's make/model/name contains one, the exclusion does NOT apply.
-- Motorsailers are allowed by ADMISSION_STANDARD §7.3. The USCG file has no model names, so this works on broker
-- listings; a registered motorsailer is added by hand.
ALTER TABLE ref.power_exclusion ADD COLUMN except_when text;
INSERT INTO ref.power_exclusion (name, kind, note, except_when, added_on) VALUES
  ('Nordhavn', 'brand', 'trawlers (power; many built by Ta Shing). Exception: the Nordhavn motorsailer (~50-56 ft; Claude recalls the 56 MS, BJ to confirm)',
   'motorsailer,motor sailer,motor-sailer', '2026-11-26')
ON CONFLICT (name) DO NOTHING;
