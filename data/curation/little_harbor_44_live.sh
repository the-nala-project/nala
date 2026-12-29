#!/bin/bash
# Live: the 44 missing Little Harbor sailboats. Run only as: infra/envs/live/mutate.sh bash data/curation/little_harbor_44_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/little_harbor_44.sql
