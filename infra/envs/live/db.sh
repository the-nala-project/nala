#!/bin/bash
# Run any command against the LIVE database as the admin, with DATABASE_URL set. No tunnel, no prompts.
#   infra/envs/live/db.sh                              opens psql
#   infra/envs/live/db.sh sqlx migrate info --source db/migrations
#   infra/envs/live/db.sh sh -c 'psql "$DATABASE_URL" -c "select 1"'
#   infra/envs/live/db.sh cargo run -q --release --manifest-path code/Cargo.toml -p console -- --addr 127.0.0.1:3002
set -euo pipefail
. "$(dirname "$0")/lib.sh"
[ "${WRITE:-0}" != 1 ] || mutate_guard "$@"   # SOP: live is read-only here; WRITE=1 takes the backups
allow_my_ip
export DATABASE_URL; DATABASE_URL=$(admin_url nala)
cd "$ROOT"
if [ $# -eq 0 ]; then exec psql "$DATABASE_URL"; fi
exec "$@"
