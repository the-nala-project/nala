#!/bin/bash
# Live: AVISTA, a 1977 Swan 411, and her film. Run only as: infra/envs/live/mutate.sh bash data/curation/swan_411_avista_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/swan_411_avista.sql
