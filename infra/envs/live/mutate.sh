#!/bin/bash
# The ONLY way to change live (BJ's SOP, Dec 3 2026; changed Dec 9 2026): the change, then a complete backup. No backup before.
#   infra/envs/live/mutate.sh <command...>
#   infra/envs/live/mutate.sh bash -c '. infra/envs/live/lib.sh; psql "$(admin_url nala)" -c "UPDATE ..."'
# The "after" backup is taken even if the command fails or is stopped with Ctrl-C. Azure's 35-day point-in-time restore covers the time before.
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
[ $# -gt 0 ] || die "usage: mutate.sh <command...>"
if guarded; then "$@"; exit $?; fi
B="$HERE/backup_all.sh"; NEED=6   # GB: room for the after backup, checked before anything starts
FREE=$(df -g "$BKW" | awk 'NR==2{print $4}')
[ "$FREE" -ge "$NEED" ] || die "only ${FREE} GB free; the after backup needs $NEED. NOTHING was run."
export NALA_BACKUP_RUN=$$; M="$BK/.mutation_$$"; echo "$(date) $*" > "$M"
trap : INT TERM HUP
say "run: $*"; "$@"; RC=$?
rm -f "$M"; unset NALA_BACKUP_RUN
say "SOP: complete backup AFTER (command ended with $RC)"
"$B" after || die "THE AFTER BACKUP FAILED (command ended with $RC). Run it now: infra/envs/live/backup_all.sh after"
echo "$(date '+%F %T') rc=$RC $*" >> "$BK/mutations.log"
exit $RC
