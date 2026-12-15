#!/bin/bash
# The ONLY way to change live. Backups by BJ's rule of Dec 14 2026 (CLAUDE.md rule 1):
#   a data load (bash data/curation/<name>_live.sh, add_images.sh) that only adds or hides   no backup of its own
#   anything that could destroy (deletes, drops, overwrites, merges, resizes, such a migration)   complete backup BEFORE;
#       refused until BJ has been told and BEFORE=1 is set
#   a quick release (quick.sh: web pages only, it refuses anything else)   backs up only the code and the old version itself
#   everything else (major releases, deploys, infrastructure, anything not recognised)   complete backup AFTER, even if it fails
#   infra/envs/live/mutate.sh <command...>          BEFORE=1 infra/envs/live/mutate.sh <command...>
#   PLAN=1 infra/envs/live/mutate.sh <command...>   only says which of the three it is; runs nothing
# Azure's 35-day point-in-time restore covers the database for the time between backups.
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
[ $# -gt 0 ] || die "usage: mutate.sh <command...>"
if guarded; then "$@"; exit $?; fi
cd "$ROOT" || die "no project folder"
B="$HERE/backup_all.sh"

# words that can remove or rewrite something; comments are not read. Too many hits is fine, too few is not.
RISKY='(^|[^[:alnum:]_])(drop|delete|truncate|alter|update|merge|merge_entity|split_[a-z_]+|replay_curation|auto_sort|auto_review|settle_models|destroy|restore|pg_restore|--replace|--clean|sku-name|rm)([^[:alnum:]_]|$)'
risky() {   # a file's own CREATE TEMP TABLE is scratch, not live data: updating that exact name is not counted
  local t; t=$(cat "$@"); local n
  for n in $(printf '%s\n' "$t" | sed -nE 's/^[[:space:]]*CREATE TEMP TABLE ([a-z_]+) .*/\1/p' | sort -u); do
    t=$(printf '%s\n' "$t" | sed -E "s/^([[:space:]]*)UPDATE $n( [a-z]+)? SET /\\1/"); done
  printf '%s\n' "$t" | sed -E 's/--[[:space:]].*$//; s/^[[:space:]]*#.*$//; s/ON COMMIT DROP//' | grep -iE -m1 -- "$RISKY"; }

KIND=after; WHY=""
if [ $# -eq 2 ] && [ "$1" = bash ] && [[ "$2" =~ ^data/curation/[A-Za-z0-9_]+_live\.sh$ ]]; then
  KIND=small; FILES=("$2")
  [ -f "$2" ] || die "no such file: $2"
  for f in $(grep -oE '[A-Za-z0-9_./-]+\.(sql|sh|py|csv)' "$2" | sort -u); do
    case "$f" in infra/envs/live/lib.sh|infra/envs/live/mutate.sh) ;;
      *) if [ -f "$f" ]; then FILES+=("$f"); else KIND=after; fi ;; esac   # a file that cannot be read: not small
  done
  WHY=$(risky "${FILES[@]}" || true)
elif [ $# -ge 2 ] && [ "$1" = bash ] && [ "$2" = "$HERE/quick.sh" ]; then KIND=small   # BJ Dec 15 2026
elif [[ "$*" =~ (^|/)(release|up)\.sh ]]; then   # a release is risky if a migration live does not have yet is
  LAST=$(psql "$(admin_url nala)" -X -qAt -c "SELECT max(version) FROM _sqlx_migrations") && [[ "$LAST" =~ ^[0-9]+$ ]] || die "the last migration on live could not be read. NOTHING was run."
  for f in db/migrations/*.sql; do n=$(basename "$f"); n=${n%%_*}
    [ "$n" -gt "$LAST" ] && { W=$(risky "$f" || true); [ -n "$W" ] && WHY="$f: $W"; }
  done
else
  [[ "$*" =~ (^|/)add_images\.sh ]] && KIND=small
  WHY=$(printf '%s\n' "$*" | risky || true)
  for a in "$@"; do case "$a" in infra/envs/live/*|"$HERE"/*) ;; *.sh|*.sql) [ -f "$a" ] && [ -z "$WHY" ] && WHY=$(risky "$a" || true) ;; esac; done
fi
if [ "${PLAN:-0}" = 1 ]; then echo "kind=$KIND${WHY:+, could destroy: $WHY}"; exit 0; fi
if [ -n "$WHY" ] && [ "${BEFORE:-0}" != 1 ]; then
  die "this could remove or rewrite something ($WHY). Tell BJ first; then run it again with BEFORE=1 (complete backup before it). NOTHING was run."; fi

if [ "$KIND" = after ] || [ "${BEFORE:-0}" = 1 ]; then
  FREE=$(df -g "$BKW" | awk 'NR==2{print $4}'); NEED=6; [ "${BEFORE:-0}" = 1 ] && NEED=12
  [ "$FREE" -ge "$NEED" ] || die "only ${FREE} GB free; the backup needs $NEED. NOTHING was run."; fi
if [ "${BEFORE:-0}" = 1 ]; then
  say "complete backup BEFORE"; "$B" before || die "THE BACKUP BEFORE FAILED. NOTHING was run."
  [ "$KIND" = after ] && [[ ! "$*" =~ (^|/)release\.sh ]] && KIND=before; fi

export NALA_BACKUP_RUN=$$; M="$BK/.mutation_$$"; echo "$(date) $*" > "$M"
trap : INT TERM HUP
say "run: $*"; "$@"; RC=$?
rm -f "$M"; unset NALA_BACKUP_RUN
echo "$(date '+%F %T') rc=$RC kind=$KIND before=${BEFORE:-0} $*" >> "$BK/mutations.log"
if [ "$KIND" = after ]; then
  say "complete backup AFTER (command ended with $RC)"
  "$B" after || die "THE AFTER BACKUP FAILED (command ended with $RC). Run it now: infra/envs/live/backup_all.sh after"
else say "command ended with $RC; no backup after it (BJ's rule, Dec 14 2026: $KIND)"; fi
exit $RC
