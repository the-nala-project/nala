# NALA: compact context (read this first, then SAVEPOINT.md for detail)
Written Dec 9 2026 23:55 EST from SAVEPOINT.md (0ba9c16) + CLAUDE.md. Current state only.

## What it is
yachtpedigree.com: classic yacht hull dossiers ($29, Stripe live). Rust app (code/console: public site, curator console, curators web app),
Postgres on Azure (rg-nala-live), Cloudflare DNS, Resend mail. Owner: BJ (Bernard Lachance).

## >>> RESUME HERE (Dec 10 2026 ~08:00 UTC) <<<
- main on GitHub = next/sell (3f08a69 + this note). Nothing was lost: every Mac push was a fast-forward. next/reports (1 untested commit) left alone.
- BJ CANNOT reach the Mac. Do NOT tell him to go to the Mac; do everything from GitHub + the cloud session.
- GOAL NOW: an ad hoc push (release) done from the cloud session.
- Step in progress: Azure sign-in from the cloud session. BJ is turning off Entra security defaults (do NOT suggest 2-step sign-in).
  Run: az login --use-device-code --allow-no-subscriptions ; give BJ the URL + code; he signs in on his phone.
  Then check: az account show ; az group list -o table (expect rg-nala-live).
- Savepoint 08:10 UTC: az CLI is installed and Azure hosts are reachable from the cloud session. A device sign-in was started
  (code FZRNGMKLX, expires ~08:25 UTC); NOT completed yet. If expired: start a new one with the run_in_background Bash option
  (a plain "&" background dies when the command ends), then give BJ the code in a code block AND the link
  https://login.microsoftonline.com/common/oauth2/deviceauth?otc=<CODE> (he can't copy text from chat otherwise).
- Still to decide (ask BJ once): which branch goes out first (release/ais-history = AIS only, or next/sell = everything),
  and where the after-push backup goes (USB is unreachable; proposal: Azure storage account in rg-nala-live).
- Release scripts are Mac-specific (sed -i '', df -g, /Volumes, .env.live): adapt them for Linux/Key Vault before running.

## Standing rules (CLAUDE.md, mandatory)
1. Every live change: ONLY via infra/envs/live/mutate.sh or a live script; complete backup AFTER (not before, since Dec 9). Done = "BACKUP COMPLETE" seen and reported.
2. No push, image build or live change without BJ's word.
3. Nothing leaves a public page unless BJ saw the list and said yes.
4. Never wipe/reload/refresh/replay data without BJ's exact permission. Releases are POINT=1.
5. Don't raise picture credits/licences: load "Credit pending" and carry on. Never invent a credit.
6. Don't go around the guard hook (.claude/hooks/live_guard.py). Never delete a backup without BJ's yes.

