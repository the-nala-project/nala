#!/bin/bash
# Live: the Alden Caravelle 42 film off BOUNDING HOME (BJ Dec 28 2026). Run only through infra/envs/live/mutate.sh.
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/bounding_home_film_off.sql
