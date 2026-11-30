#!/bin/bash
# The whole of db/REBUILD.md (steps 1-11b) in one go, against the database DATABASE_URL points at.
# Run it ONLY through infra/envs/prod/rebuild_prod.sh (which opens the tunnel and refuses a database that has data).
# Stops at the first failing step. Every step is logged with its time to $LOG.
set -euo pipefail
cd "$(dirname "$0")/.."
LOG=${LOG:-/dev/null}
C() { cargo run -q --release --manifest-path code/Cargo.toml -p collector -- "$@"; }
SITES=(hinckleybrokerage.com www.wellingtonyachts.com www.curtisstokes.net knot10.com www.northpointyachtsales.com www.crusaderyachts.com)
step() { echo; echo "=== $(date '+%H:%M:%S') $*" | tee -a "$LOG"; }
fixups() {   # step 7: only the data parts of migrations 30 and 31, plus 32, 36, 37 whole (all guarded, safe to repeat)
  { sed -n '/keep SW51s\/52s in the same class/,$p' db/migrations/20261127000030_design_family_rule.sql
    sed -n '/^-- 2\. restore:/,$p'                db/migrations/20261127000031_catalog_restore_strict_size.sql
    cat db/migrations/20261127000032_drop_sabre_34.sql
    cat db/migrations/20261127000036_bermuda40_designer.sql db/migrations/20261127000037_block_island_40.sql
  } > /tmp/nala_fixups.sql
  psql "$DATABASE_URL" -X -q -v ON_ERROR_STOP=1 -f /tmp/nala_fixups.sql; }

step "build the collector (release)";          cargo build -q --release --manifest-path code/Cargo.toml -p collector
step "1  schema + seeds";                       sqlx migrate run --source db/migrations
step "1b rules first (replay import)";          db/curation/replay.sh import > /tmp/nala_replay_1b.json; tail -c 600 /tmp/nala_replay_1b.json
for s in "${SITES[@]}"; do step "2  broker pages: $s"; C load --dir "bronze_local/$s" --commit; done
step "3  USCG load";                            C uscg load --file "bronze_local/uscg/vesdocNov26Rtab.txt" --commit
step "3  USCG match";                           C uscg match --commit
step "3  USCG fleet";                           C uscg fleet --commit
step "4  Canada load / match / fleet";          C canada load --commit; C canada match --commit; C canada fleet --commit
step "5  design catalog";                       C catalog --commit
step "7  data fix-ups (30 tail, 31 §2-4, 32, 36, 37)"; fixups
step "8  images";                               C images --commit
step "9  equipment reader";                     C gear --commit --dir $(printf 'bronze_local/%s ' "${SITES[@]}")
step "9b engine reader (migration 43)";        C engines --commit --dir $(printf 'bronze_local/%s ' "${SITES[@]}")
step "10 auto-review";                          psql "$DATABASE_URL" -X -c "SELECT * FROM core.auto_review('rule:initial-load-v1')"
step "11 curation replay";                      db/curation/replay.sh import > /tmp/nala_replay_11.json; tail -c 1500 /tmp/nala_replay_11.json
step "11b second pass: fleets";                 C uscg fleet --commit; C canada fleet --commit
step "11b fix-ups again";                       fixups
step "11b replay again";                        db/curation/replay.sh import > /tmp/nala_replay_11b.json; tail -c 600 /tmp/nala_replay_11b.json
step "11b third round (no auto-review here)";   C uscg fleet --commit; C uscg match --commit; C canada match --commit; C canada fleet --commit
step "11b replay, last";                        db/curation/replay.sh import > /tmp/nala_replay_11c.json; tail -c 1500 /tmp/nala_replay_11c.json
step "12 counts (Nov 27 prod in brackets)"
psql "$DATABASE_URL" -X <<'SQL'
SELECT 'hulls live (2,388)'        AS check, count(*) FROM core.entity WHERE entity_type='hull'   AND merged_into IS NULL
UNION ALL SELECT 'designs live (225)', count(*) FROM core.entity WHERE entity_type='design' AND merged_into IS NULL
UNION ALL SELECT 'designs merged (1)', count(*) FROM core.entity WHERE entity_type='design' AND merged_into IS NOT NULL
UNION ALL SELECT 'gear facts (1,426)', count(*) FROM core.claim WHERE asserted_by = 'collector:gear' AND recorded_to IS NULL
UNION ALL SELECT 'images (27)',        count(*) FROM bronze.image
UNION ALL SELECT 'migrations (41)',    count(*) FROM _sqlx_migrations;
SQL
