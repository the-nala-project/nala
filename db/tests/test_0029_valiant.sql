\i migrations/20261126000029_valiant_exception.sql
SELECT builder, length_ft, status, ref.size_admitted(builder, 'Valiant 32', median_len) AS admitted FROM ref.design_cluster WHERE builder='Valiant Yachts' AND length_ft=32;
