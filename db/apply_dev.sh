#!/bin/bash
# Apply pending migrations to the DEV database with sqlx-cli (records history in _sqlx_migrations).
# Auth: your Entra token (az login) — no stored password. Usage: db/apply_dev.sh [info|run]
set -euo pipefail
export PATH="$HOME/.cargo/bin:$PATH"   # sqlx-cli is installed here by cargo
cd "$(dirname "$0")"
ACTION="${1:-info}"
HOST=$(cd ../infra/envs/dev && terraform output -raw postgres_host)
USER_UPN=$(az ad signed-in-user show --query userPrincipalName -o tsv 2>/dev/null)
TOKEN=$(az account get-access-token --resource-type oss-rdbms --query accessToken -o tsv 2>/dev/null)
enc() { python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1],safe=""))' "$1"; }
export DATABASE_URL="postgres://$(enc "$USER_UPN"):$(enc "$TOKEN")@${HOST}:5432/nala?sslmode=require"
sqlx migrate "$ACTION" --source migrations
