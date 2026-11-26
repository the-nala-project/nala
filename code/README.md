# Code (Rust Cargo workspace; set up at milestone D1)

Planned crates:
- `hin`: Hull Identification Number parser/validator (public crate)
- `model`: domain types (Hull, Refit, Designer, Yard, enums)
- `ingest`: polite fetcher + source capture
- `db`: PostgreSQL access with `sqlx` (Azure Database for PostgreSQL)
- `api`: `axum` service returning hull provenance JSON

Toolchain: Homebrew Rust 1.100.0, cargo, clippy, rustfmt. Add rust-analyzer in VS Code.

## collector (Nov 25, 2026)
Scripted Rust CLI: policy-gated (refuses anything not YELLOW_OK/GREEN in data/site_policy.csv), polite (bot UA, 2 s delay, robots.txt), sitemap-driven.
- `cargo run --manifest-path code/Cargo.toml -- list  --site https://hinckleybrokerage.com`
- `cargo run --manifest-path code/Cargo.toml -- fetch --site https://hinckleybrokerage.com --limit 2` → bronze_local/ (git-ignored)
- **Bernard's file:** `collector/src/listing.rs` (Listing struct + parser).
- Next: Blob upload + bronze.source insert (sqlx, needs migration 6 applied), then proposed claims → curator queue; curator console = axum + server-rendered HTML + htmx.

### Sitemap discovery (Nov 25)
- Order: `--sitemap URL` if given, then `Sitemap:` lines in robots.txt (same host only), then `/sitemap_index.xml`, then `/sitemap.xml`. A clear error lists what was tried.
- `--filter` picks child sitemaps by **file-name prefix** inside an index (`inventory-sitemap` = 313 for-sale pages on Hinckley; `sold-inventory` = 56 sold), or page URLs in a flat sitemap.
- cruisingclub.org has no sitemap at all: CCA yacht profiles need a page-crawl mode (not built).

## Curator console (`code/console`, Nov 26, 2026)
Local web page to accept/reject PROPOSED claims and relationships (axum + htmx). Listens on 127.0.0.1 only.
- Run (from ~/nala-project): `db/with_dev_db.sh cargo run -q --manifest-path code/Cargo.toml -p console` then open http://127.0.0.1:3000
- Look around safely: add `-- --dry-run` (every click is rolled back; orange banner).
- Left: boats (candidate hull + its listings) and designs/people with waiting counts. Right: each fact, its value, a link to the source page and fetch date, Accept / Reject (asks why), and "Accept all waiting".
- Decisions: claims via `core.decide_claim` (retires an older accepted value), relationships via UPDATE of decision fields; decided_by `curator:bj`; the database logs every decision.
- The Entra token lasts about an hour: if pages start erroring, stop (Ctrl+C) and start the console again.
- **Bulk accept (decision 50):** header button "Check & accept clean boats (initial load)" first shows a consistency report (each boat vs its sister ships: dimensions, weights, material, builder, possible duplicates). Only boats with no flags are accepted; flagged boats stay for you. Logic in `code/console/src/checks.rs`. Dry run Nov 26: 31 clean, 5 flagged (2 Frances drafts, 2 Bermuda 40 ballasts, CHAMELEON OF COWES deep-keel draft).
