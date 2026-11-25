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
