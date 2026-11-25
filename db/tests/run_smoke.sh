#!/bin/bash
# Applies all migrations + smoke test on the dev DB inside ONE transaction, then ROLLS BACK. Leaves nothing behind.
set -euo pipefail
cd "$(dirname "$0")/.."
HOST=$(cd ../infra/envs/dev && terraform output -raw postgres_host)
USER_UPN=$(az ad signed-in-user show --query userPrincipalName -o tsv 2>/dev/null)
export PGPASSWORD=$(az account get-access-token --resource-type oss-rdbms --query accessToken -o tsv 2>/dev/null)
{
  echo "BEGIN;"
  for f in migrations/*.sql; do echo "\\echo '>> $f'"; echo "\\i $f"; done
  echo "\\i tests/smoke_test.sql"
  echo "ROLLBACK;"
  echo "\\echo '== ROLLED BACK: database left unchanged'"
} | psql "host=$HOST dbname=nala user=$USER_UPN sslmode=require" -v ON_ERROR_STOP=1 -X -q
