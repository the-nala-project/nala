#!/bin/bash
# Approved by BJ Dec 13 2026: Walt Schulz's 1993 film on the Shannon builder page.
#   infra/envs/live/mutate.sh bash data/curation/shannon_1993_film_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/shannon_1993_film.sql
