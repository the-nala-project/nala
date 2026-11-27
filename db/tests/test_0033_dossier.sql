-- Test migration 33 on the real data (rolled back): Bermuda 40 production, survival buckets, price points
\i migrations/20261127000033_dossier_n1_n2_n5_n8.sql
\pset footer off
SELECT design, hulls_on_file, first_year, last_year, by_decade FROM gold.design_production WHERE design ILIKE '%bermuda 40%';
SELECT s.survival, count(*) FROM gold.hull_survival s
  JOIN core.relationship r ON r.from_entity = s.hull_id AND r.rel_type='instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
  JOIN core.entity d ON d.entity_id = r.to_entity AND d.label ILIKE '%bermuda 40%' GROUP BY 1 ORDER BY 2 DESC;
SELECT 'lost without a documented loss' AS check, count(*) FROM gold.hull_survival WHERE survival = 'Lost';
SELECT year, count(*) AS price_points, min(amount), max(amount) FROM gold.price_point GROUP BY 1 ORDER BY 1;
SELECT count(*) AS equipment_makers FROM ref.equipment_maker;
