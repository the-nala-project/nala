-- Test migration 22 inside run_one.sh's transaction (rolled back).
\i migrations/20261126000022_registries_canada.sql
SELECT mic, builder, seen, left(example, 32) AS uscg_spelling FROM ref.builder_mic ORDER BY builder, mic;
SELECT count(*) AS person_or_address_columns FROM information_schema.columns
 WHERE table_schema = 'bronze' AND table_name = 'registry_vessel' AND column_name ~ 'person|first|last|address|postal|owner';
