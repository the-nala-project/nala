#!/bin/bash
# Site traffic report from LIVE, read-only (the live database opens read-only outside mutate.sh). Changes nothing.
#   tools/traffic_report.sh [days]     (default 30)
# "Real people" = browser visits to real pages: drops /signin hammering, WordPress/.env/.git probes and 404s.
set -euo pipefail
. "$(dirname "$0")/../infra/envs/live/lib.sh"
D=${1:-30}
DB=$(admin_url nala)
q() { psql "$DB" -X -q -P pager=off -v ON_ERROR_STOP=1 -c "$1"; }
JUNK="(path LIKE '/signin%' OR path ~* '(wp-|wordpress|xmlrpc|\\.env|\\.git|\\.php|wlwmanifest|/cgi-bin|/admin)' OR status >= 400)"

echo "== Site traffic, last $D days (counting began Dec 1 2026), Eastern time"
q "SELECT count(*) FILTER (WHERE visitor='person')                    AS browser_views_all,
          count(*) FILTER (WHERE visitor='person' AND NOT $JUNK)      AS real_page_views,
          count(*) FILTER (WHERE visitor='crawler')                   AS crawler_views,
          count(*) FILTER (WHERE visitor='person' AND NOT $JUNK AND referrer ILIKE '%google%') AS from_google,
          (SELECT count(*) FROM member.signin_link WHERE used_at > now() - interval '$D days') AS sign_ins,
          (SELECT count(*) FROM member.purchase   WHERE paid_at > now() - interval '$D days') AS purchases
     FROM member.page_view WHERE at > now() - interval '$D days'"

echo "== Real page views by day (people), with crawlers for comparison"
q "SELECT (at AT TIME ZONE 'America/New_York')::date AS day,
          count(*) FILTER (WHERE visitor='person' AND NOT $JUNK) AS real_people,
          count(*) FILTER (WHERE visitor='person' AND $JUNK)     AS junk_browser,
          count(*) FILTER (WHERE visitor='crawler')              AS crawlers
     FROM member.page_view WHERE at > now() - interval '$D days' GROUP BY 1 ORDER BY 1 DESC"

echo "== Most-read real pages (people)"
q "SELECT path, count(*) AS views FROM member.page_view
    WHERE visitor='person' AND NOT $JUNK AND at > now() - interval '$D days' GROUP BY 1 ORDER BY 2 DESC LIMIT 30"

echo "== Where people came from (other sites)"
q "SELECT referrer, count(*) AS views FROM member.page_view
    WHERE visitor='person' AND referrer IS NOT NULL AND NOT $JUNK AND at > now() - interval '$D days' GROUP BY 1 ORDER BY 2 DESC LIMIT 20"

echo "== Phones vs computers (real people)"
q "SELECT CASE WHEN mobile THEN 'phone' ELSE 'computer' END AS device, agent AS browser, count(*) AS views FROM member.page_view
    WHERE visitor='person' AND NOT $JUNK AND at > now() - interval '$D days' GROUP BY 1,2 ORDER BY 3 DESC"

echo "== Crawlers"
q "SELECT agent, count(*) AS views FROM member.page_view
    WHERE visitor='crawler' AND at > now() - interval '$D days' GROUP BY 1 ORDER BY 2 DESC LIMIT 15"

echo "== Junk hits counted as browsers (bots posing as people)"
q "SELECT CASE WHEN path LIKE '/signin%' THEN '/signin*' WHEN status >= 400 THEN 'not found / error (' || status || ')' ELSE 'probe: ' || left(path,40) END AS what,
          count(*) AS hits FROM member.page_view
    WHERE visitor='person' AND $JUNK AND at > now() - interval '$D days' GROUP BY 1 ORDER BY 2 DESC LIMIT 15"
