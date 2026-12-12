#!/bin/bash
# Live: the Pacific Seacraft 37 class. BJ's yes: Dec 12 2026. Run only as: infra/envs/live/mutate.sh bash data/curation/pacific_seacraft37_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/pacific_seacraft37_2026-12-12.sql
