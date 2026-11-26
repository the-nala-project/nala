#!/bin/bash
# Runs ONE test file on the dev DB inside a transaction, then ROLLS BACK. Usage: db/tests/run_one.sh tests/test_0010_name_alias.sql
set -euo pipefail
cd "$(dirname "$0")/.."
HOST=$(cd ../infra/envs/dev && terraform output -raw postgres_host)
USER_UPN=$(az ad signed-in-user show --query userPrincipalName -o tsv 2>/dev/null)
export PGPASSWORD=$(az account get-access-token --resource-type oss-rdbms --query accessToken -o tsv 2>/dev/null)
{ echo "BEGIN;"; echo "\\i $1"; echo "ROLLBACK;"; echo "\\echo '== ROLLED BACK: database left unchanged'"; } \
  | psql "host=$HOST dbname=nala user=$USER_UPN sslmode=require" -v ON_ERROR_STOP=1 -X -q
