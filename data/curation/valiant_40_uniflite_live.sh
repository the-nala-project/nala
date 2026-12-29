#!/bin/bash
# Live: the 28 early Bellingham Valiant 40s (BJ Dec 14 2026, "Yes, add them"). Run only as: infra/envs/live/mutate.sh bash data/curation/valiant_40_uniflite_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/valiant_40_uniflite.sql
