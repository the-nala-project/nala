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
mod classic;
mod sitemap;
mod uscg;
mod canada;
mod catalog;
mod images;
mod gear;
mod systems;
mod engines;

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
    /// Scope rules: the makes/models we cover, sail and power (banned brands and small boats refused)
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
    /// Systems and block upgrades (migration 67, "the B-52 idea"): system refit years from saved listing pages become
    /// PROPOSED `system_refresh` facts (tech-era gear and stated years). Dry run unless --commit
    Systems {
        /// Saved-page folders to read (one or more)
        #[arg(long, num_args = 1.., default_value = "bronze_local/hinckleybrokerage.com")] dir: Vec<String>,
        #[arg(long)] commit: bool,
    },
    /// Engine reader (migration 43): engine records from the listings' engine lines. Dry run unless --commit
    Engines {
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
        /// Keep this month's rows and add only the vessels missing from it (fills new columns on the rest); deletes nothing
        #[arg(long, conflicts_with = "replace")] add: bool,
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
    if let Cmd::Systems { dir, commit } = &cli.cmd {
        return systems::run(dir, *commit).await;
    }
    if let Cmd::Engines { dir, commit } = &cli.cmd {
        return engines::run(dir, *commit).await;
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
            UscgCmd::Load { file, snapshot, replace, add, commit } => uscg::load(file, snapshot.clone(), *replace, *add, *commit).await,
            UscgCmd::Match { commit } => uscg::matcher(*commit).await,
            UscgCmd::Fleet { commit } => uscg::fleet(*commit).await,
        };
    }
    let policies = policy::load(&cli.policy)?;
    let scope_rules = scope::load(&cli.scope)?;
    match cli.cmd {
        Cmd::Parse { .. } | Cmd::Load { .. } | Cmd::Uscg { .. } | Cmd::Canada { .. } | Cmd::Catalog { .. } | Cmd::Images { .. } | Cmd::Gear { .. } | Cmd::Systems { .. } | Cmd::Engines { .. } => unreachable!(),
        Cmd::List { site, filter, sitemap } => {
            let p = policy::check(&policies, &site)?;
            eprintln!("policy OK: {} ({}, checked {})", p.firm, p.verdict, p.checked_on);
            let mut f = fetch::Polite::new(&site).await?;
            let all = listing_urls(&mut f, &site, sitemap.as_ref(), &filter).await?;
            let n = all.len();
            let urls = classic::in_scope(&scope_rules, &site, all)?;
            for (u, kind) in &urls { println!("{kind}\t{u}"); }
            eprintln!("{} listing URLs, {} in scope ({} dropped as out of scope)", n, urls.len(), n - urls.len());
        }
        Cmd::Fetch { site, filter, sitemap, limit } => {
            let p = policy::check(&policies, &site)?;
            eprintln!("policy OK: {} ({})", p.firm, p.verdict);
            let mut f = fetch::Polite::new(&site).await?;
            let all = listing_urls(&mut f, &site, sitemap.as_ref(), &filter).await?;
            let urls = classic::in_scope(&scope_rules, &site, all)?;
            let dir = format!("bronze_local/{}", site.host_str().unwrap_or("site"));
            std::fs::create_dir_all(&dir)?;
            let mut manifest = std::fs::OpenOptions::new().create(true).append(true).open(format!("{dir}/manifest.jsonl"))?;
            for (u, kind) in urls.iter().take(limit) {
                let page = f.get(u).await?;
                std::fs::write(format!("{dir}/{}.html", page.sha256), &page.body)?;
                writeln!(manifest, "{}", serde_json::json!({"url": u.as_str(), "status": page.status, "sha256": page.sha256,
                    "bytes": page.body.len(), "policy_verdict": p.verdict, "rights_note": "facts only",
                    "scope": kind, "sail_check": if kind == "sail" || kind == "power" { "none" } else { "rig present and SA/D >= 12" }}))?;
                eprintln!("{} {} {}", page.status, &page.sha256[..12], u);
            }
        }
    }
    Ok(())
}

/// Listing addresses from a site's own search pages, for sites with no listing sitemap (data/scope/search_pages.csv).
/// Pages are read longest boat first; a type stops at the first page with fewer than 5 boats at the minimum length
/// (a few featured boats repeat on every page), or when a page brings nothing new. Polite fetching as everywhere.
async fn search_urls(f: &mut fetch::Polite, site: &Url) -> Result<Option<Vec<Url>>> {
    let host = site.host_str().unwrap_or("").trim_start_matches("www.").to_string();
    let Ok(mut rdr) = csv::Reader::from_path("data/scope/search_pages.csv") else { return Ok(None) };
    let Some(r) = rdr.records().flatten().find(|r| r.get(0) == Some(host.as_str())) else { return Ok(None) };
    let (tpl, types, min_ft) = (r[1].to_string(), r[2].to_string(), r[3].parse::<u32>().unwrap_or(35));
    let link = regex::Regex::new(r#"href="(https?://[^"]*/yacht-details/\?[^"]+)""#)?;
    let (mut out, mut seen) = (Vec::new(), std::collections::BTreeSet::new());
    for ty in types.split_whitespace() {
        for page in 1..=500 {
            let u = Url::parse(&tpl.replace("{type}", ty).replace("{page}", &page.to_string()))?;
            let p = f.get(&u).await?;
            let html = String::from_utf8_lossy(&p.body);
            let (mut big, mut new) = (0, 0);
            for c in link.captures_iter(&html) {
                let Ok(l) = Url::parse(&c[1].replace("&amp;", "&")) else { continue };
                let Some((_, v)) = l.query_pairs().find(|(k, _)| k == "vessel") else { continue };
                let ft: u32 = l.query_pairs().find(|(k, _)| k == "title")
                    .and_then(|(_, t)| t.split('-').next().and_then(|n| n.parse().ok())).unwrap_or(0);
                if !seen.insert(v.to_string()) { continue; }
                new += 1;
                if ft >= min_ft { big += 1; out.push(l); }
            }
            eprintln!("search {ty} page {page}: {new} new boats, {big} of {min_ft} ft or more");
            if big < 5 || new == 0 { break; }
        }
    }
    Ok(Some(out))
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
        let mode = Url::parse(&l.source_url).ok().and_then(|u| sites::site_for(u.host_str().unwrap_or(""))).map_or("", |s| s.mode);
        let verdict = if mode.is_empty() { admit::admit(l) } else { classic::judge(mode, l).into() };
        let (tag, why) = match verdict {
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
    if let Some(found) = search_urls(f, site).await? { return Ok(found); }
    let robots = f.sitemaps.clone();
    let candidates = sitemap::candidates(site, explicit, &robots)?;
    let (used, all) = sitemap::discover(f, &candidates, filter).await?;
    eprintln!("sitemap: {used}");
    // keep only real listing pages (skip the index pages like /yachts-for-sale/), unless the site keeps its boats at the
    // root (broker_sites.csv listing_path "/": CMAF's "/1960-hinckley-bermuda-40-yawl/"); the scope rules then do the sorting
    let root = sites::site_for(site.host_str().unwrap_or("")).is_some_and(|s| s.listing_path == "/");
    Ok(all.into_iter().filter(|u| root || u.path().trim_end_matches('/').matches('/').count() >= 2).collect())
}
