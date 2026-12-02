-- The Nala Project: migration 79 — a race result belongs to one boat (BJ Dec 2). Two 1970 Bermuda 40s named ACTAEA were both
-- credited with the same 9 results: every result accepted for two boats goes back to proposed, for BJ to pick the boat.
UPDATE gold.hull_race SET status = 'proposed', decided_at = NULL
 WHERE status = 'accepted' AND result_id IN (SELECT result_id FROM gold.hull_race WHERE status = 'accepted' GROUP BY 1 HAVING count(*) > 1);
CREATE UNIQUE INDEX IF NOT EXISTS hull_race_one_boat ON gold.hull_race (result_id) WHERE status = 'accepted';
