#!/bin/bash
# Create or repair the database logins of the app (id-web-nala-prod) and the weekly dump job (id-backup-nala-prod),
# then reapply the app's grants. Safe to rerun any time; run it after ANY database rebuild or restore.
# Usage (from anywhere; the jump host must be up):  infra/envs/prod/db_logins.sh
set -euo pipefail
cd "$(dirname "$0")/../../.."
RG=rg-nala-prod
WEB=$(az identity show -g "$RG" -n id-web-nala-prod --query principalId -o tsv)
BAK=$(az identity show -g "$RG" -n id-backup-nala-prod --query principalId -o tsv)
[ -n "$WEB" ] && [ -n "$BAK" ] || { echo "STOP: could not read the identities' principalIds (az login?)" >&2; exit 1; }
echo "web    id-web-nala-prod    principalId $WEB"
echo "backup id-backup-nala-prod principalId $BAK"
export WEB BAK
infra/envs/prod/with_prod_db.sh bash -c '
set -euo pipefail
P="$(printf %s "$DATABASE_URL" | sed "s#/nala?#/postgres?#")"
psql "$P" -X -q -v ON_ERROR_STOP=1 -v role=id-web-nala-prod    -v oid="$WEB" -f infra/envs/prod/sql/00_entra_login.sql
psql "$P" -X -q -v ON_ERROR_STOP=1 -v role=id-backup-nala-prod -v oid="$BAK" -f infra/envs/prod/sql/00_entra_login.sql
psql "$P" -X -q -v ON_ERROR_STOP=1 -c "GRANT pg_read_all_data TO \"id-backup-nala-prod\";"
psql "$DATABASE_URL" -X -q -v ON_ERROR_STOP=1 -f infra/envs/prod/sql/02_web_grants_nala_db.sql
echo "--- Entra logins on the server (both identities must be listed as service, with the principalIds above):"
psql "$P" -X -c "SELECT rolname, principaltype, objectid FROM pgaadauth_list_principals(false) ORDER BY 1;"'
