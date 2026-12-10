-- The Nala Project: migration 90 - AIS history back to 2015, every day, daily runs (BJ Dec 9 2026).
-- bronze.ais_day: every NOAA day already read, with how many rows it gave. Before 2025 only our matched boats are kept, so a
-- day can rightly give nothing; without this list such a day would be fetched again on every run.
CREATE TABLE bronze.ais_day (
    day       date PRIMARY KEY,
    positions int NOT NULL,          -- rows kept that day
    ours_only boolean NOT NULL,      -- true: only our matched boats were kept (days before 2025)
    read_at   timestamptz NOT NULL DEFAULT now()
);
INSERT INTO bronze.ais_day (day, positions, ours_only)
SELECT day, count(*), false FROM bronze.ais_position GROUP BY day;

-- BJ Dec 9: run every day (was every 3 days); each run takes 20 NOAA days, newest first
UPDATE ref.scrape_schedule SET every_days = 1, changed_by = 'migration:90', changed_at = now()
 WHERE scraper = 'ais-noaa' AND deleted_at IS NULL;

DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'nala_web') THEN GRANT SELECT ON bronze.ais_day TO nala_web; END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'nala_loader') THEN GRANT SELECT, INSERT, UPDATE ON bronze.ais_day TO nala_loader; END IF;
END $$;
