#!/bin/bash
# Release block (BJ Dec 3 2026): nothing drops off a public page unless BJ saw the list and said yes. Changes nothing anywhere.
# Runs the new code here and compares every line of text, picture and link of every main page and class page with the live site
# (tools/page_snap.py); the Chuck Paine section is checked by name and cannot be approved away.
# New migrations: rehearse.sh runs this on its copy of live: the code that is live now before the migrations, the new code after them
# (same copy, so only real changes show). Otherwise: the new code on live data, read only, against the live site.
#   infra/envs/live/page_check.sh          APPROVED_DROPS=<file>: the printed lines BJ has read and approved
set -euo pipefail
. "$(dirname "$0")/lib.sh"; cd "$ROOT"
PORT=8097; W=$(mktemp -d); PID=
trap '[ -z "$PID" ] || { kill $PID; wait $PID; } 2>/dev/null || true; rm -rf "$W"' EXIT
if [ -z "${REHEARSAL_PORT:-}" ]; then
  psql "$(admin_url nala)" -X -Atc "SELECT version FROM _sqlx_migrations" | sort > "$W/on_live"
  [ -s "$W/on_live" ] || die "live's migrations could not be read"
  ls db/migrations/*.sql | sed -E 's|.*/([0-9]+)_.*|\1|' | sort > "$W/files"
  if [ -n "$(comm -13 "$W/on_live" "$W/files")" ]; then
    if [ "${NO_REHEARSAL:-0}" = 1 ]; then echo "TEST ONLY: new migrations not rehearsed"   # release.sh never sets this
    else rm -rf "$W"; exec "$HERE/rehearse.sh" "$HERE/page_check.sh"; fi; fi
  DB="postgres://nala_web:$DB_APP_PASSWORD@$(out db_host):5432/nala?sslmode=require&options=-c%20default_transaction_read_only%3Don%20-c%20statement_timeout%3D120000"   # any one read over 2 minutes is stopped by the database itself, even if this Mac has gone (Dec 30 2026)
else DB="postgres://postgres@127.0.0.1:$REHEARSAL_PORT/nala"; fi
! curl -s -o /dev/null "http://localhost:$PORT/" || die "port $PORT is already in use"
build() { cargo build -q --release --manifest-path "$1/code/Cargo.toml" -p console; }
if [ "${REHEARSAL_PHASE:-}" = before ]; then   # the code that is live now, built from its commit in its own folder
  SHA=$(sed -nE 's/^web_image *= *".*:([0-9a-f]{40})"/\1/p' "$HERE/terraform.tfvars"); [ -n "$SHA" ] || die "the live version is not in terraform.tfvars"
  L=$(dirname "$REHEARSAL_DIR")/nala_live_code; mkdir -p "$L"
  if [ "$(cat "$L/sha" 2>/dev/null)" != "$SHA" ]; then rm -rf "$L/src" "$L/sha"; mkdir "$L/src"; git archive "$SHA" | tar -xm -C "$L/src"; fi
  (cd "$L/src"; CARGO_TARGET_DIR="$L/target" build "$L/src"); echo "$SHA" > "$L/sha"; BIN="$L/target/release/console"
else build "$ROOT"; BIN="$ROOT/code/target/release/console"; fi
# the same switches as live, with made-up keys: nothing here can send mail or take money
CUR=$(sed -nE 's/^curators_url *= *"(.*)"/\1/p' "$HERE/terraform.tfvars")
NALA_NO_WARM=1 NALA_PUBLIC=1 PORT=$PORT NALA_PUBLIC_URL=http://localhost:$PORT NALA_TOKEN_RENEW_SECS=315360000 NALA_STRIPE_LIVE=1 STRIPE_SECRET_KEY=none \
  NALA_EMAIL_PROVIDER=resend NALA_EMAIL_KEY=none NALA_EMAIL_FROM=none NALA_CURATORS_URL="$CUR" STRIPE_WEBHOOK_SECRET=none DATABASE_URL="$DB" \
  "$BIN" --public > "$W/log" 2>&1 & PID=$!
