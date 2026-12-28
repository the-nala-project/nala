#!/bin/bash
# Fails if any script here could change live without the backup guard. Read-only or staging-only scripts are named below.
cd "$(dirname "$0")"; bad=0
for f in *.sh; do case "$f" in
  lib.sh|guard.sh|mutate.sh|guard_check.sh|backup.sh|backup_all.sh|flashback.sh|page_check.sh|rehearse.sh|stage.sh|stage_refresh.sh|testdb.sh) ;;   # testdb = old test server
  *) grep -q 'mutate_guard "\$@"' "$f" || { echo "NO BACKUP GUARD: $f"; bad=1; } ;; esac; done
[ $bad = 0 ] && echo "every script that changes live has the backup guard"; exit $bad
