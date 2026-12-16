#!/bin/bash
# Live: the Luders 16 exception, class, builder, designer, two boats and films (BJ Dec 16 2026).
# Run only as: infra/envs/live/mutate.sh bash data/curation/luders_16_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/luders_16.sql || die "Luders 16: nothing loaded"
