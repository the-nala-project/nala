#!/bin/bash
# Live: Swan 43 hull #12, 1969, for sale in Phuket (BJ Dec 31 2026). Run only as: infra/envs/live/mutate.sh bash data/curation/swan_43_hull_12_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/swan_43_hull_12.sql
