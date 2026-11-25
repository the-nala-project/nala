# Roadmap

Start date: week of Nov 24, 2026. Dates are targets, not promises.

## Track D: Tech demo (portfolio)
Paced by Rust_Curriculum.md. Each milestone ends with a commit and a short note in the README changelog.

| # | Milestone | Rust week | Target | Done when |
|---|---|---|---|---|
| D1 | Repo + workspace + `Hull` model | 1 | Dec 1 | `cargo run` prints a hand-entered Bermuda 40 list |
| D2 | Domain enums + PRC exclusion + tests | 2 | Dec 8 | `cargo test` green; clippy clean |
| D3 | `hin` crate | 3 | Dec 15 | Validates real HINs; unit tests; crate README |
| D4 | Data loading + hull timelines | 4 | Dec 22 | 20+ hulls from CSV/JSON; timeline per hull |
| D5 | Fetcher + PostgreSQL load | 5 | Jan 5 | Hulls in Azure PostgreSQL; sources stored |
| D6 | Vector search + API + demo | 6 | Jan 12 | `axum` endpoint returns hull provenance JSON; vector search query works; 3-min video |
| D7 | Publish | — | Jan 15 | Public repo, LinkedIn Featured, résumé "Projects" line (Bernard's OK first) |

**Demo talking points to prove:** data modeling (hull/name/refit/source), PostgreSQL on Azure (JSONB, pgvector/DiskANN, Apache AGE graph, azure_ai), Rust (safe parsing, async fetch, API), AI agents with source-cited facts.

## Track P: Product (app to market)
Gated: each phase starts only if the gate before it passes.

| Phase | What | Gate to move on |
|---|---|---|
| P0 Validate (Dec–Jan, light, alongside demo) | 10–15 conversations: buyers of classic yachts, brokers, surveyors, refit yards. Competitor scan. Legal check (FL broker licence, data/copyright). | ≥5 people say they'd pay; no legal blocker; a data source path that isn't scraping |
| P1 Data foundation (Feb–Mar) | All target builders/designers roster; 200+ hulls; yard directory; refit records; licensed listing feed or partner | Coverage good enough that a buyer learns something new on most hulls |
| P2 Private beta (Apr–May) | Members-only web app; alerts; provenance files; 10–20 invited beta users (free) | Beta users use it weekly; ≥3 commit to pay |
| P3 Launch (Summer 2027, boat-show season) | Paid tiers, concierge dossiers, broker/yard partnerships | Revenue covers hosting + data costs |
| P4 Expand | More builders/designers, Europe focus, API for insurers/surveyors | — |

## Shared milestones
- **S1** Bermuda 40 roster compiled (research/classes/bermuda_40.md). Feeds D4 and P1.
- **S2** Data dictionary agreed (data/DATA_DICTIONARY.md). Feeds D5 and P1.
- **S3** Source policy written (what we fetch, how, attribution). Feeds D5 and P0 legal.
