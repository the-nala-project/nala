#!/bin/bash
# Live: Carl Alberg, Cape Dory 40, four Frers Swans, then Bristol Yachts. Run only as: infra/envs/live/mutate.sh bash data/curation/alberg_bristol_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/alberg_2026-12-12.sql || die "Carl Alberg did not load"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/bristol_2026-12-12.sql
