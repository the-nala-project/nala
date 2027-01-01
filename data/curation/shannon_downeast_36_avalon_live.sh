#!/bin/bash
# Live: AVALON (1993), the one-off Shannon Custom Downeast 36 by Royal Lowell, as her own Shannon power class (BJ Dec 31 2026). Adds only.
# Run only as: infra/envs/live/mutate.sh bash data/curation/shannon_downeast_36_avalon_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/shannon_downeast_36_avalon.sql
