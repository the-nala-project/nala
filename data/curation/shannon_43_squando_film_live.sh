#!/bin/bash
# Live: the film of SQUANDO (BJ, Dec 15 2026). Run only through infra/envs/live/mutate.sh.
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/shannon_43_squando_film.sql
