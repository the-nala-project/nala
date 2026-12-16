#!/bin/bash
# Live: one film off the Shannon builder page, and plain titles for three bargain films (BJ, Dec 15 2026). Run only through infra/envs/live/mutate.sh, with BEFORE=1 (it removes a row).
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/shannon_joy_film_off.sql || exit 1
psql "$(admin_url nala)" -X -P pager=off -f data/curation/bargain_film_titles.sql