for i in $(seq 1 40); do curl -s -o /dev/null "http://localhost:$PORT/" && break; [ $i != 40 ] || die "the new site did not start: $(tail -3 "$W/log")"; sleep 1; done
# the heavy pages answer slowly the first time over the long link to Azure (Dec 28 2026: /voyages timed out at 60 s); ask for them once, up to 5 minutes each
[ "${QUICK_SKIP_HEAVY:-0}" = 1 ] || for p in /voyages /fleet /finder; do curl -s -o /dev/null -m 300 "http://localhost:$PORT$p" || echo "warm-up of $p did not finish; the check will try it again"; done
if [ -z "${REHEARSAL_PHASE:-}" ]; then
  python3 -I tools/page_snap.py snap https://yachtpedigree.com "$W/live.json" ${PAGES_JSON:+"$PAGES_JSON"}   # PAGES_JSON: quick.sh, only these pages
  [ -z "${KEEP_LIVE:-}" ] || cp "$W/live.json" "$KEEP_LIVE"   # the reading of live, for the compare after the release
else
  if [ "$REHEARSAL_PHASE" = before ]; then python3 -I tools/page_snap.py snap "http://localhost:$PORT" "$REHEARSAL_DIR/live.json"; exit; fi
  cp "$REHEARSAL_DIR/live.json" "$W/live.json"
fi
python3 -I tools/page_snap.py snap "http://localhost:$PORT" "$W/new.json" "$W/live.json"
# the price comes from Stripe, which made-up keys cannot read: the wording without it stands for live's price (release.sh step 8 sees the real one)
python3 -I -c '
import json, sys
f = sys.argv[1]; d = json.load(open(f)); t = d["/pricing"][1]
if not sys.argv[2]: d["/pricing"][1] = {k.replace("Price shown at checkout", "$29"): n for k, n in t.items()}
if not sys.argv[2]:   # the same on every class page: "Get a $29 dossier on her"
    for p, v in d.items(): v[1] = {k.replace("these boats? Get a full dossier", "these boats? Get a $29 dossier"): n for k, n in v[1].items()}
json.dump(d, open(f, "w"))' "$W/new.json" "${REHEARSAL_PHASE:-}"
python3 -I tools/page_snap.py diff "$W/live.json" "$W/new.json" > "$W/lost" && RC=0 || RC=$?
[ $RC -le 1 ] || die "the pages could not be compared"
! grep 'CHUCK PAINE' "$W/lost" || die "the Chuck Paine section is not whole"
LC_ALL=C sort -u "$W/lost" > "$W/l"; LC_ALL=C sort -u "${APPROVED_DROPS:-/dev/null}" > "$W/ok"
GONE=$(LC_ALL=C comm -23 "$W/l" "$W/ok")
if [ -n "$GONE" ]; then
  # BJ Dec 30 2026 ("your automation scripts need work... wasting my time"): when BJ is at the terminal he sees the list and answers here,
  # instead of the run stopping and being started again with a file of approved lines. Unattended, it still stops.
  if [ -r /dev/tty ] && [ -z "${NO_ASK:-}" ]; then
    printf '\nThese would drop off a public page:\n%s\n\nType yes to let them go and carry on, anything else to stop: ' "$GONE" > /dev/tty
    while read -r -t 1 -n 10000 _ < /dev/tty; do :; done   # throw away keys pressed while the check ran (Dec 30 2026: stray keys spoiled the yes)
    read -r ANS < /dev/tty || ANS=
    ANS=$(printf '%s' "$ANS" | tr -cd '[:alpha:]' | tr '[:upper:]' '[:lower:]')
    case "$ANS" in *yes) ;; *) die "stopped: BJ did not let these go (answer read: '$ANS')" ;; esac
    [ -z "${APPROVED_SAVE:-}" ] || printf '%s\n' "$GONE" >> "$APPROVED_SAVE"
    echo "BJ let these go ($(printf '%s\n' "$GONE" | wc -l | tr -d ' ') lines)"
  else die "these would drop off a public page. Show BJ the list and get his yes first:
$GONE"; fi
fi
echo "page check: nothing drops, Chuck Paine section whole"
