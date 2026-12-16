//! Site adapters (Claude's file): which parser reads which broker's pages, and how each site names things.
//! Hinckley pages are read by BJ's `listing.rs`; Wellington pages by `wellington.rs`. Both fill the same `Listing`.

use crate::listing::{self, Listing};
use anyhow::Result;
use url::Url;

pub struct Site {
    pub host: &'static str,
    /// The brokerage as a party (and bronze.source publisher)
    pub publisher: &'static str,
    pub website: &'static str,
    /// Short name used in labels: "[Hinckley 10378580]"
    pub short: &'static str,
    /// asserted_by on every claim this loader proposes
    pub by: &'static str,
    /// bronze.source tag prefix: "HYB-10378580"
    pub tag: &'static str,
    /// platform_listing_id prefix: "YachtBroker:10378580", "Wellington:2006-morris-36-belle"
    pub id_prefix: &'static str,
    /// generic reader only: path part that marks a listing page, and where the "similar boats" strip starts ("" = none)
    pub listing_path: &'static str,
    pub stop: &'static str,
    /// "" = the ordinary readers and scope rules; else the one-off brokers (classic.rs): brooklin, sandeman, artisan, concordia
    pub mode: &'static str,
}

pub const SITES: [Site; 2] = [
    Site {
        host: "hinckleybrokerage.com",
        publisher: "Hinckley Yacht Brokerage",
        website: "https://hinckleybrokerage.com",
        short: "Hinckley",
        by: "extractor:hinckley-v1",
        tag: "HYB",
        id_prefix: "YachtBroker",
        listing_path: "",
        stop: "",
        mode: "",
    },
    Site {
        host: "wellingtonyachts.com",
        publisher: "Wellington Yacht Partners",
        website: "https://www.wellingtonyachts.com",
        short: "Wellington",
        by: "extractor:wellington-v1",
        tag: "WYP",
        id_prefix: "Wellington",
        listing_path: "",
        stop: "",
        mode: "",
    },
];

/// Brokers read by the generic reader, from data/broker_sites.csv (one line per broker; BJ: as generic as possible)
fn configured() -> &'static [Site] {
    static CFG: std::sync::OnceLock<Vec<Site>> = std::sync::OnceLock::new();
    CFG.get_or_init(|| {
        let leak = |s: &str| -> &'static str { Box::leak(s.to_string().into_boxed_str()) };
        let Ok(mut rdr) = csv::Reader::from_path("data/broker_sites.csv") else { return vec![] };
        rdr.records().flatten().filter(|r| r.len() >= 9).map(|r| Site {
            host: leak(&r[0]), publisher: leak(&r[1]), website: leak(&r[2]), short: leak(&r[3]), tag: leak(&r[4]),
            by: leak(&r[5]), id_prefix: leak(&r[6]), listing_path: leak(&r[7]), stop: leak(&r[8]),
            mode: leak(r.get(10).unwrap_or("")),
        }).collect()
    })
}

pub fn site_for(host: &str) -> Option<&'static Site> {
    let h = host.trim_start_matches("www.");
    SITES.iter().find(|s| s.host == h).or_else(|| configured().iter().find(|s| s.host == h))
}

/// Pick the parser for the page's site
pub fn parse(url: &Url, html: &str) -> Result<Option<Listing>> {
    match site_for(url.host_str().unwrap_or("")).map(|s| s.host) {
        Some("hinckleybrokerage.com") => listing::parse(url, html),
        Some("wellingtonyachts.com") => crate::wellington::parse(url, html),
        Some(_) => {
            let site = site_for(url.host_str().unwrap_or("")).expect("site_for just matched");
            if site.mode.is_empty() { crate::generic::parse(url, html, site.listing_path, site.stop) } else { Ok(crate::classic::parse(site, url, html)) }
        }
        None => Ok(None),
    }
}

/// (platform_listing_id, short id) for a listing: the YachtBroker ID when there is one, else the site's slug
pub fn listing_key(site: &Site, l: &Listing) -> Option<(String, String)> {
    let id = match &l.yachtbroker_id {
        Some(yb) if site.id_prefix == "YachtBroker" => yb.clone(),
        _ => l.source_url.trim_end_matches('/').rsplit('/').next()?.to_string(),
    };
    Some((format!("{}:{id}", site.id_prefix), id))
}
