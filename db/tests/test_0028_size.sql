-- Test migration 28 (rolled back)
\i migrations/20261126000028_size_rule_everywhere.sql
\pset footer off
SELECT builder, length_ft, coalesce(model_name,'-') model, status, decided_by FROM ref.design_cluster
 WHERE median_len < 35.5 AND builder !~* '(morris|shannon|hinckley)' ORDER BY builder, length_ft;
SELECT subject, status, count(*) FROM bronze.image WHERE subject = 'Sabre 28' GROUP BY 1, 2;
SELECT ref.size_admitted('Sabre Yachts','Sabre 28',28.4) AS sabre28, ref.size_admitted('Sabre Yachts','Sabre 34',33.7) AS sabre34,
       ref.size_admitted('Morris Yachts','Morris Frances',26.3) AS frances, ref.size_admitted('Sabre Yachts','Sabre 38',37.8) AS sabre38;