## Update Dec 10 2026 ~07:00 UTC (phone, cloud sessions)
- CLOUD SESSIONS CAN NOW BUILD AND REACH GITHUB (fetch + push to claude/* branches; deleting branches is refused). The "no cargo, no GitHub" limit above is gone for testing.
- cargo test, all green, nothing pushed or live:
  | branch | console | collector |
  | release/ais-history cef66a9 | 19/19 | 27/27 |
  | cleanup/rel-1.0 5b1cf8a | 23/23 | 27/27 |
  | next/sell 4c8918b | 23/23 | 27/27 (first compile ever: clean) |
  So the Mac list's "cargo test" step is done for all three; stage.sh, page checks, sitemap timing and release.sh still at the Mac.
- A session crashed ~06:00 UTC while BJ was in an Azure device login; the task it was for is unknown.
  Azure from a cloud session is BLOCKED by Entra "security defaults" (AADSTS530035) even after BJ signs in.
  Options: turn security defaults off (+ per-user MFA on BJ) or keep Azure work at the Mac. BJ has not decided.
- Cloud environment "nala" (personal) exists: allows management.azure.com, graph.microsoft.com, kv-nala-prod-csn8 and
  kv-nala-dev-csn8 vaults; its setup script installs Azure CLI. Sessions started by a crash land on Default (no Azure).
- Stale branches from those sessions: claude/great-dijkstra-7yxmxj (SESSION_SAVEPOINT.md built on old main, superseded
  by this file) and claude/kind-ritchie-2vp9iy (reset to main, empty). Both can be deleted on GitHub.
- The Stripe "test mode on rg-nala-prod" thread (stripe_test_setup.sh on main) is OLD: Stripe is live on rg-nala-live.

## Live now
a07e309 (Dec 3, Release 1: shorter class pages). 88 migrations, 11,356 hulls, 601 designs. Migration 89 (Little Harbor 58) HELD in db/held.

## Branches (all local, nothing pushed since a07e309)
- next/sell (checked out, 0ba9c16): buy box + price on boat pages, dossier titles/canonical, sitemap of sellable boats (~11k), /sample = SKIMMER 1966 Bermuda 40. NOT compiled (reviewed by reading only).
- release/ais-history (cef66a9) = NEXT PUSH, AIS only: migration 90, scrape.sh, ais_positions.py (history back to 2015, ~20 runs/day catch-up then daily).
- cleanup/rel-1.0: A-to-Z ordering of every public list (59364d2) + Dec 3-4 staged items (Ron Holland, Nautor link, designers by surname, B40 Association link) + the AIS change.
- next/reports: old, untested.

## At the Mac, in order, each on BJ's word
1. git checkout release/ais-history; cargo test -p console; infra/envs/live/stage.sh; one AIS run on staging; then POINT=1 infra/envs/live/release.sh. Savepoint after; git checkout cleanup/rel-1.0.
2. A-to-Z release from cleanup/rel-1.0: cargo test, stage.sh, check :8099 home, /sail, a class page, /builders, /designers; then release.
3. next/sell: cargo test -p console, stage.sh, time the sitemap; then release.
Needs the USB drive /Volumes/yachtpedigree (build target + backups).

## Waiting on BJ
- Live AIS source (NOAA posts months late; aisstream.io closes Dec 31 2026; AISHub needs your own receiver; VesselFinder too costly).
- Designers by surname or first name. Actaea article links: paid only or free. Split Hallberg-Rassy groups by year on live?
- Release migration 89 (Little Harbor 58). The 7 home-page cards that dropped. "Hulls on file"/"Known survivors" wording draft owed.
- Traffic ideas: honest people count, why /signin is hammered, robots.txt for Ahrefs/Semrush/AI scrapers, hull pages in Google, sample on /pricing.
- Add github.com to the network allowlist so Claude can fetch/push (takes effect in a NEW chat only).

## Facts worth having
- Sales: Brad Rodgers and Captain Q (Boat Fools) both passed Dec 9. No more broker pitches for now.
- Traffic (30 days): ~1,000 real human visits/month, mostly bots; 2 sign-ins, 0 purchases.
- Azure Dec to date $82.45 (demo now deleted); left: rg-nala-live, rg-nala-prod, rg-nala-tfstate. Budget $200/mo.
- Backups: /Volumes/yachtpedigree/nala-backups, second copy ~/nala-backups.
- Uncommitted on purpose: infra/envs/prod edits, rule-change edits, business/ drafts, infra/envs/demo (holds tfstate: NEVER commit).
- tools/site_policy_check.py fixed Dec 9 23:15 (committed 0ba9c16).

## Limits of a cloud/phone session
No cargo, no GitHub (proxy 403), file deletion off by default. Builds, pushes and releases happen at the Mac.

## GitHub sandbox (Dec 9 23:58, not committed, not pushed)
- .github/workflows/test.yml: cargo build + test on every push (no secrets, nothing live).
- .devcontainer/devcontainer.json: Codespaces with Rust + psql, so you can build from a browser or phone.
- Both only work once the branches are on GitHub. Pushing needs your word plus either the Mac or a chat where Claude can reach github.com.
- Building in Claude's cloud workspace failed: no network, and ~30 Linux-only crates (core_detect, zerocopy-derive, etcetera...) aren't in the Mac's cache.
  Fix: allow package registries + github.com in Claude's network settings, then start a new chat.
- Temp files: ~/nala-backups/claude_build_tmp (49 MB, code + crate cache copies). Safe to delete.
