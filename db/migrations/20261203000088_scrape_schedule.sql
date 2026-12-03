-- The Nala Project: migration 88 - scraper schedules (BJ Dec 3 2026). A schedule is only WHICH scraper (its id) and WHEN; how a
-- scraper works (sites, filters, parsing) lives in code (code/scrapers.txt + infra/docker/scrape.sh), never here.
-- Console: Admin tab. Deleting a schedule only marks it deleted; its run history stays.
CREATE TABLE ref.scrape_schedule (
    schedule_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    scraper     text NOT NULL CHECK (scraper ~ '^[a-z0-9-]{3,40}$'),
    every_days  int NOT NULL CHECK (every_days BETWEEN 1 AND 365),
    next_run    timestamptz NOT NULL,
    paused      boolean NOT NULL DEFAULT false,
    run_now     boolean NOT NULL DEFAULT false,
    changed_by  text NOT NULL,
    changed_at  timestamptz NOT NULL DEFAULT now(),
    deleted_at  timestamptz
);
CREATE UNIQUE INDEX scrape_schedule_one ON ref.scrape_schedule (scraper) WHERE deleted_at IS NULL;

CREATE TABLE bronze.scrape_run (
    run_id      bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    schedule_id bigint NOT NULL REFERENCES ref.scrape_schedule,
    scraper     text NOT NULL,
    started_at  timestamptz NOT NULL DEFAULT now(),
    finished_at timestamptz,
    status      text NOT NULL DEFAULT 'running' CHECK (status IN ('running', 'ok', 'failed')),
    fetched     int,
    added       int,
    message     text
);
CREATE INDEX scrape_run_recent ON bronze.scrape_run (scraper, started_at DESC);

-- BJ Dec 3: AIS every three days starting now; every broker once a week (Mondays 06:00 UTC, as before)
INSERT INTO ref.scrape_schedule (scraper, every_days, next_run, changed_by) VALUES ('ais-noaa', 3, now(), 'migration:88');
INSERT INTO ref.scrape_schedule (scraper, every_days, next_run, changed_by)
SELECT s, 7, (date_trunc('week', now() AT TIME ZONE 'UTC') + interval '7 days 6 hours') AT TIME ZONE 'UTC', 'migration:88'
  FROM unnest(ARRAY['broker-hinckley', 'broker-wellington', 'broker-curtis-stokes', 'broker-knot10', 'broker-northpoint', 'broker-cmaf']) s;

-- The runner asks for work: one due schedule, moved to its next slot, with its run opened. One scraper at a time.
-- A run still open after 5 hours (the job is stopped at 4) is marked failed.
CREATE FUNCTION ref.claim_scrape() RETURNS TABLE (o_run bigint, o_scraper text) LANGUAGE plpgsql AS $$
DECLARE s ref.scrape_schedule; r bigint;
BEGIN
  PERFORM pg_advisory_xact_lock(88);
  UPDATE bronze.scrape_run SET status = 'failed', finished_at = now(), message = 'did not finish (stopped or timed out)'
   WHERE status = 'running' AND started_at < now() - interval '5 hours';
  IF EXISTS (SELECT 1 FROM bronze.scrape_run WHERE status = 'running') THEN RETURN; END IF;
  SELECT * INTO s FROM ref.scrape_schedule
   WHERE deleted_at IS NULL AND (run_now OR (NOT paused AND next_run <= now()))
   ORDER BY run_now DESC, next_run, schedule_id LIMIT 1;
  IF NOT FOUND THEN RETURN; END IF;
  UPDATE ref.scrape_schedule SET run_now = false,
         next_run = CASE WHEN next_run > now() THEN next_run
           ELSE next_run + make_interval(days => every_days * (1 + floor(extract(epoch FROM now() - next_run) / (86400 * every_days))::int)) END
   WHERE schedule_id = s.schedule_id;
  INSERT INTO bronze.scrape_run (schedule_id, scraper) VALUES (s.schedule_id, s.scraper) RETURNING run_id INTO r;
  RETURN QUERY SELECT r, s.scraper;
END $$;
