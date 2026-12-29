#!/bin/bash
# Live: Future classics, Hoek and Spirit Yachts to start (BJ Dec 29 2026): Hoek Design, Aluboot, the Hoek Classic 73 and DIXBAY with her film;
# the four Spirit classes set to modern. Adds only.
# Run only as: infra/envs/live/mutate.sh bash data/curation/future_classics_hoek_spirit_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/future_classics_hoek_spirit.sql
