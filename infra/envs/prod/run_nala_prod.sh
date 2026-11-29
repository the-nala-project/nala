#!/usr/bin/env bash
set -euo pipefail

RG="rg-nala-prod"
SERVER="psql-nala-prod-csn8"
DB_NAME="nala"
ENTRA_UPN="bjl_sailor_yahoo.com#EXT#@bjlsailoryahoo.onmicrosoft.com"
ENTRA_OID="873eb142-9117-4a55-a432-75403b380630"
WRAPPER_SCRIPT="infra/envs/prod/with_prod_db.sh"
INNER_CMD="${1:-psql \"\$DATABASE_URL\" -c \"\\l\"}"

az postgres flexible-server microsoft-entra-admin create \
  -g "$RG" \
  -s "$SERVER" \
  -u "$ENTRA_UPN" \
  -i "$ENTRA_OID" \
  -o none

"$WRAPPER_SCRIPT" bash -c '
set -euo pipefail
export PGPASSWORD="$(az account get-access-token --resource-type oss-rdbms --query accessToken -o tsv)"
export PGSSLMODE=require

psql -h localhost -p 6543 -U "'"$ENTRA_UPN"'" -d postgres -tc \
  "SELECT 1 FROM pg_database WHERE datname = '\''"'"$DB_NAME"'"'\''" \
  | grep -q 1 || \
psql -h localhost -p 6543 -U "'"$ENTRA_UPN"'" -d postgres -c \
  "CREATE DATABASE '"$DB_NAME"';"

'"$INNER_CMD"'
'
