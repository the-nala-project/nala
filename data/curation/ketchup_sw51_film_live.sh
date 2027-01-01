#!/bin/bash
# Live: KETCHUP film
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/ketchup_sw51_film.sql || die "KETCHUP film"
