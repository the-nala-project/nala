# Production rebuild runbook (decision 71: prod starts empty; this rebuilds it)

Run from the Mac with `infra/envs/prod/with_prod_db.sh <cmd>` (sets DATABASE_URL through the jump-host tunnel).
Every collector command is a DRY RUN unless `--commit`; run each once dry, check the counts, then with `--commit`.
C = `cargo run -q --release --manifest-path code/Cargo.toml -p collector --`

| # | Step | Command | Dev result to compare |
|---|---|---|---|
| 1 | Schema + reference seeds | `sqlx migrate run --source db/migrations` | 41 migrations; rehearsed on an empty database Nov 27 (18 and 23 skip their dev-data checks when empty) |
| 1b | Rules first (names, builder codes, power list) | `db/curation/replay.sh import`: the loaders need these. Facts/links/catalog report 'missing' at this point, which is expected | rule_tables: mirrored |
| 2 | Broker pages (6 sites) | `C load --dir bronze_local/hinckleybrokerage.com --commit`, then the same for `www.wellingtonyachts.com`, `www.curtisstokes.net`, `knot10.com`, `www.northpointyachtsales.com`, `www.crusaderyachts.com` | see Overview counts |
| 3 | US Coast Guard | `C uscg load --file "bronze_local/uscg/vesdocNov26Rtab.txt" --commit`; `C uscg match --commit`; `C uscg fleet --commit` | +1,989 fleet boats |
| 4 | Transport Canada | `C canada load --commit` (default file `bronze_local/canada/large-vessel-registry_dataset_en.xlsx`); `C canada match --commit`; `C canada fleet --commit` | +32 |
| 5 | Design catalog | `C catalog --commit` | 141 groups before decisions |
| 6 | (folded into step 11) | | |
| 7 | Data-dependent fix-ups | re-run, with psql, the data parts of the migrations that act on loaded rows: 30 (only the SW52 merge `DO` block at the end), 31 (sections 2-4 only), 32, 36, 37 (whole files). Do not re-run 30 or 31 whole: they create tables, functions and a trigger, and 30 renames `auto_review`. The data parts are guarded, safe to repeat | no-op on the first pass; 10 rows at 11b |
| 8 | Images | `C images --commit` (manifest `bronze_local/images/manifest.jsonl`) | 27 images |
| 9 | Equipment reader | `C gear --commit --dir bronze_local/hinckleybrokerage.com bronze_local/www.wellingtonyachts.com bronze_local/www.curtisstokes.net bronze_local/knot10.com bronze_local/www.northpointyachtsales.com bronze_local/www.crusaderyachts.com` | 1,426 gear + 1,304 feature facts (dev Nov 27: 2,747 `collector:gear` facts, 176 hulls) |
| 9b | Engine reader (migration 43) | `C engines --commit --dir` (same six folders as step 9): one engine record per engine (make, model, hp, fuel, year, dated hours), linked to its boat | staging Nov 30: see SAVEPOINT |
| 10 | Auto-review | `psql -c "SELECT * FROM core.auto_review('rule:initial-load-v1')"` | review queue ~45 facts + 13 links before gear |
| 11 | Curation replay (rules, merges, catalog, facts, links) | on dev first: `db/curation/replay.sh export` (writes `data/curation/replay.json`); then on prod: `infra/envs/prod/with_prod_db.sh db/curation/replay.sh import` | dev: 128 sail / 1 power / 12 skip; 14,263 facts, 4,432 links, 22 merges; result lists anything 'missing' |
| 11b | Second pass (after the replay names the catalog designs) | `C uscg fleet --commit`; `C canada fleet --commit`; step 7 again (now writes ~10 "not admitted" marks); `db/curation/replay.sh import` again; then once more `C uscg fleet`, `C uscg match`, `C canada match`, `C canada fleet` (all `--commit`) and the replay, for boats whose design only the second replay settles. **Do not run auto-review here**: its family rule (R4) merges designs that boats are torn between before the replay has applied BJ's link decisions (this merged 18 families on the Nov 27 load) | prod Nov 27: +1,562 USCG, +25 Canada boats; third round +26 USCG, +33 proposed Canada facts |
| 12 | Validate | table-by-table counts vs dev; run steps 2-9 again: the second run must add nothing | |

**Why 11b exists (prod load, Nov 27):** the fleet steps only add boats that fit a design already in the database; most designs
arrive with the catalog and the replay. The first fleet pass adds 431 + 12 boats, the second 1,562 + 25 (dev total 1,989 + 32).
The replay's merges are keyed by label, so `export.sql` skips a merge whose label also has a live record on dev (15 designs BJ
re-created after the family rule merged them on Nov 26); migration 41 lets the replay find a fleet hull by its "[USCG n]" /
"[Canada n]" key when its label differs (labels carry the design known when the boat was created).

**Power boats (migration 43, Nov 30):** the power exclusion list is retired (kept in `ref.power_exclusion_retired`), power builders are tracked, and the fleet matches sail registrations to sail designs and motor registrations to power designs. New power catalog groups appear as `new` for BJ to name, like the sail ones.

**Scheduled scraper (Nov 30):** new broker pages go to blob `scrape/` and are deleted 10 days after they load, so a rebuild from bronze covers only the pages in `bronze_local/` / blob `bronze/`; anything newer comes back from the database backups.

Not loaded in prod: `db/dev/stripe_sandbox_prices.sql` (dev only; prod gets its own Stripe prices).

## Gaps found while writing this (Nov 27)
1. **(Solved for decisions: migration 38 `core.replay_curation` + `db/curation/replay.sh`, round-trip tested on dev Nov 27.)** Migrations that act on loaded data do nothing on an empty DB. Migrations 30-32 and 36-37 update or link rows that only
   exist after the loads (catalog groups, designs, hulls). On prod they run at step 1 against empty tables. Step 7 re-runs them
   after the loads. BJ's catalog decisions made in the console (names, sail/power/skip, year splits) live only in dev's
   `ref.design_cluster` rows: they need the curation replay export (step 6), keyed by builder + length + year range.
2. **(Solved: public web mode, `console --public`, Nov 27.)** The console is a curator tool, not a public site: binds 127.0.0.1, no sign-in, POST routes that change data, uses the
   az CLI token. Production needs a public, read-only web mode (landing page, Class Profiles, dossiers behind payment,
   members, Stripe) with the curator routes off or behind sign-in, and a managed identity for the database.
