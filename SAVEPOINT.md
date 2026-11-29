# Nala Project savepoint

Current state only. Each thread overwrites its own section; history goes in DECISIONS.md.
Loaded automatically at session start by `~/certification_path/.claude/hooks/nala_savepoint.sh`.

## Main build thread (session: "SESSION_HANDOFF continuation")
_Updated 2026-11-27 evening by the build thread._

- Goal today: Nala 1.0 live at yachtpedigree.com ("Pedigreed Yacht Guide, Powered by Nala"). Prod infra + load = session "Nala production environment on Azure" (nala-prod-2).
- Prod status: 48 resources applied; backups 35 d (same region), Sunday 07:00 UTC maintenance, GRS storage + firewall, weekly pg_dump, budget $50; ACR dropped -> public GHCR. All 40 migrations applied on prod (empty). BJ doing the 4 Cloudflare DNS records (A @, CNAME www, TXT asuid, TXT asuid.www; grey cloud). Data load waits on BJ's "go" in the prod session.
- Dev done today: migrations 35 CPI, 36 B-40 designer, 37 Block Island 40, 38 curation replay (core.replay_curation; db/curation/replay.sh export|import; data/curation/replay.json refreshed 2c1e249), 39 fitted features (1,312 feature facts; Class Profile "What owners have fitted"), 40 radar reflector. Migrations 18 & 23 now skip dev-data checks on empty DB (rehearsed all 40 on empty DB; dev checksums updated). Public web mode (console --public). Brand rename. db/REBUILD.md (13 steps incl. 1b rules replay). business/PLATFORM_REVIEW.md, SITE_PREAMBLE.md, MEMBERSHIP.md.
- Stripe: test mode on dev (sandbox "Linkedin", .env.stripe, CLI forwarder, nala-console-stripe :3002). Prod Stripe keys go to Key Vault by BJ later (test first; live after LLC + legal pages).
- Decisions 75 (Spirit Tier 1), 76 (Nala 2.0 classic power, BJ curates Downeasters). ACTAEA = two boats.
- Next (dev): Spirit + Tier 2 builders migration; specs to write: cost of ownership (quoted vs actual, CPI-indexed, upgrade-adjusted value), custom-analysis Concierge, shortlist/compare board, scarcity on Class Profiles, legal page drafts. Re-export replay after any new dev curation.
- Uncommitted: none.
- Prod data load (Nov 27, per db/REBUILD.md 1b-12, third clean load after 2 wipes):

  | Check | Prod | Dev | Why different |
  |---|---|---|---|
  | Broker pages (sources) | 187 | 189 | Curtis Stokes: 2 pages not in bronze_local |
  | USCG / Canada kept | 4,165 / 8,016 | 4,165 / 8,015 | Canada +1 |
  | Hulls (live) | 2,388 | 2,204 | dev's fleet ran before BJ's later catalog decisions; dev dry fleet now offers +181 |
  | Designs live / merged | 225 / 1 | 225 / 16 | 15 stale merges skipped by export (BJ re-created them) |
  | Images / gear facts | 27 / 1,426 | 27 / 1,426 | - |
  | Replay misses | 1,053 facts, 503 links | - | Sabre 34 (excluded) 862; rest small |
  | Members / payments | 0 | 3 | dev Stripe tests only |
- Re-run of 2-9 after a third fleet+match+replay pass (+26 USCG boats, +33 proposed Canada facts): every step adds 0. Done.

## Rust tutor thread (session: "Nala Rust tutor: learn the tech behind Nala")
_Seeded 2026-11-27 from git only. The thread fills this in on its next turn._

- Uncommitted: `code/exercises/owner_job_report.html` (probably the exercise in progress when the power failed).
- Current lesson / exercise: (fill in)
- Next step: (fill in)

## Production thread (session: "nala-prod")
_Updated 2026-11-27 by the production thread._

- LIVE: https://yachtpedigree.com (+www) runs the real public app (console --public, image ghcr.io/the-nala-project/nala-web:3da7973, public GHCR package), data loaded (2,362 hulls, 225 designs). Terraform: infra/envs/prod (README: parts, costs, run order).
- App signs in to PostgreSQL as its managed identity id-web-nala-prod (read data, write member.*); backup job id-backup-nala-prod (pg_read_all_data), weekly Sundays 09:00 UTC to blob pgdump/.
- To deploy a new version: run the GitHub "images" workflow, set web_image (and backup_image) to the new sha in infra/envs/prod/terraform.tfvars, plan, apply.
- Jump host: infra/envs/prod/jump.sh up/down; with_prod_db.sh <cmd> (NALA_TUNNEL_PORT=6544 if another tunnel holds 6543).
- Next (BJ's OK): Stripe test keys into Key Vault + prod webhook https://yachtpedigree.com/stripe/webhook, then stripe_secrets_enabled = true; then locks_enabled = true. pg_cron extension not created by any migration.
