\i migrations/20261127000040_radar_reflector.sql
SELECT count(*) FILTER (WHERE status = 'rejected') AS rejected, count(*) FILTER (WHERE status <> 'rejected') AS kept FROM core.claim WHERE attribute = 'feature' AND value->>'feature' = 'radar' AND recorded_to IS NULL;
