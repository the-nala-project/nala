#!/bin/bash
# Live: the six videos whose class page exists. Run only as: infra/envs/live/mutate.sh bash data/curation/videos_next_release_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/videos_next_release_2026-12-12.sql
