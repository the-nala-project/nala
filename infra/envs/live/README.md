# Nala LIVE environment (replaces infra/envs/prod, 2026-11-30)

Simple on purpose: PostgreSQL with a public, TLS-only endpoint open to all addresses, long random passwords for
sign-in (Entra also on for BJ), Container Apps without a VNet, no jump host. Only the bronze files are preserved
(Blob container `bronze`, protected from deletion, plus `bronze_local/` on the Mac). Everything else is rebuilt.

| Script | Does | Prompts |
|---|---|---|
| `up.sh` | builds/updates everything; loads all data from bronze if the database is empty; app login; restart; health; backup | none |
| `REBUILD_DATA=1 up.sh` | same, but drops and reloads the database (dumps it first) | none |
| `deploy_app.sh <sha>` | new app version: swaps the image only, never touches data | none |
| `db.sh [cmd]` | runs a command (or psql) against the database as admin | none |
| `backup.sh` | pg_dump to ~/nala-backups and to Blob `backups/` | none |
| `teardown_old_prod.sh` | deletes the old rg-nala-prod | none (irreversible) |

Secrets live in `~/nala-project/.env.live` (generated once, git-ignored, copied to ~/nala-backups on every run).
Terraform state is local (`terraform.tfstate` here), copied to ~/nala-backups on every run.
Rules: app releases go through `deploy_app.sh`, never Terraform. Never delete `.env.live`.
