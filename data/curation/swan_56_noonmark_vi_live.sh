#!/bin/bash
# Live: NOONMARK VI, a 1998 Swan 56, and her film. Run only as: infra/envs/live/mutate.sh bash data/curation/swan_56_noonmark_vi_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/swan_56_noonmark_vi.sql
