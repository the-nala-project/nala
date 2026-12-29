#!/bin/bash
# Load 11 (only after BJ has seen the list and said yes): Morris boats in their right classes, 29 Justines and 3 Morris 42s added.
#   infra/envs/live/mutate.sh bash data/curation/morris_classes_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/morris_classes.sql
