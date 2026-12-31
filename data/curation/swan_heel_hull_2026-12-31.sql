-- BJ Dec 31 2026 ("This goes on the Swan builder page -- Man what a story! And S&S is tangled up in it too"):
-- Heel & Hull's 28-minute documentary on Nautor's Swan (Oct 2026): Pekka Koskenkyla and Rod Stephens, Tarantella and the Swan 36,
-- the 1969 fire, Bermuda and the Whitbread, Frers, and the Kallby, Kronoby and Jakobstad plants. First film on the builder page.
-- Adds only; rerunnable.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM core.entity WHERE entity_type = 'party' AND label = 'Nautor''s Swan' AND merged_into IS NULL) <> 1
    THEN RAISE EXCEPTION 'the Nautor''s Swan builder is missing or doubled: nothing done'; END IF; END $$;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=dQK95DmXSPY', 'Heel & Hull',
       'Inside Nautor''s Swan: the paper-sack salesman, Rod Stephens, the 1969 fire and a varnish cabinet built from a sunbed',
       (SELECT coalesce(min(sort), 1) - 1 FROM gold.entity_video v WHERE v.entity_id = e.entity_id)
  FROM core.entity e
 WHERE e.entity_type = 'party' AND e.label = 'Nautor''s Swan' AND e.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = e.entity_id AND v.url = 'https://www.youtube.com/watch?v=dQK95DmXSPY');
SELECT title, sort FROM gold.entity_video v JOIN core.entity e ON e.entity_id = v.entity_id
 WHERE e.entity_type = 'party' AND e.label = 'Nautor''s Swan' ORDER BY sort LIMIT 3;
COMMIT;
