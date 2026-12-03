#!/bin/bash
# Release block (BJ Dec 3 2026): nothing drops off a public page unless BJ saw the list and said yes. Changes nothing anywhere.
# Runs the new code here against live data (read only) and compares every link and home page yard with the live site.
# If the release carries migrations live does not have, staging (with them applied) is compared as well.
#   infra/envs/live/page_check.sh          APPROVED_DROPS=<file>: lines "page link" BJ has read and approved
set -euo pipefail
. "$(dirname "$0")/lib.sh"; cd "$ROOT"
LIVE=https://yachtpedigree.com; PORT=8097; H=$(out db_host); W=$(mktemp -d); PID=
trap '[ -z "$PID" ] || { kill $PID; wait $PID; } 2>/dev/null || true; rm -rf "$W"' EXIT
PAGES="/ /sail /sail/motor-sailors /power /power/trawlers /designers /builders /fleet /finder /about /services /voyages"
links() { # base page: the links and yard headings of one page
  local c; c=$(curl -s --max-time 60 -o "$W/page" -w '%{http_code}' "$1$2?r=$RANDOM") || die "could not read $1$2" >&2
  [ "$c" = 200 ] || { echo "page-gone-$c"; return 0; }
  { grep -oE 'href="/[^"#?]*|class="yard">[^<]*' "$W/page" || true; } | sed -E 's/^(href="|class="yard">)//' | LC_ALL=C sort -u; }
site() { # database, port, extra URL options
  curl -s -o /dev/null "http://localhost:$2/" && die "port $2 is already in use"
  NALA_PUBLIC=1 PORT=$2 NALA_PUBLIC_URL=http://localhost:$2 \
    DATABASE_URL="postgres://nala_web:$DB_APP_PASSWORD@$H:5432/$1?sslmode=require&options=-c%20default_transaction_read_only%3Don" \
    code/target/release/console --public > "$W/log" 2>&1 & PID=$!
  for i in $(seq 1 40); do curl -s -o /dev/null "http://localhost:$2/" && return 0; sleep 1; done; die "the new site did not start"; }
compare() { # label
  local n p
  for p in $PAGES; do
    links "$LIVE" "$p" > "$W/live"; links "http://localhost:$PORT" "$p" > "$W/new"
    if grep -qx 'page-gone-404' "$W/live"; then echo "$1 $p: not on live yet (new page)"; continue; fi
    n=$(wc -l < "$W/live"); [ "$n" -ge 10 ] || die "live $p could not be read ($n links)"
    LC_ALL=C comm -23 "$W/live" "$W/new" | sed "s|^|$p |" >> "$W/lost"
    echo "$1 $p: live$n, new$(wc -l < "$W/new")"
  done; kill $PID; wait $PID 2>/dev/null || true; PID=; }
: > "$W/lost"
cargo build -q --release --manifest-path code/Cargo.toml -p console
site nala $PORT; compare "live data"
psql "$(admin_url nala)" -X -Atc "SELECT version FROM _sqlx_migrations" | sort > "$W/on_live"
ls db/migrations/*.sql | sed -E 's|.*/([0-9]+)_.*|\1|' | sort > "$W/files"
comm -13 "$W/on_live" "$W/files" > "$W/fresh"
if [ -s "$W/fresh" ]; then
  psql "$(admin_url nala_stage)" -X -Atc "SELECT version FROM _sqlx_migrations" | sort > "$W/on_stage"
  [ -z "$(comm -23 "$W/fresh" "$W/on_stage")" ] || die "apply the new migrations to staging first: $(tr '\n' ' ' < "$W/fresh")"
  site nala_stage $PORT; compare "staging"
fi
LC_ALL=C sort -u "$W/lost" > "$W/l"; LC_ALL=C sort -u "${APPROVED_DROPS:-/dev/null}" > "$W/ok"
GONE=$(LC_ALL=C comm -23 "$W/l" "$W/ok")
[ -z "$GONE" ] || die "these would drop off a public page. Show BJ the list and get his yes first:
$GONE"
echo "page check: nothing drops"
