#!/bin/bash
# Live: Swan 40 hull 142 film
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/swan_40_frers_142_film.sql || die "Swan 40 hull 142 film"
