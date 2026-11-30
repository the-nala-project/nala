#!/bin/bash
# Database dump to ~/nala-backups and to the storage account's backups container. Non-interactive.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
allow_my_ip
F="$BK/nala_$(date +%Y-%m-%d_%H%M).dump"
pg_dump "$(admin_url nala)" -Fc --no-owner -f "$F" && pg_restore -l "$F" >/dev/null
SA=$(out storage_account); KEY=$(az storage account keys list -n "$SA" -g "$(out resource_group)" --query "[0].value" -o tsv)
az storage blob upload --account-name "$SA" --account-key "$KEY" -c backups -f "$F" -n "$(basename "$F")" --only-show-errors -o none
cp "$ENVF" "$BK/env.live.$(date +%Y-%m-%d)" ; cp "$HERE/terraform.tfstate" "$BK/live.tfstate.$(date +%Y-%m-%d_%H%M)" 2>/dev/null || true
echo "backup: $F ($(du -h "$F" | cut -f1)), also in blob backups/"
