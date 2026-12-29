#!/bin/bash
# Rebuild ALL prod data from the saved sources (db/REBUILD.md, decision 71) in one run. Needs: jump host up, cargo, sqlx, psql.
#   infra/envs/prod/rebuild_prod.sh          refuses if the database already has boats
# Log: ~/nala-backups/rebuild_<time>.log . Afterwards: infra/envs/prod/db_logins.sh, restart the web revision.
set -euo pipefail
cd "$(dirname "$0")/../../.."
mkdir -p ~/nala-backups; export LOG=~/nala-backups/rebuild_$(date +%Y-%m-%d_%H%M).log
infra/envs/prod/with_prod_db.sh bash -c '
  set -euo pipefail
  n=$(psql "$DATABASE_URL" -X -At -c "SELECT CASE WHEN to_regclass('\''core.entity'\'') IS NULL THEN 0 ELSE (SELECT count(*) FROM core.entity) END" )
  if [ "$n" != 0 ]; then echo "STOP: this database already has $n entities. The rebuild is for an EMPTY database only." >&2; exit 1; fi
  db/rebuild_prod_steps.sh' 2>&1 | tee -a "$LOG"
echo "Done. Log: $LOG"
