#!/bin/bash
# Live: MOON TIDE to Morris 38. Run only as: infra/envs/live/mutate.sh bash data/curation/moon_tide_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/moon_tide_2026-12-12.sql
