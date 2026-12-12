#!/bin/bash
# Complete backup of the ENTIRE environment (BJ's standing rule, Dec 3 2026: one after every push; Dec 9 2026: no longer one before).
#   infra/envs/live/backup_all.sh [before|after|...]     -> /Volumes/yachtpedigree/nala-backups (or ~/nala-backups)/flashback_<time>/ + dev_<time>_<word>/
# flashback.sh: live database, code bundle, running app image, Azure configuration, Terraform state, secrets, DNS, bronze (also in Azure).
# (bronze_local is in the flashback half, so the project archive does not hold it twice.)
# dev_: staging database, the whole project folder, Claude's memory and settings. Then everything is read back and checked.
# Any failure stops with a non-zero exit, so release.sh stops too.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"; umask 077
FREE=$(df -g "$BKW" | awk 'NR==2{print $4}')
[ "$FREE" -ge 6 ] || die "only ${FREE} GB free on the backup disk, a backup needs about 4: make room first (nothing is deleted by itself)"
X="$BKW/dev_$(date +%Y-%m-%d_%H%M)_${1:-manual}"; mkdir -p "$X"
L="$X/flashback.log"; "$HERE/flashback.sh" 2>&1 | tee "$L"
D=$(sed -nE 's/^=== [0-9:]+ DONE: ([^ ]+) .*/\1/p' "$L" | tail -1); [ -n "$D" ] && [ -d "$D" ] || die "flashback did not finish"
! grep -E '^(FAILED|export of rg-nala-live)' "$L" || die "flashback has failed parts (above)"
say "staging database, project folder, Claude memory"
pg_dump "$(admin_url nala_stage)" -Fc --no-owner -f "$X/nala_stage.dump"
psql "$(admin_url nala_stage)" -X -qAt -F'|' -c "SELECT 'entity',count(*) FROM core.entity UNION ALL SELECT 'claims',count(*) FROM core.claim UNION ALL SELECT 'relationships',count(*) FROM core.relationship UNION ALL SELECT 'migrations',count(*) FROM _sqlx_migrations" > "$X/stage_counts.txt"
arch() { local rc=0; tar "$@" || rc=$?; [ $rc -le 1 ] || die "tar failed ($rc)"; }   # 1 = a file changed while read
arch -czf "$X/nala-project.tgz" --exclude nala-project/code/target --exclude nala-project/bronze_local -C "$(dirname "$ROOT")" "$(basename "$ROOT")"
arch -czf "$X/claude_memory_and_hooks.tgz" -C "$HOME" .claude/projects/-Users-bj-nala-project/memory .claude/settings.json
say "check"
pg_restore -f /dev/null "$D/db/nala.dump";       echo "live database: reads back"
pg_restore -f /dev/null "$X/nala_stage.dump";    echo "staging database: reads back"
for z in "$X"/*.tgz "$D/bronze/bronze_local.tgz"; do gzip -t "$z"; done; echo "archives: good"
git -C "$ROOT" bundle verify "$D/git/nala.bundle" >/dev/null 2>&1; echo "code: good"
(cd "$D" && shasum -a 256 -c SHA256SUMS >/dev/null); (cd "$X" && shasum -a 256 *.dump *.tgz > SHA256SUMS); echo "checksums: good"
cat "$D/db/counts.txt"
NOTE="second copy on the Mac"; RC2=0; second_copy "$D" "$X" || RC2=$?
case $RC2 in 0) ;; 2) NOTE="one copy on the drive, the non-secret part also in Azure" ;; *) NOTE="NO SECOND COPY (reason above)" ;; esac
say "BACKUP COMPLETE (${1:-manual}): $D ($(du -sh "$D" | cut -f1)) + $X ($(du -sh "$X" | cut -f1)); $(df -g "$BKW" | awk 'NR==2{print $4}') GB free; $NOTE"
# BJ Dec 12 2026: old backups age out by the rule in tools/roll_backups.py (majors for good). A problem there never fails this backup.
if [ "$BKW" != "$BK" ]; then say "rolling archive"; python3 -I "$ROOT/tools/roll_backups.py" --auto || echo "rolling archive: nothing more removed (reason above); the backup itself is complete"; fi
