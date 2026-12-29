#!/bin/bash
# Live: turn on the four classic brokers put in paused by migration 95 (Sandeman, Brooklin, Artisan, Concordia), first run now,
# then weekly like the others (BJ Dec 29 2026: "1 and 2 now"). Run only as: infra/envs/live/mutate.sh bash data/curation/brokers_on_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -c "
UPDATE ref.scrape_schedule SET paused = false, run_now = true, next_run = now(), changed_by = 'curator:bj', changed_at = now()
 WHERE scraper IN ('broker-sandeman', 'broker-brooklin', 'broker-artisan', 'broker-concordia') AND paused;
SELECT scraper, paused, run_now, every_days FROM ref.scrape_schedule WHERE scraper LIKE 'broker-%' ORDER BY 1;"
