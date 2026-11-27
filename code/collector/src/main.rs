//! The Nala Project collector. Usage (from ~/nala-project):
//!   cargo run -p collector --manifest-path code/Cargo.toml -- list  --site https://hinckleybrokerage.com
//!   cargo run -p collector --manifest-path code/Cargo.toml -- fetch --site https://hinckleybrokerage.com --limit 2
//! `fetch` saves raw pages to bronze_local/<host>/<sha256>.html plus a manifest line (JSONL).
//! Next steps: upload to Blob `bronze`, insert bronze.source, run listing::parse, propose claims.
mod admit;
mod db;
mod fetch;
mod listing;
mod policy;
mod scope;
mod sites;
mod wellington;
mod generic;
mod sitemap;
mod uscg;
mod canada;
mod catalog;
mod images;
mod gear;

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
    /// Sail-only scope rules (the collector refuses power boats)
    #[arg(long, default_value = "data/scope/sail_slugs.csv", global = true)]
    scope: String,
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
    /// Run listing::parse on pages already saved in bronze_local/<host>/ (no network)
    Parse {
        #[arg(long, default_value = "bronze_local/hinckleybrokerage.com")] dir: String,
        /// One line per listing with the admission verdict, instead of full JSON
        #[arg(long)] summary: bool,
    },
    /// Load saved pages into the database as PROPOSED claims (dry run unless --commit). Run via db/with_dev_db.sh
    Load {
        #[arg(long, default_value = "bronze_local/hinckleybrokerage.com")] dir: String,
        /// Write for real (default: roll back)
        #[arg(long)] commit: bool,
    },
    /// Record freely licensed images (bronze_local/images/manifest.jsonl) in bronze.image. Dry run unless --commit
    Images {
        #[arg(long, default_value = "bronze_local/images/manifest.jsonl")] manifest: String,
        #[arg(long)] commit: bool,
    },
    /// Equipment reader (N8): makers named on saved listing pages become PROPOSED `gear` facts. Dry run unless --commit
    Gear {
        /// Saved-page folders to read (one or more)
        #[arg(long, num_args = 1.., default_value = "bronze_local/hinckleybrokerage.com")] dir: Vec<String>,
        #[arg(long)] commit: bool,
    },
    /// Design catalog: size clusters from the registries for BJ to name (decision 57). Dry run unless --commit
    Catalog {
        #[arg(long)] commit: bool,
    },
    /// Transport Canada vessel register (open data, decision 56). Run via db/with_dev_db.sh
    Canada {
        #[command(subcommand)]
        action: CanadaCmd,
    },
    /// US Coast Guard vessel file (downloaded BY HAND; never fetched). Run via db/with_dev_db.sh
    Uscg {
        #[command(subcommand)]
        action: UscgCmd,
    },
}

#[derive(Subcommand)]
enum CanadaCmd {
    /// Load the Transport Canada Large Vessels xlsx into bronze.registry_vessel
    Load {
        #[arg(long, default_value = "bronze_local/canada/large-vessel-registry_dataset_en.xlsx")] file: String,
        /// YYYY-MM; defaults to the file's date
        #[arg(long)] snapshot: Option<String>,
        #[arg(long)] replace: bool,
        #[arg(long)] commit: bool,
    },
    /// Find Nala hulls in the Canadian register (same HIN, or name + year)
    Match {
        #[arg(long)] commit: bool,
    },
    /// Canadian sailboats of our builders whose size fits one of their designs become proposed hulls
    Fleet {
        #[arg(long)] commit: bool,
    },
}

#[derive(Subcommand)]
enum UscgCmd {
    /// Load the monthly TAB file (unzipped .txt) into bronze.uscg_vessel
    Load {
        #[arg(long)] file: String,
        /// YYYY-MM; read from the file name when left out (vesdocNov26Rtab.txt -> 2026-11)
        #[arg(long)] snapshot: Option<String>,
        /// Load a month again (replaces only that month's staging rows)
        #[arg(long)] replace: bool,
        #[arg(long)] commit: bool,
    },
    /// Match Nala hulls to the newest snapshot and propose registry claims
    Match {
        #[arg(long)] commit: bool,
    },
    /// Fleet register: every documented boat that fits one of our designs becomes a hull (decision 55)
    Fleet {
        #[arg(long)] commit: bool,
    },
}

