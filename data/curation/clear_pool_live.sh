#!/bin/bash
# Live: free the web app's database connections when every page says "pool timed out" (BJ Dec 30 2026 21:02: "clear it and retry").
# Stops long-running READS only (other people's sessions running over 60 s); changes no data. Run only as:
#   infra/envs/live/mutate.sh bash data/curation/clear_pool_live.sh
cd "$(dirname "$0")/../.." || exit 1
. infra/envs/live/lib.sh
guarded || die "run this through infra/envs/live/mutate.sh"
Q() { psql "$(admin_url nala)" -X -P pager=off -c "$1"; }
LONG="state <> 'idle' AND pid <> pg_backend_pid() AND datname = 'nala' AND now() - query_start > interval '60 seconds' AND query ~* '^\s*(select|with)'"
echo "== before"; Q "SELECT pid, usename, state, now() - query_start AS running, left(regexp_replace(query, '\s+', ' ', 'g'), 80) AS query FROM pg_stat_activity WHERE datname = 'nala' AND pid <> pg_backend_pid() ORDER BY query_start"
echo "== asking long reads to stop"; Q "SELECT pid, pg_cancel_backend(pid) FROM pg_stat_activity WHERE $LONG"
sleep 15
echo "== any that did not stop are closed"; Q "SELECT pid, pg_terminate_backend(pid) FROM pg_stat_activity WHERE $LONG"
sleep 5
echo "== after"; Q "SELECT usename, state, count(*) FROM pg_stat_activity WHERE datname = 'nala' GROUP BY 1, 2 ORDER BY 1, 2"
for i in $(seq 1 12); do
  c=$(curl -s -o /dev/null -m 30 -w '%{http_code}' https://yachtpedigree.com/designers); echo "/designers answers $c"
  [ "$c" = 200 ] && exit 0; sleep 10; done
die "the site still does not answer /designers"
