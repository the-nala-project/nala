-- The Nala Project: migration 51 — AIS position history, one row per boat per day (4.0 #1 "Where in the world has she been?").
-- Source: NOAA Marine Cadastre day files (public domain, US waters), boiled down by tools/ais_positions.py and loaded by
-- infra/envs/live/load_ais_positions.sh. Kept for our matched MMSIs and for every boat broadcasting type 36/37 (sailing /
-- pleasure), so later matches need no new download. No owner data exists here; the map never shows a position with an owner.
CREATE TABLE bronze.ais_position (
    mmsi       text NOT NULL CHECK (mmsi ~ '^[0-9]{9}$'),
    day        date NOT NULL,
    fixes      int  NOT NULL,      -- position reports that day
    first_at   timestamptz NOT NULL,
    first_lat  numeric(8,5) NOT NULL,
    first_lon  numeric(8,5) NOT NULL,
    last_at    timestamptz NOT NULL,
    last_lat   numeric(8,5) NOT NULL,
    last_lon   numeric(8,5) NOT NULL,
    night_lat  numeric(8,5) NOT NULL,   -- the report nearest 08:00 UTC: where she spent the night
    night_lon  numeric(8,5) NOT NULL,
    max_sog    numeric(4,1),            -- top speed over ground that day, knots
    ours       boolean NOT NULL,        -- one of our matched boats when loaded
    PRIMARY KEY (mmsi, day)
);
CREATE INDEX ais_position_day ON bronze.ais_position (day);
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'nala_web') THEN
    GRANT SELECT ON bronze.ais_position TO nala_web;
  END IF;
END $$;
