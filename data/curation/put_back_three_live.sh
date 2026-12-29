#!/bin/bash
# Live: three figures put back. Run only as: infra/envs/live/mutate.sh bash data/curation/put_back_three_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/put_back_three_2026-12-13.sql
