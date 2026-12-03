#!/bin/bash
# Migration rehearsal (BJ Dec 3 2026): the new migrations run on a fresh COPY of live, on this Mac, before anything is pushed.
# Live is only read (a dump). The copy is a throwaway PostgreSQL in a temporary folder; it listens on this Mac only.
# Stops if a migration fails, or if any table of live would end with fewer rows (APPROVED_ROWS=<file>: lines "schema.table" BJ approved).
#   infra/envs/live/rehearse.sh [command...]   the command (release: the page check) runs twice on the copy, REHEARSAL_PHASE=before and =after the migrations
# Needs PostgreSQL 16 on the Mac. Left out of the copy: age and vector (no table of live uses them).
set -euo pipefail
. "$(dirname "$0")/lib.sh"; cd "$ROOT"
BASE=/Volumes/yachtpedigree; [ -d "$BASE" ] || BASE=${TMPDIR:-/tmp}
PG=/opt/homebrew/opt/postgresql@16/bin
[ -x "$PG/postgres" ] || die "PostgreSQL 16 is not on this Mac (brew install postgresql@16): the new migrations cannot be rehearsed"
PORT=54329; export LC_ALL=C; W=$(mktemp -d "$BASE/nala_rehearse.XXXXXX"); S=$(mktemp -d /tmp/nalarh.XXXX)
trap '"$PG/pg_ctl" -D "$W/db" -m immediate stop >/dev/null 2>&1 || true; rm -rf "$W" "$S"' EXIT
U="postgres://postgres@127.0.0.1:$PORT/nala"
say "rehearsal: copy of live on this Mac"
"$PG/pg_dump" "$(admin_url nala)" -Fc --no-owner --no-privileges -f "$W/live.dump"
"$PG/initdb" -D "$W/db" -U postgres -A trust -E UTF8 --locale=en_US.UTF-8 --locale-provider=icu --icu-locale=en-US >/dev/null   # text sorts as on live
"$PG/pg_ctl" -D "$W/db" -w -l "$W/pg.log" -o "-p $PORT -c listen_addresses=127.0.0.1 -k $S -c fsync=off" start >/dev/null
psql "postgres://postgres@127.0.0.1:$PORT/postgres" -X -q -v ON_ERROR_STOP=1 -c "CREATE DATABASE nala" \
  -c "CREATE ROLE nalaadmin SUPERUSER" -c "CREATE ROLE nala_web" -c "CREATE ROLE nala_loader" -c "CREATE ROLE nala_curator"
"$PG/pg_restore" -l "$W/live.dump" | grep -vE ' (age|vector)( |$)|ag_catalog' > "$W/list"
"$PG/pg_restore" --no-owner --no-privileges --exit-on-error -L "$W/list" -d "$U" "$W/live.dump"
rows() { psql "$1" -X -qAt -c "SELECT format('SELECT %L||''|''||count(*) FROM %I.%I;', schemaname||'.'||tablename, schemaname, tablename)
  FROM pg_tables WHERE schemaname NOT IN ('pg_catalog','information_schema','ag_catalog','nala') ORDER BY 1" | psql "$1" -X -qAt -v ON_ERROR_STOP=1 | LC_ALL=C sort; }
rows "$U" > "$W/before"; [ "$(wc -l < "$W/before")" -ge 30 ] || die "the copy has too few tables"
echo "copy: $(wc -l < "$W/before" | tr -d ' ') tables, $(psql "$U" -X -qAt -c 'SELECT count(*) FROM core.entity') boats, classes and builders"
export REHEARSAL_PORT=$PORT REHEARSAL_DIR=$W
[ $# = 0 ] || REHEARSAL_PHASE=before "$@"
say "rehearsal: new migrations"
DATABASE_URL="$U" sqlx migrate run --source db/migrations
rows "$U" > "$W/after"
BAD=$(python3 -I -c '
import sys
r = lambda f: dict(l.strip().split("|") for l in open(f))
a, b = r(sys.argv[1]), r(sys.argv[2]); ok = {l.strip() for l in open(sys.argv[3])}
for t, n in a.items():
    if t not in ok and int(b.get(t, -1)) < int(n): print(f"{t}: {n} rows before, {b.get(t, chr(45))} after")
' "$W/before" "$W/after" "${APPROVED_ROWS:-/dev/null}")
[ -z "$BAD" ] || die "the migrations would lose rows. Show BJ this and get his yes first:
$BAD"
echo "rehearsal: no table lost a row"
[ $# = 0 ] || REHEARSAL_PHASE=after "$@"
