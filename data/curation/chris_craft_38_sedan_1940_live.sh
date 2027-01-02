#!/bin/bash
# Live: Chris-Craft 38 Sedan 1940
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -f data/curation/chris_craft_38_sedan_1940.sql || die "Chris-Craft 38 Sedan 1940"
