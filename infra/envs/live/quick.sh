#!/bin/bash
# Quick release (BJ Dec 15 2026): one small change to the site's pages or code. About 10 minutes.
#   infra/envs/live/quick.sh [/page ...]      the pages the change touches, e.g. /power /class/back-cove-37
# Tests, compares the main pages and the named ones with live (stops if anything would drop), builds, swaps the web app, compares again.
# Only the web app changes. Only that is backed up: the code (git bundle) and the version that was live; the full backup is for major
# releases (release.sh). Anything touching the database, the scraper or Azure is refused here: that is a major release.
set -euo pipefail
. "$(dirname "$0")/lib.sh"
mutate_guard "$@"   # kind "small" in mutate.sh: no full backup
cd "$ROOT"
for p in "$@"; do [[ "$p" == /* ]] || die "pages start with /: $p"; done
WAS=$(sed -nE 's/^web_image *= *"(.*)"/\1/p' "$HERE/terraform.tfvars"); OLD=${WAS##*:}
BR=$(git rev-parse --abbrev-ref HEAD); SHA=$(git rev-parse HEAD)
git cat-file -e "$OLD^{commit}" 2>/dev/null || die "the version on live ($OLD) is not in this folder's history"
[ -z "$(git status --porcelain --untracked-files=no -- code db infra/docker .github)" ] || die "uncommitted changes in code or db: commit them first"
BIG=$(git diff --name-only "$OLD" "$SHA" -- code db infra/docker .github 'infra/envs/live/*.tf' | grep -v '^code/console/' || true)
[ -z "$BIG" ] || die "this is a major release (release.sh), it changes more than the pages:
$BIG"
[ "$OLD" != "$SHA" ] || die "this version is already live"
gh auth status >/dev/null 2>&1 || die "GitHub CLI not signed in: run 'gh auth login' once"
T0=$SECONDS; W="$BK/quick_$(date +%Y-%m-%d_%H%M)"; mkdir -p "$W"
say "quick release $SHA (live now: $OLD)"; git diff --stat "$OLD" "$SHA" -- code/console | tail -5

say "1 tests"; (cd code && cargo test -q -p console)
say "2 main pages and the named ones, new against live"
# the heavy database pages (/voyages, /fleet, /finder) are not read unless named: the check reading them jammed live twice (Dec 29-30 2026)
export QUICK_SKIP_HEAVY=1
python3 -I tools/page_snap.py main "$W/pages.json" "$@"
touch "$W/approved"; PAGES_JSON="$W/pages.json" KEEP_LIVE="$W/before.json" APPROVED_SAVE="$W/approved" "$HERE/page_check.sh"
say "3 back up what changes: the code, and the version on live now"
git bundle create -q "$W/code.bundle" HEAD && git bundle verify -q "$W/code.bundle"; echo "$WAS" > "$W/was_live"; echo "$W"
say "4 push and build"
git push origin "$BR"
gh workflow run images --ref "$BR"; sleep 15
RUN=$(gh run list --workflow images --branch "$BR" --limit 1 --json databaseId -q '.[0].databaseId')
gh run watch "$RUN" --exit-status >/dev/null || die "image build failed, live not touched: gh run view $RUN --log-failed"
[ "$(gh run view "$RUN" --json headSha -q .headSha)" = "$SHA" ] || die "image build $RUN is not for $SHA, live not touched"
say "5 deploy"; "$HERE/deploy_app.sh" "$SHA"
if az containerapp show -n ca-curators-nala-live -g "$(out resource_group)" -o none 2>/dev/null; then
  az containerapp update -n ca-curators-nala-live -g "$(out resource_group)" --image "ghcr.io/the-nala-project/nala-web:$SHA" -o none; fi
say "6 the same pages on live, against before"
# the old copies go on answering for a short while after the swap: wait until they are gone, or the old pages are read (Dec 15 2026)
for i in $(seq 1 30); do
  LEFT=$(az containerapp revision list -n ca-web-nala-live -g "$(out resource_group)" --query "[?properties.active && properties.template.containers[0].image!='ghcr.io/the-nala-project/nala-web:$SHA'] | length(@)" -o tsv)
  [ "$LEFT" != 0 ] || break; [ "$i" != 30 ] || die "the old version is still answering after 5 minutes; the new pages were not checked"; sleep 10; done
BACK="To put the old version back: infra/envs/live/mutate.sh infra/envs/live/deploy_app.sh $OLD"
# the new version answers its heavy pages slowly the first time (Dec 29-30 2026: /voyages timed out here after almost every deploy,
# though the deploy was fine): ask for them once, up to 5 minutes each, then read; one more try if the reading fails
for p in "$@"; do case "$p" in /voyages|/fleet|/finder) curl -s -o /dev/null -m 300 "https://yachtpedigree.com$p" || echo "warm-up of $p did not finish";; esac; done
python3 -I tools/page_snap.py snap https://yachtpedigree.com "$W/after.json" "$W/pages.json" \
  || { echo "reading live failed once; trying again in 30 s"; sleep 30; python3 -I tools/page_snap.py snap https://yachtpedigree.com "$W/after.json" "$W/pages.json"; } \
  || die "live could not be read after the deploy (the deploy itself is done). $BACK"
python3 -I tools/page_snap.py diff "$W/before.json" "$W/after.json" > "$W/lost" && RC=0 || RC=$?
[ $RC -le 1 ] || die "the pages could not be compared. $BACK"
LOST=$(LC_ALL=C comm -23 <(LC_ALL=C sort -u "$W/lost") <(cat "${APPROVED_DROPS:-/dev/null}" "$W/approved" | LC_ALL=C sort -u))
[ -z "$LOST" ] || die "GONE FROM PUBLIC PAGES:
$LOST
$BACK"
say "QUICK RELEASE DONE $SHA in $(( (SECONDS - T0) / 60 )) min. Nothing lost on the pages compared (the others were not read)."
