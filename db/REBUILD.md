# Production rebuild runbook (decision 71: prod starts empty; this rebuilds it)

Run from the Mac with `infra/envs/prod/with_prod_db.sh <cmd>` (sets DATABASE_URL through the jump-host tunnel).
Every collector command is a DRY RUN unless `--commit`; run each once dry, check the counts, then with `--commit`.
C = `cargo run -q --release --manifest-path code/Cargo.toml -p collector --`

| # | Step | Command | Dev result to compare |
|---|---|---|---|
| 1 | Schema + reference seeds | `sqlx migrate run --source db/migrations` | 40 migrations; rehearsed on an empty database Nov 27 (18 and 23 skip their dev-data checks when empty) |
| 1b | Rules first (names, builder codes, power list) | `db/curation/replay.sh import`: the loaders need these. Facts/links/catalog report 'missing' at this point, which is expected | rule_tables: mirrored |
| 2 | Broker pages (6 sites) | `C load --dir bronze_local/hinckleybrokerage.com --commit`, then the same for `www.wellingtonyachts.com`, `www.curtisstokes.net`, `knot10.com`, `www.northpointyachtsales.com`, `www.crusaderyachts.com` | see Overview counts |
| 3 | US Coast Guard | `C uscg load --file "bronze_local/uscg/vesdocNov26Rtab.txt" --commit`; `C uscg match --commit`; `C uscg fleet --commit` | +1,989 fleet boats |
| 4 | Transport Canada | `C canada load --commit` (default file `bronze_local/canada/large-vessel-registry_dataset_en.xlsx`); `C canada match --commit`; `C canada fleet --commit` | +32 |
| 5 | Design catalog | `C catalog --commit` | 141 groups before decisions |
| 6 | (folded into step 11) | | |
| 7 | Data-dependent fix-ups | re-run, with psql, the migrations that act on loaded rows: 30 (family rule merges), 31 (catalog restore), 32 (Sabre 34), 36 (B-40 designer), 37 (Block Island 40). All guarded with NOT EXISTS / WHERE, safe to repeat | see gap 1 |
| 8 | Images | `C images --commit` (manifest `bronze_local/images/manifest.jsonl`) | 27 images |
| 9 | Equipment reader | `C gear --commit --dir bronze_local/hinckleybrokerage.com bronze_local/www.wellingtonyachts.com bronze_local/www.curtisstokes.net bronze_local/knot10.com bronze_local/www.northpointyachtsales.com bronze_local/www.crusaderyachts.com` | 1,306 gear facts, 172 hulls |
| 10 | Auto-review | `psql -c "SELECT * FROM core.auto_review('rule:initial-load-v1')"` | review queue ~45 facts + 13 links before gear |
| 11 | Curation replay (rules, merges, catalog, facts, links) | on dev first: `db/curation/replay.sh export` (writes `data/curation/replay.json`); then on prod: `infra/envs/prod/with_prod_db.sh db/curation/replay.sh import` | dev: 128 sail / 1 power / 12 skip; 14,263 facts, 4,432 links, 22 merges; result lists anything 'missing' |
| 12 | Validate | table-by-table counts vs dev; run steps 2-9 again: the second run must add nothing | |

Not loaded in prod: `db/dev/stripe_sandbox_prices.sql` (dev only; prod gets its own Stripe prices).

## Gaps found while writing this (Nov 27)
1. **(Solved for decisions: migration 38 `core.replay_curation` + `db/curation/replay.sh`, round-trip tested on dev Nov 27.)** Migrations that act on loaded data do nothing on an empty DB. Migrations 30-32 and 36-37 update or link rows that only
   exist after the loads (catalog groups, designs, hulls). On prod they run at step 1 against empty tables. Step 7 re-runs them
   after the loads. BJ's catalog decisions made in the console (names, sail/power/skip, year splits) live only in dev's
   `ref.design_cluster` rows: they need the curation replay export (step 6), keyed by builder + length + year range.
2. **(Solved: public web mode, `console --public`, Nov 27.)** The console is a curator tool, not a public site: binds 127.0.0.1, no sign-in, POST routes that change data, uses the
   az CLI token. Production needs a public, read-only web mode (landing page, Class Profiles, dossiers behind payment,
   members, Stripe) with the curator routes off or behind sign-in, and a managed identity for the database.
