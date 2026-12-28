#!/bin/bash
# Live: WILD GOOSE's film (BJ, Dec 28 2026). Run only through infra/envs/live/mutate.sh.
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/shannon_43_wild_goose_film.sql
