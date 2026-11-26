-- Test migration 25 (rolled back): split Hinckley 36 ft at 1990
\i migrations/20261126000025_catalog_year_split.sql
SELECT ref.split_design_cluster((SELECT cluster_id FROM ref.design_cluster WHERE builder='Hinckley' AND length_ft=36), 1990, 'test');
SELECT builder, length_ft, year_min, year_max, status FROM ref.design_cluster WHERE builder='Hinckley' AND length_ft=36 ORDER BY year_min;
