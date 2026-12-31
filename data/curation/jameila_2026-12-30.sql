-- BJ Dec 30 2026: "do we have Jameila in the gozzard section?" She's a 2001 Gozzard 44. Title and channel from YouTube oEmbed.
-- Adds only (ON CONFLICT DO NOTHING). Rerunnable. The class film always; her own record's film only if exactly one JAMEILA, Gozzard 44 of 2001, is on file.
\set ON_ERROR_STOP on
BEGIN;
DO $$ DECLARE n int; BEGIN
  SELECT count(*) INTO n FROM core.entity WHERE entity_type = 'design' AND label = 'Gozzard 44' AND merged_into IS NULL;
  IF n <> 1 THEN RAISE EXCEPTION 'Gozzard 44 class: found % (expected 1)', n; END IF; END $$;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=rgG433eCpaM', 'elink40', '2023 boat tour - 2001 Gozzard 44 “Jameila” walk through',
       1 + coalesce((SELECT max(o.sort) FROM gold.entity_video o WHERE o.entity_id = e.entity_id), 0)
  FROM core.entity e WHERE e.entity_type = 'design' AND e.label = 'Gozzard 44' AND e.merged_into IS NULL
ON CONFLICT (entity_id, url) DO NOTHING;
CREATE TEMP TABLE j ON COMMIT DROP AS
  SELECT entity_id, label FROM core.entity WHERE entity_type = 'hull' AND merged_into IS NULL AND label ILIKE 'jameila (gozzard 44 2001)%';
SELECT 'JAMEILA on file: ' || coalesce(string_agg(label, '; '), 'none') AS her_record FROM j;
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
SELECT entity_id, 'https://www.youtube.com/watch?v=rgG433eCpaM', 'elink40', '2023 boat tour - 2001 Gozzard 44 “Jameila” walk through',
       'BJ Dec 30 2026: she is a 2001 Gozzard 44; matched to the boat on file by name, class and year'
  FROM j WHERE (SELECT count(*) FROM j) = 1
ON CONFLICT DO NOTHING;
SELECT count(*) AS gozzard_44_films FROM gold.entity_video v JOIN core.entity e ON e.entity_id = v.entity_id WHERE e.label = 'Gozzard 44' AND e.entity_type = 'design';
COMMIT;
