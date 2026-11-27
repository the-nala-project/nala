#!/bin/bash
# Run any command with DATABASE_URL pointing at the DEV database (Entra token sign-in; nothing stored).
# Usage (from ~/nala-project): db/with_dev_db.sh cargo run -q --manifest-path code/Cargo.toml -- load
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HOST=$(cd "$ROOT/infra/envs/dev" && terraform output -raw postgres_host)
USER_UPN=$(az ad signed-in-user show --query userPrincipalName -o tsv 2>/dev/null)
enc() { python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1],safe=""))' "$1"; }
# Token in a private pgpass file refreshed every 20 minutes (Entra tokens last ~1 hour); see infra/envs/prod/with_prod_db.sh
export PGPASSFILE=$(mktemp -t nala-dev-pgpass)
chmod 600 "$PGPASSFILE"
put_token() { local t; t=$(az account get-access-token --resource-type oss-rdbms --query accessToken -o tsv 2>/dev/null) &&
  printf '%s:5432:nala:*:%s\n' "$HOST" "$t" > "$PGPASSFILE.new" && chmod 600 "$PGPASSFILE.new" && mv "$PGPASSFILE.new" "$PGPASSFILE"; }
put_token
( while sleep 1200; do put_token || true; done ) &
REFRESH=$!; disown $REFRESH
trap 'kill $REFRESH 2>/dev/null; rm -f "$PGPASSFILE" "$PGPASSFILE.new"' EXIT
export DATABASE_URL="postgres://$(enc "$USER_UPN")@${HOST}:5432/nala?sslmode=require"
cd "$ROOT"
"$@"
