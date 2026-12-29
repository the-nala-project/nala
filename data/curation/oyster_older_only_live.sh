#!/bin/bash
# Live: only the older Oysters under 50 ft stay public (BJ Dec 14 2026, saw the 28 by name). Run only as: infra/envs/live/mutate.sh bash data/curation/oyster_older_only_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/oyster_older_only.sql
