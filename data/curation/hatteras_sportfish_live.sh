#!/bin/bash
# Live: Hatteras convertibles marked as sport fishermen. Run only as: infra/envs/live/mutate.sh bash data/curation/hatteras_sportfish_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/hatteras_sportfish_2026-12-15.sql
