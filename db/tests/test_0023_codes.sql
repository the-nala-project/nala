-- Test migrations 22 + 23 together inside run_one.sh's transaction (rolled back).
\i migrations/20261126000022_registries_canada.sql
\i migrations/20261126000023_confirm_builder_codes.sql
SELECT status, count(*), string_agg(mic, ' ' ORDER BY mic) FROM ref.builder_mic GROUP BY status ORDER BY status;
SELECT site, verdict FROM ref.site_policy WHERE site = 'https://open.canada.ca';
