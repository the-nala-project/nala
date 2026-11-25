# Code (Rust Cargo workspace; set up at milestone D1)

Planned crates:
- `hin`: Hull Identification Number parser/validator (public crate)
- `model`: domain types (Hull, Refit, Designer, Yard, enums)
- `ingest`: polite fetcher + source capture
- `db`: PostgreSQL access with `sqlx` (Azure Database for PostgreSQL)
- `api`: `axum` service returning hull provenance JSON

Toolchain: Homebrew Rust 1.100.0, cargo, clippy, rustfmt. Add rust-analyzer in VS Code.
