#!/bin/bash
# Live: EL TIBURON (Swan 44/037) and her broker's film (BJ, Jan 1 2027). Adds only. Run only through infra/envs/live/mutate.sh.
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/swan_44_el_tiburon.sql || die "EL TIBURON did not load"
