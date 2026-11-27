-- Round trip on dev (rolled back): undo a slice of BJ's work, replay the export, check it all comes back
\i migrations/20261127000038_curation_replay.sql
\pset footer off
CREATE TEMP TABLE replay_file (doc text);
\copy replay_file FROM '../data/curation/replay.json' WITH (FORMAT csv, QUOTE E'\x01', DELIMITER E'\x02')
-- 1. wipe the power list and catalog decisions, un-decide 200 curator links
DELETE FROM ref.power_exclusion;
UPDATE ref.design_cluster SET status = 'new', model_name = NULL;
UPDATE core.relationship SET status = 'proposed', decided_by = NULL WHERE rel_id IN
  (SELECT rel_id FROM core.relationship WHERE decided_by LIKE 'curator%' AND recorded_to IS NULL AND status = 'accepted' LIMIT 200);
SELECT (SELECT count(*) FROM ref.power_exclusion) AS power_list, (SELECT count(*) FROM ref.design_cluster WHERE status = 'sail') AS sail_groups,
       (SELECT count(*) FROM core.relationship WHERE recorded_to IS NULL AND status = 'proposed') AS links_waiting;
-- 2. replay
SELECT jsonb_pretty(core.replay_curation(doc::jsonb)) FROM replay_file;
SELECT (SELECT count(*) FROM ref.power_exclusion) AS power_list, (SELECT count(*) FROM ref.design_cluster WHERE status = 'sail') AS sail_groups,
       (SELECT count(*) FROM ref.design_cluster WHERE status = 'power') AS power_groups, (SELECT count(*) FROM ref.design_cluster WHERE status = 'skip') AS skip_groups,
       (SELECT count(*) FROM core.relationship WHERE recorded_to IS NULL AND status = 'proposed') AS links_waiting;
