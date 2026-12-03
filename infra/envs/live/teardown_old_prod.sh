#!/bin/bash
# Delete the OLD environment (infra/envs/prod: rg-nala-prod and its Azure-managed rg-nala-prod-cae-infra). Irreversible.
# Nothing in it is kept (BJ 2026-11-30: only the bronze files and the code matter; both are on the Mac and in git/Blob).
# Runs in the background on Azure's side; takes ~10-20 minutes. The new live environment is not touched.
set -euo pipefail
. "$(dirname "$0")/lib.sh"; mutate_guard "$@"   # SOP: backup before and after
for g in rg-nala-prod rg-nala-prod-cae-infra; do
  if [ "$(az group exists -n $g)" = true ]; then az group delete -n $g --yes --no-wait; echo "deleting $g"; else echo "$g: already gone"; fi
done
