#!/bin/bash
# BJ's curator console on LIVE (References, Images, Catalog, Journal tabs): http://127.0.0.1:3099   (Ctrl-C stops it)
#   infra/envs/live/console.sh
# Runs under bash whatever the Terminal's shell is (zsh cannot load lib.sh), builds the console if needed, opens the browser.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
cd "$ROOT"
if lsof -nP -iTCP:3099 -sTCP:LISTEN >/dev/null 2>&1; then
  say "console already running: opening http://127.0.0.1:3099/${1:-references}"
  open "http://127.0.0.1:3099/${1:-references}"; exit 0
fi
mutate_guard "$@"   # SOP: backup before it opens and after it closes
[ -x code/target/release/console ] || cargo build -q --release --manifest-path code/Cargo.toml -p console
export DATABASE_URL; DATABASE_URL=$(admin_url nala)
psql "$DATABASE_URL" -X -qAt -c "SELECT 1" >/dev/null || die "cannot reach the live database (password or network)"
( sleep 2; open "http://127.0.0.1:3099/${1:-references}" ) &
say "curator console on LIVE: http://127.0.0.1:3099   (Ctrl-C stops it)"
exec code/target/release/console --addr 127.0.0.1:3099
