#!/bin/bash
# Live: Alerion Express 38 and Alerion 41: designers and published figures. Run only as: infra/envs/live/mutate.sh bash data/curation/alerion_38_41_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/alerion_38_41.sql
