-- The Nala Project: migration 99 — the /voyages list reads the ship positions from an index alone (BJ Dec 30 2026: "add the
-- index next release"; no materialized view, BJ: "too easy for stale data"). Its read of every night position of our boats
-- took over 20 minutes on live (all disk reads of the table itself) and starved the site ("pool timed out", Dec 29 and 30).
-- The index holds the boat, the day and the night position, so that read never touches the table. Adds an index only.
CREATE INDEX IF NOT EXISTS ais_position_night ON bronze.ais_position (mmsi, day) INCLUDE (night_lat, night_lon);
ANALYZE bronze.ais_position;
