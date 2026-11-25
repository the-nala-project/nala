//! The Nala Project collector. Usage (from ~/nala-project):
//!   cargo run -p collector --manifest-path code/Cargo.toml -- list  --site https://hinckleybrokerage.com
//!   cargo run -p collector --manifest-path code/Cargo.toml -- fetch --site https://hinckleybrokerage.com --limit 2
//! `fetch` saves raw pages to bronze_local/<host>/<sha256>.html plus a manifest line (JSONL).
//! Next steps: upload to Blob `bronze`, insert bronze.source, run listing::parse, propose claims.
mod fetch;
mod listing;
mod policy;
mod sitemap;

use anyhow::Result;
use clap::{Parser, Subcommand};
use std::io::Write;
use url::Url;

#[derive(Parser)]
struct Cli {
    #[command(subcommand)]
    cmd: Cmd,
    /// Site-policy file (the collector refuses sites not marked YELLOW_OK/GREEN)
    #[arg(long, default_value = "data/site_policy.csv", global = true)]
    policy: String,
}

#[derive(Subcommand)]
enum Cmd {
    /// List listing URLs from the site's sitemaps
    List {
        #[arg(long)] site: Url,
        #[arg(long, default_value = "inventory")] filter: String,
        /// Sitemap URL, if the site keeps it somewhere non-standard
        #[arg(long)] sitemap: Option<Url>,
    },
    /// Fetch listing pages politely into bronze_local/
    Fetch {
        #[arg(long)] site: Url,
        #[arg(long, default_value = "inventory")] filter: String,
        #[arg(long)] sitemap: Option<Url>,
        #[arg(long, default_value_t = 5)] limit: usize,
    },
}

#[tokio::main]
async fn main() -> Result<()> {
    let cli = Cli::parse();
    let policies = policy::load(&cli.policy)?;
    match cli.cmd {
        Cmd::List { site, filter, sitemap } => {
            let p = policy::check(&policies, &site)?;
            eprintln!("policy OK: {} ({}, checked {})", p.firm, p.verdict, p.checked_on);
            let mut f = fetch::Polite::new(&site).await?;
            let urls = listing_urls(&mut f, &site, sitemap.as_ref(), &filter).await?;
            for u in &urls { println!("{u}"); }
            eprintln!("{} listing URLs", urls.len());
        }
        Cmd::Fetch { site, filter, sitemap, limit } => {
            let p = policy::check(&policies, &site)?;
            eprintln!("policy OK: {} ({})", p.firm, p.verdict);
            let mut f = fetch::Polite::new(&site).await?;
            let urls = listing_urls(&mut f, &site, sitemap.as_ref(), &filter).await?;
            let dir = format!("bronze_local/{}", site.host_str().unwrap_or("site"));
            std::fs::create_dir_all(&dir)?;
            let mut manifest = std::fs::OpenOptions::new().create(true).append(true).open(format!("{dir}/manifest.jsonl"))?;
            for u in urls.iter().take(limit) {
                let page = f.get(u).await?;
                std::fs::write(format!("{dir}/{}.html", page.sha256), &page.body)?;
                writeln!(manifest, "{}", serde_json::json!({"url": u.as_str(), "status": page.status, "sha256": page.sha256,
                    "bytes": page.body.len(), "policy_verdict": p.verdict, "rights_note": "facts only"}))?;
                eprintln!("{} {} {}", page.status, &page.sha256[..12], u);
            }
        }
    }
    Ok(())
}

async fn listing_urls(f: &mut fetch::Polite, site: &Url, explicit: Option<&Url>, filter: &str) -> Result<Vec<Url>> {
    let robots = f.sitemaps.clone();
    let candidates = sitemap::candidates(site, explicit, &robots)?;
    let (used, all) = sitemap::discover(f, &candidates, filter).await?;
    eprintln!("sitemap: {used}");
    // keep only real listing pages (skip the index pages like /yachts-for-sale/)
    Ok(all.into_iter().filter(|u| u.path().trim_end_matches('/').matches('/').count() >= 2).collect())
}
