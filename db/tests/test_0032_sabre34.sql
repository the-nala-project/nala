\i migrations/20261127000032_drop_sabre_34.sql
SELECT 'sabre 34 boats not admitted', count(*) FROM core.claim WHERE attribute='admission_status' AND note='model: Sabre 34';
SELECT builder, length_ft, status FROM ref.design_cluster WHERE builder='Sabre Yachts' AND length_ft=34;
