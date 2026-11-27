#!/bin/bash
# Dump the nala database and upload it to blob pgdump/ (kept 12 weeks by a lifecycle rule).
# Signs in as the job's managed identity: one token for PostgreSQL, one for Storage. No passwords.
set -euo pipefail
token() { curl -sf -H "X-IDENTITY-HEADER: $IDENTITY_HEADER" \
  "$IDENTITY_ENDPOINT?api-version=2019-08-01&client_id=$AZURE_CLIENT_ID&resource=$1" | jq -r .access_token; }

FILE="/tmp/nala-$(date -u +%Y%m%d-%H%M).dump"
PGPASSWORD="$(token https://ossrdbms-aad.database.windows.net)" PGSSLMODE=require \
  pg_dump --format=custom --no-owner --no-acl --file="$FILE" "$PGDATABASE"
pg_restore --list "$FILE" > /dev/null # the file is readable

curl -sf -X PUT -T "$FILE" \
  -H "Authorization: Bearer $(token https://storage.azure.com/)" \
  -H "x-ms-version: 2023-11-03" -H "x-ms-blob-type: BlockBlob" \
  "https://$STORAGE_ACCOUNT.blob.core.windows.net/pgdump/$(basename "$FILE")"
echo "uploaded pgdump/$(basename "$FILE") ($(du -h "$FILE" | cut -f1))"