#[tokio::main]
async fn main() -> Result<()> {
    let cli = Cli::parse();
    if let Cmd::Parse { dir, summary } = &cli.cmd {
        return parse_saved(dir, *summary);
    }
    if let Cmd::Load { dir, commit } = &cli.cmd {
        return db::load(dir, *commit).await;
    }
    if let Cmd::Images { manifest, commit } = &cli.cmd {
        return images::load(manifest, *commit).await;
    }
    if let Cmd::Gear { dir, commit } = &cli.cmd {
        return gear::run(dir, *commit).await;
    }
    if let Cmd::Catalog { commit } = &cli.cmd {
        return catalog::build(*commit).await;
    }
    if let Cmd::Canada { action } = &cli.cmd {
        return match action {
            CanadaCmd::Load { file, snapshot, replace, commit } => canada::load(file, snapshot.clone(), *replace, *commit).await,
            CanadaCmd::Match { commit } => canada::matcher(*commit).await,
            CanadaCmd::Fleet { commit } => canada::fleet(*commit).await,
        };
    }
    if let Cmd::Uscg { action } = &cli.cmd {
        return match action {
            UscgCmd::Load { file, snapshot, replace, commit } => uscg::load(file, snapshot.clone(), *replace, *commit).await,
            UscgCmd::Match { commit } => uscg::matcher(*commit).await,
            UscgCmd::Fleet { commit } => uscg::fleet(*commit).await,
        };
    }
    let policies = policy::load(&cli.policy)?;
    let scope_rules = scope::load(&cli.scope)?;
    match cli.cmd {
        Cmd::Parse { .. } | Cmd::Load { .. } | Cmd::Uscg { .. } | Cmd::Canada { .. } | Cmd::Catalog { .. } | Cmd::Images { .. } | Cmd::Gear { .. } => unreachable!(),
        Cmd::List { site, filter, sitemap } => {
            let p = policy::check(&policies, &site)?;
            eprintln!("policy OK: {} ({}, checked {})", p.firm, p.verdict, p.checked_on);
            let mut f = fetch::Polite::new(&site).await?;
            let all = listing_urls(&mut f, &site, sitemap.as_ref(), &filter).await?;
            let n = all.len();
            let urls = scope::filter(&scope_rules, &site, all)?;
            for (u, kind) in &urls { println!("{kind}\t{u}"); }
            eprintln!("{} listing URLs, {} in sail scope ({} dropped as power/out of scope)", n, urls.len(), n - urls.len());
        }
        Cmd::Fetch { site, filter, sitemap, limit } => {
            let p = policy::check(&policies, &site)?;
            eprintln!("policy OK: {} ({})", p.firm, p.verdict);
            let mut f = fetch::Polite::new(&site).await?;
            let all = listing_urls(&mut f, &site, sitemap.as_ref(), &filter).await?;
            let urls = scope::filter(&scope_rules, &site, all)?;
            let dir = format!("bronze_local/{}", site.host_str().unwrap_or("site"));
            std::fs::create_dir_all(&dir)?;
            let mut manifest = std::fs::OpenOptions::new().create(true).append(true).open(format!("{dir}/manifest.jsonl"))?;
            for (u, kind) in urls.iter().take(limit) {
                let page = f.get(u).await?;
                std::fs::write(format!("{dir}/{}.html", page.sha256), &page.body)?;
                writeln!(manifest, "{}", serde_json::json!({"url": u.as_str(), "status": page.status, "sha256": page.sha256,
                    "bytes": page.body.len(), "policy_verdict": p.verdict, "rights_note": "facts only",
                    "scope": kind, "sail_check": if kind == "sail" { "none" } else { "rig present and SA/D >= 12" }}))?;
                eprintln!("{} {} {}", page.status, &page.sha256[..12], u);
            }
        }
    }
    Ok(())
}

/// Reads manifest.jsonl, loads each saved page, runs Bernard's parser, prints the result as JSON.
fn parse_saved(dir: &str, summary: bool) -> Result<()> {
    let mut latest: std::collections::BTreeMap<String, listing::Listing> = Default::default();
    let manifest = std::fs::read_to_string(format!("{dir}/manifest.jsonl"))?;
    for line in manifest.lines() {
        let m: serde_json::Value = serde_json::from_str(line)?;
        let (Some(url), Some(sha)) = (m["url"].as_str(), m["sha256"].as_str()) else { continue };
        if m["status"].as_u64() != Some(200) || url.contains("/sold-inventory/") { continue; }
        let html = std::fs::read_to_string(format!("{dir}/{sha}.html"))?;
        let url = Url::parse(url)?;
        match sites::parse(&url, &html)? {
            Some(l) => latest.insert(url.to_string(), l), // a re-fetched page replaces the older copy
            None => { eprintln!("not a listing: {url}"); None }
        };
    }
    for l in latest.values() {
        if !summary {
            println!("{}", serde_json::to_string_pretty(l)?);
            continue;
        }
        let (tag, why) = match admit::admit(l) {
            admit::Verdict::Pass => ("PASS  ", String::new()),
            admit::Verdict::Exempt(r) => ("EXEMPT", r),
            admit::Verdict::Fail(r) => ("FAIL  ", r),
            admit::Verdict::Review(r) => ("REVIEW", r),
        };
        let slug = l.source_url.trim_end_matches('/').rsplit('/').next().unwrap_or("");
        println!("{tag} {:>6} ft  {slug}  {why}", l.loa_ft.map(|x| x.to_string()).unwrap_or("?".into()));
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
