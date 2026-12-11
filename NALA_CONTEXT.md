# NALA: compact context (read this first, then SAVEPOINT.md for detail)
Rewritten Dec 11 2026 at the Mac. Current state only.

## What it is
yachtpedigree.com: classic yacht hull dossiers ($29, Stripe live). Rust app (code/console: public site, curator console, curators web app),
Postgres on Azure (rg-nala-live), Cloudflare DNS, Resend mail. Owner: BJ (Bernard Lachance).

## >>> RESUME HERE (Dec 11 2026) <<<
- DEV IS BACK ON THE MAC ONLY (BJ, Dec 11). No more phone / cloud-session dev. Builds, stage, release, backups all at the Mac.
- The Dec 9-10 phone sessions changed nothing live and lost no code. They added notes, .github/workflows/test.yml
  (cargo build + test on every push, read-only, keep it) and .devcontainer/ (Codespaces; no longer needed).
- main on GitHub was fast-forwarded to next/sell, so main holds UNRELEASED code. What is live = tag live-2026-12-11 (cef66a9, AIS history; previous live-2026-12-03 a07e309).
- Dec 11 15:05: AIS history RELEASED (cef66a9, POINT=1, migration 90). Next: release 2 (A-to-Z, cleanup/rel-1.0), on BJ's word.
- BJ collecting ~30-40 sailboat review videos (mostly Boat Fools) into a YouTube playlist from youtube.com/feed/history; when he sends the link: read metadata only (titles/descriptions, no video download), match to hulls, unsure = pending, load to staging first.

## Standing rules (CLAUDE.md, mandatory)
1. Every live change: ONLY via infra/envs/live/mutate.sh or a live script; complete backup AFTER (not before, since Dec 9). Done = "BACKUP COMPLETE" seen and reported.
2. No push, image build or live change without BJ's word.
3. Nothing leaves a public page unless BJ saw the list and said yes.
4. Never wipe/reload/refresh/replay data without BJ's exact permission. Releases are POINT=1.
5. Don't raise picture credits/licences: load "Credit pending" and carry on. Never invent a credit.
6. Don't go around the guard hook (.claude/hooks/live_guard.py). Never delete a backup without BJ's yes.

## Live now
cef66a9 (Dec 11, AIS history on top of Dec 3 Release 1), tag live-2026-12-11. Migrations through 90, 11,523 hulls, 661 designs.
AIS catch-up: 4,236 NOAA days left at Dec 11 (staging run), ~20 days/run, ~20 runs/day -> ~11 days. NOAA newest day Sep 30 2026.
Migration 89 (Little Harbor 58) HELD in db/held. Azure: only psql-nala-live-20da7d left as a database (demo + old prod servers deleted).

## Releases, in order, at the Mac, each on BJ's word (cargo test already green on all three, GitHub Actions Dec 10)
1. DONE Dec 11: release/ais-history (cef66a9), AIS only: migration 90, scrape.sh, ais_positions.py (history to 2015, ~20 runs/day catch-up then daily).
   infra/envs/live/stage.sh; one AIS run on staging; POINT=1 infra/envs/live/release.sh. Savepoint after.
2. cleanup/rel-1.0: A-to-Z ordering of every public list + Dec 3-4 staged items. stage.sh, check :8099 home, /sail, a class page,
   /builders, /designers; then release.
3. next/sell: buy box + price on boat pages, dossier titles/canonical, sitemap of sellable boats (~11k), /sample = SKIMMER 1966 Bermuda 40.
   stage.sh, time the sitemap; then release.
- next/reports, next/images, next/alpha-order: older side branches, untested.
Needs the SSD /Volumes/yachtpedigree (build target + all backups). Mac internal disk 28 GB free after Dec 11 move; Trash holds 55 GB.

## Dev-env cleanup still open (BJ, in the websites / on his yes)
- Entra security defaults: phone session had BJ turning them off; check they are back ON.
- Key Vault kv-nala-prod-csn8 (rg-nala-prod) open to all networks (set from phone); narrow or delete with old prod.
- claude.ai cloud environment "nala" (Azure + Key Vault access): delete.
- Delete stale GitHub branches claude/great-dijkstra-7yxmxj, claude/kind-ritchie-2vp9iy; ~/nala-backups/claude_build_tmp (72 MB).
- Optional: remove .devcontainer/.

## Waiting on BJ
- Live AIS source after Dec 31 (NOAA posts months late; AISHub needs own receiver; VesselFinder too costly).
- Designers by surname or first name. Actaea article links: paid only or free. Split Hallberg-Rassy groups by year on live?
- Release migration 89 (Little Harbor 58). The 7 home-page cards that dropped. "Hulls on file"/"Known survivors" wording draft owed.
- Traffic ideas: honest people count, why /signin is hammered, robots.txt for Ahrefs/Semrush/AI scrapers, hull pages in Google, sample on /pricing.
- Delete old rg-nala-prod entirely (only on BJ's word).

## Facts worth having
- Sales: Brad Rodgers and Captain Q (Boat Fools) both passed Dec 9. No more broker pitches for now.
- Traffic (30 days): ~1,000 real human visits/month, mostly bots; 2 sign-ins, 0 purchases.
- Azure: rg-nala-live, rg-nala-prod, rg-nala-tfstate left. Budget $200/mo.
- Backups: all on the SSD /Volumes/yachtpedigree/nala-backups (Dec 11: ~/nala-backups moved to .../mac_copy and is now a link to it; SSD must be mounted). No second copy off the SSD.
- Uncommitted on purpose: infra/envs/prod edits, business/ drafts, infra/envs/demo (holds tfstate: NEVER commit).
