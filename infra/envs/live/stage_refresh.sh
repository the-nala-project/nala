#!/bin/bash
# Re-copy LIVE into STAGING so the two databases match (BJ Dec 28 2026: "yes", after staging was found behind live).
# Reads live (a fresh dump, kept in the backups folder), replaces nala_stage with it, applies new migrations and the
# web permissions. Live's `nala` database is only read, never changed. Same steps as REFRESH=1 stage.sh, without starting servers.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
cd "$ROOT"
say "refresh staging from live"
F="$BK/nala_for_stage_$(date +%Y-%m-%d_%H%M).dump"; pg_dump "$(admin_url nala)" -Fc --no-owner -f "$F"
pg_restore -l "$F" >/dev/null || die "the live dump does not read back: staging NOT touched"
psql "$(admin_url nala_stage | sed s,/nala_stage,/postgres,)" -X -q -c "DROP DATABASE IF EXISTS nala_stage WITH (FORCE)" -c "CREATE DATABASE nala_stage"
pg_restore --no-owner -d "$(admin_url nala_stage)" "$F" 2>&1 | grep -v "already exists" | tail -2 || true
DATABASE_URL="$(admin_url nala_stage)" sqlx migrate run --source db/migrations
psql "$(admin_url nala_stage)" -X -q -c "GRANT CONNECT ON DATABASE nala_stage TO nala_web"
grep -E '^(GRANT|ALTER DEFAULT)' "$HERE/app_grants.sql" | sed 's/DATABASE nala /DATABASE nala_stage /' | psql "$(admin_url nala_stage)" -X -q -v ON_ERROR_STOP=1
for db in nala nala_stage; do
  echo "$db: $(psql "$(admin_url $db)" -X -At -c "SELECT count(*) || ' entities, ' || (SELECT count(*) FROM core.claim) || ' claims, ' || (SELECT count(*) FROM gold.entity_video) || ' films' FROM core.entity")"
done
say "staging now matches live"
