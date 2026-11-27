\i migrations/20261127000035_cpi_u.sql
\i migrations/20261127000036_bermuda40_designer.sql
\pset footer off
SELECT d.label AS design, p.label AS designer, r.status FROM core.relationship r JOIN core.entity p ON p.entity_id = r.from_entity
  JOIN core.entity d ON d.entity_id = r.to_entity WHERE r.rel_type = 'designed' AND p.label = 'Bill Tripp Jr.';
SELECT gold.dossier_completeness('418e436f-5747-47d5-88d6-a085763ff58a') AS scooch_pct_now;
SELECT count(*) FILTER (WHERE gold.dossier_completeness(r.from_entity) >= 40) AS b40_buyable, count(*) AS b40_hulls
  FROM core.relationship r JOIN core.entity d ON d.entity_id = r.to_entity AND d.label = 'Hinckley Bermuda 40'
 WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected';
