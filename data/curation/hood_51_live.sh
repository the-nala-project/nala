#!/bin/bash
# Live: the four Ted Hood 51s. Run only as: infra/envs/live/mutate.sh bash data/curation/hood_51_live.sh
# After the Far East release: it needs the little-harbor-51-pilothouse redirect live first.
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/hood_51.sql
