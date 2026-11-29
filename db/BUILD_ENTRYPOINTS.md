# Database build entry points

## Supported schema migration path

The authoritative schema history is the 41 ordered SQLx migrations in `db/migrations/`.

For a **new, empty database only**, the documented migration command is:

```sh
infra/envs/prod/with_prod_db.sh sqlx migrate run --source db/migrations
```

Do not run this against an existing database until its live objects have been reconciled with the complete migration history and SQLx checksums. The current production database requires that reconciliation first; the earlier partial migration attempt stopped because objects already existed. Do not manually insert rows into `_sqlx_migrations`, drop existing objects, or rerun migrations to test.

For the full production data-load sequence, use [REBUILD.md](REBUILD.md) after the schema baseline is resolved. Data collectors are dry-run by default; preserve that review-before-commit behavior.

## Retired legacy entry points

The following root-level files are now stop-only psql stubs. Their original contents are preserved as text under `archive/legacy-build/`:

- `master_run.sql`: recursively included itself, mixed migrations, tests, dev-only scripts, production role setup, and database creation.
- `run_all_now.sql`: bundled unrelated DDL and DML, including a cascading schema drop, and caught many exceptions while continuing.
- `data/scehma_build_wrapper_script.sql`: shell-script instructions stored with a SQL extension; its alphabetical execution of every SQL file is not a valid dependency order.
- `master_create_of_lod_db.sql`: attempted to create the system database `postgres`, which is not a NALA database-build step.

Do not execute archived text files. They are retained for provenance and review only.

## Separation of responsibilities

- Schema: `db/migrations/` via SQLx.
- Production data rebuild: `db/REBUILD.md` and the documented collector/curation commands.
- Tests: individual files under `db/tests/`, run deliberately after the relevant schema and data prerequisites exist.
- Development-only SQL: `db/dev/`; never include it in a production batch.
- Production role and grant setup: individual scripts under `infra/envs/prod/sql/`, executed in the database specified by their comments and runbook.

No schema migration or production database operation is performed by this document or by the retirement stubs.
