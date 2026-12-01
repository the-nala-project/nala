# Nala Project savepoint

Current state only; history goes in DECISIONS.md. Loaded at session start by `~/certification_path/.claude/hooks/nala_savepoint.sh`.

> **FIRST THING NEXT SESSION (BJ asked, Nov 30 16:18):** remind BJ to run `infra/envs/live/release.sh` at the Mac if he
> hasn't, and ask him for updates (release output, anything he did since). Then the loose ends under "Open".

## LIVE STATE — 2026-11-30 evening (data-load / release session)
**Live:** https://yachtpedigree.com + www on **rg-nala-live** (infra/envs/live: up.sh, deploy_app.sh, flashback.sh, stage.sh,
stripe_go_live.sh). DB psql-nala-live-20da7d (password auth, prevent_destroy), 41 migrations, 2,388 hulls / 225 designs.
App image 5f7d0a1. **Stripe LIVE** ($29 dossier; no real purchase tested yet). Old rg-nala-prod: DBs stopped, jump host deallocated,
web app/job/env deleted — delete the group only on BJ's word. Dev DB stopped (auto-restarts after 7 days).
**Backup:** ~/nala-backups/flashback_2026-11-30_1337 (verified restore) + git tag; Azure PITR 35 d.

**Release 2.3 (staged Nov 30 late night, tag rel-2.3 local, NOT pushed until BJ says):** (1) Sail / Power: landing has both
sections (top 24 each), /sail and /power list every class (power = accepted vessel_type 'power'), header nav Sail · Power, wording
"sailing and power yachts" (legal terms text NOT changed). (2) Readable class addresses /class/hinckley-bermuda-40 (old id links
still work; sitemap uses them). (3) Catalog: brokers' LOA (median of broker_claimed loa_ft, n) beside the registered length, red when
3+ ft apart. (2b) "Why two lengths?" click-open note (USCG documentation: 5 net tons = volume; registered length between LWL and LOA)
on catalog rows, class LOA row and dossiers, which now show the Coast Guard registered length. (4) Member photo uploads
/class/<id>/photo (JPEG/PNG/WebP <= 8 MB, consent, 5/day) -> PROPOSED in bronze.image; BJ approves on the Images tab; app_grants.sql
gives nala_web INSERT on bronze.image + image_file. (5) Sign-in email (mail.rs, Resend or Postmark): set NALA_EMAIL_PROVIDER,
NALA_EMAIL_KEY, NALA_EMAIL_FROM in .env.live, then up.sh (Terraform passes them); unset = sign-in stays closed.

**Release 2.2 (shipped Nov 30 ~21:47, tag rel-2.2):** Builders + Designers directories (public /builders, /designers;
class pages link designers and show "Builder today" + "Molds and plans"; dossiers too), curator References tab (accept/reject in
bulk), infra/envs/live/load_refs.sh (data/builders.csv, data/reference/designers.csv + designer_designs.csv, data/builder_lineage.csv
-> PROPOSED facts; re-runs add only what is new). No migration. On nala_stage everything was accepted as a test.
After the release: `LIVE=1 infra/envs/live/load_refs.sh`, then BJ accepts on the References tab (reference:draft rows are Claude's
memory: check). Robots: Stephens Waring + Fontaine block bots (manual only); Hinckley Club model pages redirect (list page fine).

