#!/bin/bash
# Live: BJ's video list, batch 3. Run only as: infra/envs/live/mutate.sh bash data/curation/videos_batch3_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/videos_batch3_2026-12-12.sql
