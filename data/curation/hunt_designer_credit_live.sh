#!/bin/bash
# Live: Ray Hunt's office credited on six Hunt Yachts classes. Run only as: infra/envs/live/mutate.sh bash data/curation/hunt_designer_credit_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/hunt_designer_credit.sql || die "the Hunt credits did not load"
