#!/bin/bash
# Live: the standing auto-review rules (migration 29, decision 60) on the boats the Dec 29 registry fleet proposed: registry facts and
# one-model links are accepted, logged as rule:initial-load-v1; boats with two candidate models stay for BJ. Same as the console's
# Coast Guard page "Apply" button. Run only as: BEFORE=1 infra/envs/live/mutate.sh bash data/curation/auto_review_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
psql "$(admin_url nala)" -X -P pager=off -v ON_ERROR_STOP=1 -c "SELECT * FROM core.auto_review('rule:initial-load-v1');" \
  -c "SELECT (SELECT count(*) FROM core.relationship WHERE status IN ('proposed','disputed') AND recorded_to IS NULL) AS links_left_for_bj;"
