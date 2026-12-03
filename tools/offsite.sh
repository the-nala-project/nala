#!/bin/bash
# One locked file holding a complete backup set, for a copy away from the Mac (BJ Dec 3 2026). The local backups stay as they are, not encrypted.
# Reads backups, writes only its own new file; touches nothing live and uploads nothing.
#   tools/offsite.sh lock [folder]          newest "after" or "manual" set -> <folder>/offsite_<time>.tar.aes + .sha256, then opened again and compared
#   tools/offsite.sh open <file> <folder>   restore: unpacks into a new folder and checks every file
# The password is the first line of ~/.nala_offsite_key (BJ types it; keep it on paper too), or NALA_OFFSITE_KEY=<file>.
set -euo pipefail; umask 077
K="${NALA_OFFSITE_KEY:-$HOME/.nala_offsite_key}"; die() { echo "STOP: $*" >&2; exit 1; }
[ -s "$K" ] || die "no password file at $K"
[ "$(head -1 "$K" | tr -d '\n' | wc -c)" -ge 16 ] || die "the password needs 16 characters or more"
unlock() { openssl enc -d -aes-256-cbc -pbkdf2 -iter 600000 -md sha256 -pass "file:$K" -in "$1"; }
sums() { local d; for d in "$@"; do (cd "$d" && shasum -a 256 -c SHA256SUMS >/dev/null) || die "checksums do not match: $d"; done; }
case "${1:-}" in
lock)
  B=/Volumes/yachtpedigree/nala-backups; [ -d "$B" ] || B="$HOME/nala-backups"; OUT="${2:-$B/offsite}"; mkdir -p "$OUT"
  X=$(ls -d "$B"/dev_*_after "$B"/dev_*_manual 2>/dev/null | sort | tail -1); [ -n "$X" ] || die "no backup set in $B"
  T=$(basename "$X" | cut -c5-19); D="$B/flashback_$T"; F="$OUT/offsite_$T.tar.aes"
  [ -d "$D" ] && [ -s "$X/SHA256SUMS" ] && grep -q "DONE: $D " "$X/flashback.log" || die "the set $T is not complete"
  [ ! -e "$F" ] || die "$F is already there"
  trap 'rm -f "$F.part"' EXIT
  sums "$D" "$X"
  # plain list of every file's checksum, to compare with what comes back out
  (cd "$B"; find "flashback_$T" "$(basename "$X")" -type f -print0 | sort -z | xargs -0 shasum -a 256) > "$F.part"; WANT=$(shasum -a 256 < "$F.part"); N=$(wc -l < "$F.part")
  tar -cf - -C "$B" "flashback_$T" "$(basename "$X")" | openssl enc -aes-256-cbc -pbkdf2 -iter 600000 -md sha256 -salt -pass "file:$K" -out "$F.part"
  R=$(mktemp -d "$OUT/check.XXXXXX"); trap 'rm -rf "$F.part" "$R"' EXIT
  unlock "$F.part" | tar -xf - -C "$R"
  GOT=$( (cd "$R"; find "flashback_$T" "$(basename "$X")" -type f -print0 | sort -z | xargs -0 shasum -a 256) | shasum -a 256)
  [ "$WANT" = "$GOT" ] || die "what came back out is not the same"
  mv "$F.part" "$F"; (cd "$OUT"; shasum -a 256 "$(basename "$F")" > "$F.sha256")
  echo "LOCKED: $F ($(du -h "$F" | cut -f1)), opened again, $((N)) files identical" ;;
open)
  F="${2:-}"; O="${3:-}"; [ -s "$F" ] && [ -n "$O" ] || die "use: offsite.sh open <file> <new folder>"; [ ! -e "$O" ] || die "$O is already there"
  [ ! -e "$F.sha256" ] || (cd "$(dirname "$F")" && shasum -a 256 -c "$(basename "$F").sha256" >/dev/null) || die "the locked file is damaged"
  mkdir "$O"; unlock "$F" | tar -xf - -C "$O" || die "could not open it (wrong password or damaged file)"
  sums "$O"/flashback_* "$O"/dev_*; echo "OPENED: $O, checksums good; start with $(ls "$O"/flashback_*/RESTORE.md)" ;;
*) sed -n '2,7p' "$0"; exit 1 ;;
esac
