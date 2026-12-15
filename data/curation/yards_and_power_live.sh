#!/bin/bash
# Live: boats out of "Other yards". Run only as: infra/envs/live/mutate.sh bash data/curation/yards_and_power_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/yards_and_power_2026-12-15.sql
