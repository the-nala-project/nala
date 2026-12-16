-- Take one film off the Shannon builder page: "A $10,000 boat is pure joy ..." (BJ, Dec 15 2026: "doesn't belong here. please remve it in the next puch").
-- Removes exactly one link. Safe to repeat. To put it back, insert the row printed below. Walter Schulz's other films stay.
\set ON_ERROR_STOP on
BEGIN;
SELECT v.* FROM gold.entity_video v WHERE v.url = 'https://www.youtube.com/watch?v=T_13Q2CaFAU';
DO $$ BEGIN
  IF (SELECT count(*) FROM gold.entity_video WHERE url = 'https://www.youtube.com/watch?v=T_13Q2CaFAU') > 1
  THEN RAISE EXCEPTION 'more than one link to this film, look first'; END IF;
END $$;
DELETE FROM gold.entity_video v USING core.entity e
 WHERE e.entity_id = v.entity_id AND e.label = 'Shannon Yachts' AND v.url = 'https://www.youtube.com/watch?v=T_13Q2CaFAU';
COMMIT;
