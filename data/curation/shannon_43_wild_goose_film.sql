-- WILD GOOSE, a 1988 Shannon 43: her film (BJ, Dec 28 2026: "here's a pretty girl"), on her page and the class page. Adds only. Safe to repeat.
-- The channel is a person's name and may be her owner, so it is shown as "YouTube", never the name (no owner names on the site).
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM core.entity WHERE entity_id = '352215fb-6c39-420c-87a8-aa961900d3be' AND label ILIKE 'WILD GOOSE%' AND merged_into IS NULL) THEN RAISE EXCEPTION 'not WILD GOOSE (or merged since)'; END IF;
END $$;
SELECT label FROM core.entity WHERE entity_id = '352215fb-6c39-420c-87a8-aa961900d3be';
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
VALUES ('352215fb-6c39-420c-87a8-aa961900d3be', 'https://www.youtube.com/watch?v=IKOXGKiSZjc', 'YouTube', 'Wild Goose, Shannon 43', 'film title names her; BJ Dec 28 2026') ON CONFLICT DO NOTHING;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=IKOXGKiSZjc', 'YouTube', 'Wild Goose, Shannon 43', (SELECT coalesce(max(sort), 0) + 1 FROM gold.entity_video v WHERE v.entity_id = e.entity_id)
  FROM core.entity e WHERE e.entity_type = 'design' AND e.label = 'Shannon 43' AND e.merged_into IS NULL
   AND NOT EXISTS (SELECT 1 FROM gold.entity_video v WHERE v.entity_id = e.entity_id AND v.url = 'https://www.youtube.com/watch?v=IKOXGKiSZjc');
COMMIT;