**Release 2.1 (point, Nov 30 late, tag rel-2.1):** migration 45 (pictures stored in the DB, header + gallery on class and
report pages), infra/envs/live/add_images.sh (BJ's rule: a file with "line" in its name is the class header; credits.csv per
folder; uncredited pictures left out), POINT=1 release mode (no data steps), curation export now reads LIVE. Bermuda 40 pictures
wait on BJ's credits.csv, then `LIVE=1 infra/envs/live/add_images.sh Bermuda_40_picts "Hinckley Bermuda 40"`.
BJ to curate: Hinckley 32 (8) / 34 (5) mix pre-1959 wood and possible B-40s; duplicate designs (Hinckley B-40, Bermuda 40 Mk Ii/MKII/
MKIII, Sou'wester 50 x2, Hinckley 28/29 and 48/49 pairs).

**Release 2 SHIPPED Nov 30 ~19:40 ET** (commit 7a71287): migrations 42-44, journal (sign-in off until email), power boats, CMAF,
weekly scrape job (job-scrape-nala-live, Mon 06:00 UTC). Then power_catalog_and_fleet.sh: 160 power groups named (A), Burger
yachts kept / work boats skipped, default styles, fleet run: live now 10,056 hulls / 382 designs — the 7,668 new ones are PROPOSED.
**Pending BJ's OK:** `SELECT * FROM core.auto_review_r1_r3('rule:release2-power-v1')` (R1-R3 only, NEVER R4 here) — preview: 46,303
registry facts + 14,454 one-candidate design links accepted, 11 held; makes power classes public. Then BJ hand-curates Sabre.

**Release 2 — frozen Nov 30 evening, committed, NOT pushed** (branch cleanup/rel-1.0): final terms · nav · class journal (mig 42) ·
power boats (mig 43-44: engines + Engines table, care signals, 8 power styles with center consoles 40 ft+, Alerion/Spirit from 29 ft,
Hunt + Dykstra designers, power-only builders, type-aware fleet with catalog-split year windows) · CMAF + Southpaw sources ·
weekly scrape job (scrape.tf, collector image, nala_loader) · catalog: "power + name" makes a power design; newer-model naming hint ·
replay.json: B decisions (Hinckley Picnic Boat / Talaria 39-40-44-55, Sou'wester 52/70, Sabre 42 Salon Express, 38 Express).
**Staging:** nala_stage (44 migrations + B applied + fleet run); `infra/envs/live/stage.sh` → site :8099, console :3099.

**BJ said PUSH (Nov 30 16:16 ET, from his phone):** couldn't run remotely (no GitHub/Azure access from Claude; Terminal is click-only
for computer use). One command at the Mac does all 8 steps: `infra/envs/live/release.sh` (log ~/nala-backups/release_<time>.log).
up.sh now refuses any Terraform plan that destroys/replaces something (ALLOW_DESTROY=1 to override). release.sh/up.sh edits uncommitted.
**Release steps (when BJ says push):** 1 git push · 2 images workflow (nala-web, nala-collector) · 3 flashback.sh · 4 terraform plan:
0 destroy · 5 up.sh (migrations 42-44, nala_loader, scrape container + 10-day rule) · 6 on live: uscg load --replace, uscg match,
catalog, replay import, gear, engines — **NOT uscg/canada fleet** until BJ decides the C groups (Sabre 36/39/40/41/43/45/47/48 mix
sail and power; Burger groups) · 7 deploy_app.sh <sha> · 8 collector_image in tfvars → apply (creates the weekly job).
After release: BJ names the A groups (power builders) in the live console.
**Report foundations (branch next/reports, commit cd8f0e5, worktree worktrees/next-reports; NOT built or tested; rustfmt parses):**
migration 46 (dated 20261201 so it never collides with 45 on next/images): listing sightings (+ backfill), class_hull, listing_history,
frozen State of the Fleet editions + Class Market periods with live previews and curator-only publish functions, hidden product
class_market_report; collector records a sighting per listing per load; public /fleet, /fleet/<year>, /market, /market/<class>,
Survivors + On the market blocks on Class Profiles, nav + sitemap; console Reports tab with Publish buttons. Decision 78 (Nala alone).
To test AFTER Release 2 ships: `git checkout next/reports && REFRESH=1 infra/envs/live/stage.sh` (builds, applies 46 on nala_stage),
check :8099/fleet, /market, a class page, console :3099/reports (preview tables). First real edition: 2026, published Jan 2027.
**Next release — TOP PRIORITY (BJ Nov 30): separate sailboats from power boats on the public site** (own sections/pages for
Sail and Power; home page currently mixes them, power on top, and lists only 200 of 382 classes; landing wording is sail-only).
Also: readable class URLs (/class/hinckley-bermuda-40). Catalog rows should show the broker-listed LOA of their boats next to the
registered (tonnage) length (BJ: broker length over Coast Guard length; overhang classics register ~20% short). DONE Nov 30: "Hinckley 33"
bucket = Bermuda 40s: 31 hulls moved to Hinckley Bermuda 40 (now 116), group split at 1959 (1959+ = B-40). Check Hinckley 32/34 likewise.
**Curation now lives on LIVE** (dev DB gone): `db/curation/replay.sh export` still points at dev — switch it to live
(admin_url nala) and re-export after curation sessions (tonight: B, A, Burger, Hinckley 33; BJ's Sabre fixes next).
**AUTO-REVIEW on live = core.auto_review_r1_r3 only** (never R4 / core.auto_review: it merges neighbouring designs).
**Next release (branch next/images):** photos in the database (mig 45, header + gallery, add_images.sh), member photo uploads.

**Open:** email service for journal sign-in (DNS by BJ) · Southpaw blocks our bot (RED_MANUAL: ask them, or IYBA feed) ·
Crusader not schedulable (no listing sitemap) · more donation programs (Maine Maritime in policy list) + outreach list ·
`tools/site_policy_check.py` ignores args and rewrites data/site_policy.csv (restored once; fix the tool) · photos: BJ to pick replacements.

## Dev / product backlog (reviewed 2026-11-30; BACKLOG.md is stale)
- Before live money: dossier must not be lost (email link or sign-in) · lawyer review of /legal drafts · LLC, Stripe live, Stripe name "BERNARD"→Nala · rate limits · hide error text on public 500s.
- Ops: monitoring/alerts on /healthz · prod refresh jobs (USCG monthly, brokers).
- Product: member sign-in (Entra External ID) → 3-pack, Owner membership, Tracking (until then only dossier_1 is sold: PLATFORM_REVIEW gap 4).
- Data: Spirit (Tier 1, all sizes) + Tier 2 (Hallberg-Rassy, Baltic, Rustler, Leonardo) migration. Curation now has no dev DB: curate in prod via tunnel console, re-export replay after each session.
- Specs to write: cost of ownership, Concierge, shortlist/compare, Class Profile scarcity, Buyer's Guide wizard.
- Stripe sandbox "Linkedin" (.env.stripe); dev prices in db/dev/stripe_sandbox_prices.sql.

## Rust tutor thread
- Uncommitted: `code/exercises/owner_job_report.html`. Lesson / next step: (thread to fill in).
