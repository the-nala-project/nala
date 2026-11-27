#!/bin/bash
# Run any command against the PRODUCTION database, through the jump host (the database has no public address).
# Opens an SSH tunnel localhost:6543 -> jump host -> PostgreSQL:5432, signs in with BJ's Entra token
# (nothing stored), runs the command, then closes the tunnel.
# Usage (from ~/nala-project):
#   infra/envs/prod/with_prod_db.sh sqlx migrate info --source db/migrations
#   infra/envs/prod/with_prod_db.sh sqlx migrate run  --source db/migrations
#   infra/envs/prod/with_prod_db.sh cargo run -q --manifest-path code/Cargo.toml -p collector -- <load> --commit
set -euo pipefail
export PATH="$HOME/.cargo/bin:$PATH"
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
TF="$ROOT/infra/envs/prod"
HOST=$(cd "$TF" && terraform output -raw postgres_host)
# The jump host's public IP exists only while it is "up"; ask Azure for the current one.
JUMP=$(az network public-ip show -g rg-nala-prod -n pip-jump-nala-prod --query ipAddress -o tsv 2>/dev/null || true)
[ -n "$JUMP" ] || { echo "The jump host is down. Run: infra/envs/prod/jump.sh up" >&2; exit 1; }
KEY="$HOME/.ssh/nala_prod_jump"
PORT=${NALA_TUNNEL_PORT:-6543} # not 5432; set NALA_TUNNEL_PORT if another tunnel already uses 6543

ssh -i "$KEY" -o ExitOnForwardFailure=yes -o StrictHostKeyChecking=accept-new -o ServerAliveInterval=30 \
    -f -N -M -S "/tmp/nala-prod-tunnel.$$" -L "$PORT:$HOST:5432" "nala@$JUMP"
trap 'ssh -S "/tmp/nala-prod-tunnel.$$" -O exit "nala@$JUMP" 2>/dev/null || true' EXIT

USER_UPN=$(az ad signed-in-user show --query userPrincipalName -o tsv)
enc() { python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1],safe=""))' "$1"; }
# Entra tokens last about an hour and cannot be made longer. The token is not in DATABASE_URL: it sits in a private
# pgpass file that a background loop refreshes every 20 minutes. psql and sqlx read that file each time a process
# connects, so jobs longer than an hour keep working. The file is deleted on exit.
export PGPASSFILE=$(mktemp -t nala-prod-pgpass)
chmod 600 "$PGPASSFILE"
put_token() { local t; t=$(az account get-access-token --resource-type oss-rdbms --query accessToken -o tsv) &&
  printf 'localhost:%s:nala:*:%s\n' "$PORT" "$t" > "$PGPASSFILE.new" && chmod 600 "$PGPASSFILE.new" && mv "$PGPASSFILE.new" "$PGPASSFILE"; }
put_token
( while sleep 1200; do put_token || true; done ) &
REFRESH=$!; disown $REFRESH
trap 'kill $REFRESH 2>/dev/null; rm -f "$PGPASSFILE" "$PGPASSFILE.new"; ssh -S "/tmp/nala-prod-tunnel.$$" -O exit "nala@$JUMP" 2>/dev/null || true' EXIT
# sslmode=require: traffic is still encrypted end to end (the tunnel only carries it).
export DATABASE_URL="postgres://$(enc "$USER_UPN")@localhost:${PORT}/nala?sslmode=require"
echo "PRODUCTION database (via jump host $JUMP)" >&2
cd "$ROOT"
"$@"
