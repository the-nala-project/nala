#!/bin/bash
# Live: DREAM SEAKER 2
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/bristol_41_1_dream_seaker_2.sql || die "DREAM SEAKER 2"
