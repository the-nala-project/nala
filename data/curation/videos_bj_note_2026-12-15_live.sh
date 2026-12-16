#!/bin/bash
# Live: the six class films from BJ's note ("yes load em all"). Run only as: infra/envs/live/mutate.sh bash data/curation/videos_bj_note_2026-12-15_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/videos_bj_note_2026-12-15.sql
