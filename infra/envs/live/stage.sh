#!/bin/bash
# STAGING on this Mac: the public site at http://localhost:8099 and the curator console at http://127.0.0.1:3099, both on the
# nala_stage database (a copy of live, on the same server; live's `nala` database is never touched). Sign-in links are shown
# on the page (NALA_SIGNIN_SHOW_LINK=1) because no email service is connected yet. Ctrl-C stops both.
#   infra/envs/live/stage.sh            run the current build
#   REFRESH=1 infra/envs/live/stage.sh  first re-copy live into nala_stage (from a fresh dump) and apply new migrations
set -euo pipefail
. "$(dirname "$0")/lib.sh"
cd "$ROOT"
H=$(out db_host)
if [ "${REFRESH:-0}" = 1 ]; then
  say "refresh nala_stage from live"
  F="$BK/nala_for_stage_$(date +%Y-%m-%d_%H%M).dump"; pg_dump "$(admin_url nala)" -Fc --no-owner -f "$F"
  psql "$(admin_url nala_stage | sed s,/nala_stage,/postgres,)" -X -q -c "DROP DATABASE IF EXISTS nala_stage WITH (FORCE)" -c "CREATE DATABASE nala_stage"
  pg_restore --no-owner -d "$(admin_url nala_stage)" "$F" 2>&1 | grep -v "already exists" | tail -2 || true
fi
DATABASE_URL="$(admin_url nala_stage)" sqlx migrate run --source db/migrations
# permissions only; never the role/password part of app_grants.sql (server-wide: it would change LIVE's login)
psql "$(admin_url nala_stage)" -X -q -c "GRANT CONNECT ON DATABASE nala_stage TO nala_web"
grep -E '^(GRANT|ALTER DEFAULT)' "$HERE/app_grants.sql" | sed 's/DATABASE nala /DATABASE nala_stage /' | psql "$(admin_url nala_stage)" -X -q -v ON_ERROR_STOP=1
cargo build -q --release --manifest-path code/Cargo.toml -p console
WEB_URL="postgres://nala_web:$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1],safe=""))' "$DB_APP_PASSWORD")@$H:5432/nala_stage?sslmode=require"
trap 'kill $(jobs -p) 2>/dev/null' EXIT
NALA_VOYAGES=1 NALA_MARKET=1 NALA_ESTIMATOR=1 NALA_PUBLIC=1 PORT=8099 NALA_PUBLIC_URL=http://localhost:8099 NALA_SIGNIN_SHOW_LINK=1 DATABASE_URL="$WEB_URL" code/target/release/console --public &
DATABASE_URL="$(admin_url nala_stage)" code/target/release/console --addr 127.0.0.1:3099 &
sleep 3
say "STAGING running: public site http://localhost:8099   curator console http://127.0.0.1:3099   (Ctrl-C stops)"
wait
