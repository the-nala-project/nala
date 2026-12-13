#!/bin/bash
# Live: the Tartan 34C, 41 and 42 classes. Run only as: infra/envs/live/mutate.sh bash data/curation/tartans_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/tartan34c_2026-12-12.sql || die "Tartan 34C did not load"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/tartan41_42_2026-12-12.sql
