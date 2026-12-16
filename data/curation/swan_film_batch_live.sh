#!/bin/bash
# Live: BJ's Swan batch: AVISTA, four more Swan 411s, PHACO, LUCKY STAR, and their films. Run only as: infra/envs/live/mutate.sh bash data/curation/swan_film_batch_live.sh
# File names written out in full so the backup check can read each one.
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/swan_411_avista.sql || die "AVISTA did not load"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/swan_film_batch.sql || die "the Swan films did not load"
psql "$(admin_url nala)" -X -P pager=off -f data/curation/lucky_star.sql || die "LUCKY STAR did not load"
