-- BJ Dec 30 2026: "sailmandina 38' shannon ketch cutter". Film title (YouTube oEmbed): "1979 Shannon 38 blue water sailboat tour @sailarmandina", channel Sailing with Coco.
-- Adds only (ON CONFLICT DO NOTHING). Rerunnable. The class film always; her own record's film only if exactly one ARMANDINA Shannon 38 is on file.
\set ON_ERROR_STOP on
BEGIN;
DO $$ DECLARE n int; BEGIN
  SELECT count(*) INTO n FROM core.entity WHERE entity_type = 'design' AND label = 'Shannon 38' AND merged_into IS NULL;
  IF n <> 1 THEN RAISE EXCEPTION 'Shannon 38 class: found % (expected 1)', n; END IF; END $$;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=btBqLrJufnI', 'Sailing with Coco', '1979 Shannon 38 blue water sailboat tour @sailarmandina',
       1 + coalesce((SELECT max(o.sort) FROM gold.entity_video o WHERE o.entity_id = e.entity_id), 0)
  FROM core.entity e WHERE e.entity_type = 'design' AND e.label = 'Shannon 38' AND e.merged_into IS NULL
ON CONFLICT (entity_id, url) DO NOTHING;
CREATE TEMP TABLE a ON COMMIT DROP AS
  SELECT entity_id, label FROM core.entity WHERE entity_type = 'hull' AND merged_into IS NULL AND label ILIKE '%mandina (shannon 38%';
SELECT 'ARMANDINA on file: ' || coalesce(string_agg(label, '; '), 'none') AS her_record FROM a;
INSERT INTO gold.hull_video (hull_id, url, channel, title, note)
SELECT entity_id, 'https://www.youtube.com/watch?v=btBqLrJufnI', 'Sailing with Coco', '1979 Shannon 38 blue water sailboat tour @sailarmandina',
       'BJ Dec 30 2026: 1979 Shannon 38, ketch cutter rig, sailarmandina on her transom; matched to the boat on file by name and class'
  FROM a WHERE (SELECT count(*) FROM a) = 1
ON CONFLICT DO NOTHING;
SELECT count(*) AS shannon_38_films FROM gold.entity_video v JOIN core.entity e ON e.entity_id = v.entity_id WHERE e.label = 'Shannon 38' AND e.entity_type = 'design';
COMMIT;
