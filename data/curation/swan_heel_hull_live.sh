#!/bin/bash
# Live: Heel & Hull's Nautor's Swan documentary, first film on the Swan builder page, and on the S&S designer page (BJ Dec 31 2026). Run only as: infra/envs/live/mutate.sh bash data/curation/swan_heel_hull_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/swan_heel_hull_2026-12-31.sql
