#!/bin/bash
# Live: Shannon boats to the classes their hull numbers give (BJ saw the list and said yes, Dec 15 2026).
# Run only through infra/envs/live/mutate.sh, with BEFORE=1 (complete backup first).
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/shannon_classes.sql
