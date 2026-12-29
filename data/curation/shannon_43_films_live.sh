#!/bin/bash
# Approved by BJ Dec 13 2026: the BRISTOL ROSE and Walt Schulz Sketch Rig films on the Shannon 43 class page.
#   infra/envs/live/mutate.sh bash data/curation/shannon_43_films_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/shannon_43_films.sql
