#!/bin/bash
# Live: THE HARLEN WOOD (2010 Shannon 53 HPS) and her HMY listing (BJ, Jan 1 2027). Adds only. Run only through infra/envs/live/mutate.sh.
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/shannon_53_hps_harlen_wood.sql || die "THE HARLEN WOOD did not load"
