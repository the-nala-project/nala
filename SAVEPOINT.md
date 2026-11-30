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
_Updated 2026-11-29 23:35 ET, after the outage fix (see next section)._

- LIVE again since 2026-11-29 23:34 ET: https://yachtpedigree.com/healthz -> 200. Serving revision ca-web-nala-prod--0000003, image ghcr.io/the-nala-project/nala-web:27bc866 (BJ's choice: it has the functionality he needs). --0000004 runs the same image. Revision mode was switched to Multiple by hand; traffic 100% on --0000003.
- Prod DB: all 41 migrations installed (last: 20261127000041 replay hull registry key), none pending. Data after the recreate: not yet confirmed (see open item 2 below).
- TERRAFORM IS OUT OF SYNC with what's running: terraform.tfvars web_image is still the old sha, and the code says revision_mode = "Single". Before any apply: set web_image (and backup_image if needed) to 27bc866, decide the revision mode, then plan and read it. Otherwise an apply can roll back to a crash-looping image or switch traffic.
- App signs in to PostgreSQL as its managed identity id-web-nala-prod (read data, write member.*); backup job id-backup-nala-prod (pg_read_all_data), weekly Sundays 09:00 UTC to blob pgdump/.
- To deploy a new version: run the GitHub "images" workflow, set web_image (and backup_image) to the new sha in infra/envs/prod/terraform.tfvars, plan, apply.
- Jump host: infra/envs/prod/jump.sh up/down (currently UP, 104.43.138.106); with_prod_db.sh <cmd> (NALA_TUNNEL_PORT=6544 if another tunnel holds 6543). with_prod_db.sh's pgpass line now matches any database, so psql against the postgres db works too.
- Next (BJ's OK): Stripe test keys into Key Vault + prod webhook https://yachtpedigree.com/stripe/webhook (stripe_secrets_enabled is already true in tfvars, so the secrets must exist or new revisions fail); then locks_enabled = true. pg_cron extension not created by any migration.

## Prod outage 2026-11-29: RESOLVED 23:34 ET
_Scope mandate from BJ: connectivity first, do NOT tighten security (the jump-host SSH rule stays open to "*" in network.tf for now)._

- Symptom: every revision of ca-web-nala-prod crash-looped (exit 1, probes failing), including the Nov 27 image. Console log: `password authentication failed for user "id-web-nala-prod"`.
- Root cause: the Postgres DB was recreated. Role id-web-nala-prod still existed (rolcanlogin = t) but had lost its pgaadauth security label, so it was a plain role and Postgres rejected the identity's Entra token. The identity itself is unchanged: principalId 59872a00-03c8-416a-8ac6-2dd1e8245a62, clientId d54bfcf0-0e01-4559-a1fb-89fe35e9a687.
- Fix applied, in this order: `sqlx migrate info` (41 installed); reran sql/02_web_grants_nala_db.sql (nala db); in the postgres db `SECURITY LABEL FOR "pgaadauth" ON ROLE "id-web-nala-prod" IS 'aadauth,oid=59872a00-03c8-416a-8ac6-2dd1e8245a62,type=service'` (pgaadauth_list_principals now shows it as service); restarted --0000003; /healthz 200.
- STILL OPEN, in order:
  1. id-backup-nala-prod probably lost its label too, so the Sunday 09:00 UTC pg_dump would fail. Get `az identity show -g rg-nala-prod -n id-backup-nala-prod --query principalId -o tsv`, then the same SECURITY LABEL command (postgres db) with that oid.
  2. Confirm prod still has its data: `with_prod_db.sh sh -c 'psql "$DATABASE_URL" -c "SELECT schemaname, relname, n_live_tup FROM pg_stat_user_tables ORDER BY n_live_tup DESC LIMIT 8;"'` and look at the homepage (Nov 27 load: 2,362 hulls, 225 designs). If it's empty: db/REBUILD.md.
  3. Bring Terraform in sync (see the Production thread section).
  4. Uncommitted, not yet built (check `git status`): code/console/src/main.rs (pool 16 -> 5 with NALA_DB_POOL override, connect_lazy + 10 s acquire_timeout so /healthz comes up even without the DB, startup log "database connected" / "database NOT reachable…", clearer token error); infra/envs/prod/with_prod_db.sh (pgpass fix, chmod +x); infra/envs/prod/sql/diagnose_web_login.sql. Run `cargo build -p console` on the Mac (cargo isn't in Claude's shell), then commit.
  4b. NEXT RELEASE (written 2026-11-29 late, NOT built or committed; rustfmt parses, not type-checked): new code/console/src/site.rs + routes in main.rs, nav/footer/meta in public.rs, stripe::public_url pub(crate).
      /pricing (Class Profiles free; Hull Dossier 1-boat with its live Stripe price; 3-pack, Owner, Tracking listed as "with member sign-in");
      /legal/terms|privacy|refunds|disclaimer|credits|corrections (DRAFTS with a "pending legal review" notice; PLATFORM_REVIEW gap 1);
      /robots.txt + /sitemap.xml (gap 8); footer links on every public page.
      Public /buy now only sells site::PUBLIC_PRODUCTS (dossier_1) and only with a hull (gap 4); public visitors no longer see the developer "not connected" stub.
      Ship: cargo build -p console && cargo test -p console; run locally with --public; commit; GitHub "images" workflow; web_image = new sha in tfvars; plan; apply.
  4c. Stripe TEST mode on prod (no new image needed): infra/envs/prod/stripe_test_setup.sh; set dossier_1 stripe_price_id = price_1UgFbwEVQMCnjUgC7DMFpBW1 on prod (other products stay unpriced, gap 4); terraform plan (web_image already set to 27bc866 in tfvars) -> check image unchanged, revision mode back to Single, Stripe secrets added -> apply; test with card 4242 4242 4242 4242.
  5. So this can't happen again: sql/01 should apply the SECURITY LABEL even when the role already exists (idempotent), for both identities.
  6. `jump.sh down` when finished tonight.
