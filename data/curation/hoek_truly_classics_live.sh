#!/bin/bash
# Live: Hoek's Truly Classic 51, 56, 65 and 75 with every hull Hoek Design lists, WEATHERLY as the 65's custom sister, and the one-offs
# TINTAGEL (Vitters 1994) and BARTELLI II (Dutch Built Yachts 1996); five films; all in Future classics (BJ Dec 31 2026). Adds only.
# Run only as: infra/envs/live/mutate.sh bash data/curation/hoek_truly_classics_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/hoek_truly_classics.sql
