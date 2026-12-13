-- STAGED, NOT RUN (BJ Dec 12 2026, his Swan refit load). Needs BJ's word, then mutate.sh. Same form as videos_batch3.
-- Adds only (ON CONFLICT DO NOTHING). Rerunnable. Title and channel from YouTube oEmbed.
\set ON_ERROR_STOP on
BEGIN;
CREATE TEMP TABLE v (et text, l text, id text, ch text, t text, s int) ON COMMIT DROP;
INSERT INTO v VALUES
 ('design', 'Nautor Swan 57', 'V0PYMY-Ie_k', 'SY Kairos', 'Refit of SY Kairos, a 1982 Swan 57 designed by Sparkman & Stephens', 1);
DO $$ DECLARE bad text; BEGIN   -- every page must be there exactly once, or nothing loads
  SELECT string_agg(x.l, '; ') INTO bad FROM (SELECT DISTINCT et, l FROM v) x
   WHERE (SELECT count(*) FROM core.entity e WHERE e.entity_type = x.et AND e.label = x.l AND e.merged_into IS NULL) <> 1;
  IF bad IS NOT NULL THEN RAISE EXCEPTION 'missing or doubled: %', bad; END IF; END $$;
INSERT INTO gold.entity_video (entity_id, url, channel, title, sort)
SELECT e.entity_id, 'https://www.youtube.com/watch?v=' || v.id, v.ch, v.t,
       v.s + coalesce((SELECT max(o.sort) FROM gold.entity_video o WHERE o.entity_id = e.entity_id), 0)
  FROM v JOIN core.entity e ON e.entity_type = v.et AND e.label = v.l AND e.merged_into IS NULL
ON CONFLICT (entity_id, url) DO NOTHING;
SELECT e.label || ': ' || count(*) || ' videos' FROM gold.entity_video ev JOIN core.entity e ON e.entity_id = ev.entity_id
 WHERE e.merged_into IS NULL AND (e.entity_type, e.label) IN (SELECT et, l FROM v) GROUP BY e.label ORDER BY 1;
COMMIT;
