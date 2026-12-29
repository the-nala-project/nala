#!/bin/bash
# Live: Morris M29 gets her right name, designer and figures. Run only as: infra/envs/live/mutate.sh bash data/curation/morris_m29_live.sh
# After the Far East release: it needs the morris-leigh-30-2000-on redirect live first.
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/morris_m29.sql
