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
}

pub const SITES: [Site; 3] = [
    Site {
        host: "hinckleybrokerage.com",
        publisher: "Hinckley Yacht Brokerage",
        website: "https://hinckleybrokerage.com",
        short: "Hinckley",
        by: "extractor:hinckley-v1",
        tag: "HYB",
        id_prefix: "YachtBroker",
    },
    Site {
        host: "wellingtonyachts.com",
        publisher: "Wellington Yacht Partners",
        website: "https://www.wellingtonyachts.com",
        short: "Wellington",
        by: "extractor:wellington-v1",
        tag: "WYP",
        id_prefix: "Wellington",
    },
    // Curtis Stokes runs on YachtBroker, like Hinckley: same page layout, so BJ's listing.rs parser reads it.
    // Their sitemap is the shared YachtBroker pool (10,103 listings); the scope rules keep our sail builders only.
    Site {
        host: "curtisstokes.net",
        publisher: "Curtis Stokes & Associates",
        website: "https://www.curtisstokes.net",
        short: "Curtis Stokes",
        by: "extractor:curtisstokes-v1",
        tag: "CSA",
        id_prefix: "YachtBroker",
    },
];

pub fn site_for(host: &str) -> Option<&'static Site> {
    let h = host.trim_start_matches("www.");
    SITES.iter().find(|s| s.host == h)
}

/// Pick the parser for the page's site
pub fn parse(url: &Url, html: &str) -> Result<Option<Listing>> {
    match site_for(url.host_str().unwrap_or("")).map(|s| s.host) {
        Some("hinckleybrokerage.com") => listing::parse(url, html),
        Some("curtisstokes.net") => crate::curtisstokes::parse(url, html),
        Some("wellingtonyachts.com") => crate::wellington::parse(url, html),
        _ => Ok(None),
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
