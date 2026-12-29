#!/bin/bash
# LADY MEADOW centerboard film on the Tartan 34C class page (BJ, Dec 13 2026: "yes T34 page.").
# Run only as: infra/envs/live/mutate.sh bash data/curation/tartan_34c_lady_meadow_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/tartan_34c_lady_meadow.sql
