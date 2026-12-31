#!/bin/bash
# BJ Dec 31 2026 ("yes do so"): switch on the query tracker (pg_stat_statements) and give sorts 16 MB (work_mem) on LIVE.
# Neither touches data and neither needs a restart. main.tf holds the same values, so terraform keeps them.
#   infra/envs/live/mutate.sh bash data/curation/db_settings_live.sh
set -euo pipefail
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
RG=$(out resource_group); SRV=$(out db_server); [ -n "$RG" ] && [ -n "$SRV" ] || die "no terraform outputs"
EXT="VECTOR,AGE,PG_TRGM,FUZZYSTRMATCH,UNACCENT,CITEXT,BTREE_GIST,PGCRYPTO,UUID-OSSP,PG_CRON,PG_STAT_STATEMENTS"
say "1 allow the pg_stat_statements extension"
az postgres flexible-server parameter set -g "$RG" -s "$SRV" --name azure.extensions --value "$EXT" -o none
say "2 work_mem 4 MB -> 16 MB"
az postgres flexible-server parameter set -g "$RG" -s "$SRV" --name work_mem --value 16384 -o none
say "3 create the extension and check"
DB=$(admin_url nala)
psql "$DB" -X -v ON_ERROR_STOP=1 -c "CREATE EXTENSION IF NOT EXISTS pg_stat_statements" \
  -c "SELECT extname, extversion FROM pg_extension WHERE extname = 'pg_stat_statements'" \
  -c "SHOW work_mem" -c "SELECT count(*) AS statements_tracked FROM pg_stat_statements"
say "done: query tracker on, work_mem 16MB"
