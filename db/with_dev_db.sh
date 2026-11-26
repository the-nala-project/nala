#!/bin/bash
# Run any command with DATABASE_URL pointing at the DEV database (Entra token sign-in; nothing stored).
# Usage (from ~/nala-project): db/with_dev_db.sh cargo run -q --manifest-path code/Cargo.toml -- load
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HOST=$(cd "$ROOT/infra/envs/dev" && terraform output -raw postgres_host)
USER_UPN=$(az ad signed-in-user show --query userPrincipalName -o tsv 2>/dev/null)
TOKEN=$(az account get-access-token --resource-type oss-rdbms --query accessToken -o tsv 2>/dev/null)
enc() { python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1],safe=""))' "$1"; }
export DATABASE_URL="postgres://$(enc "$USER_UPN"):$(enc "$TOKEN")@${HOST}:5432/nala?sslmode=require"
cd "$ROOT"
exec "$@"
