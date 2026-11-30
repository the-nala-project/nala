# Nala Project savepoint

Current state only; history goes in DECISIONS.md. Loaded at session start by `~/certification_path/.claude/hooks/nala_savepoint.sh`.

## LIVE STATE — 2026-11-30 evening (data-load / release session)
**Live:** https://yachtpedigree.com + www on **rg-nala-live** (infra/envs/live: up.sh, deploy_app.sh, flashback.sh, stage.sh,
stripe_go_live.sh). DB psql-nala-live-20da7d (password auth, prevent_destroy), 41 migrations, 2,388 hulls / 225 designs.
App image 5f7d0a1. **Stripe LIVE** ($29 dossier; no real purchase tested yet). Old rg-nala-prod: DBs stopped, jump host deallocated,
web app/job/env deleted — delete the group only on BJ's word. Dev DB stopped (auto-restarts after 7 days).
**Backup:** ~/nala-backups/flashback_2026-11-30_1337 (verified restore) + git tag; Azure PITR 35 d.

**Release 2 — frozen Nov 30 evening, committed, NOT pushed** (branch cleanup/rel-1.0): final terms · nav · class journal (mig 42) ·
power boats (mig 43-44: engines + Engines table, care signals, 8 power styles with center consoles 40 ft+, Alerion/Spirit from 29 ft,
Hunt + Dykstra designers, power-only builders, type-aware fleet with catalog-split year windows) · CMAF + Southpaw sources ·
weekly scrape job (scrape.tf, collector image, nala_loader) · catalog: "power + name" makes a power design; newer-model naming hint ·
replay.json: B decisions (Hinckley Picnic Boat / Talaria 39-40-44-55, Sou'wester 52/70, Sabre 42 Salon Express, 38 Express).
**Staging:** nala_stage (44 migrations + B applied + fleet run); `infra/envs/live/stage.sh` → site :8099, console :3099.

**Release steps (when BJ says push):** 1 git push · 2 images workflow (nala-web, nala-collector) · 3 flashback.sh · 4 terraform plan:
0 destroy · 5 up.sh (migrations 42-44, nala_loader, scrape container + 10-day rule) · 6 on live: uscg load --replace, uscg match,
catalog, replay import, gear, engines — **NOT uscg/canada fleet** until BJ decides the C groups (Sabre 36/39/40/41/43/45/47/48 mix
sail and power; Burger groups) · 7 deploy_app.sh <sha> · 8 collector_image in tfvars → apply (creates the weekly job).
After release: BJ names the A groups (power builders) in the live console.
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
