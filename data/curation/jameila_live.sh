#!/bin/bash
# Live: JAMEILA, 2001 Gozzard 44, film on the class (and on her record if she is on file) (BJ Dec 30 2026). Run only as: infra/envs/live/mutate.sh bash data/curation/jameila_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/jameila_2026-12-30.sql
