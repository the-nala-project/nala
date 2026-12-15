//! Scope gate: The Nala Project covers classic sailing yachts and, since Nov 30 2026, high-end power yachts (35 ft+).
//! Brokers list every kind of boat, so before fetching we keep only listing URLs whose slug starts with a make/model
//! we cover (data/scope/sail_slugs.csv, kept under its old name). Fail closed: a site with no rows is refused.
//! Rules: `slug_prefix` matches the start of the slug; a pattern starting with `*` matches anywhere
//! in the slug, and those `*` rules win (so "*-express-" drops a power model of a sail make).
//! A leading build year in the slug ("2006-morris-36-belle", "1990_windsor-craft") is skipped before matching.
//! Otherwise the longest matching prefix wins:
//!   sail        = keep
//!   motorsailer = keep, tag motorsailer; must pass the sail check SA/D >= 12 (ADMISSION_STANDARD 7.3)
//!   check       = builder does sail and power: keep only if the page shows a rig and SA/D >= 12
//!   power       = keep (a power yacht of a builder we cover; no rig check)
//!   exclude     = drop (banned brand, under 35 ft, or not our kind of boat)
use anyhow::{bail, Result};
use serde::Deserialize;
use url::Url;

#[derive(Debug, Deserialize)]
pub struct Rule {
    pub site: String,
    pub slug_prefix: String,
    pub kind: String,
    #[allow(dead_code)]
    pub notes: String,
}

pub fn load(path: &str) -> Result<Vec<Rule>> {
    let mut rdr = csv::Reader::from_path(path)?;
    Ok(rdr.deserialize().collect::<std::result::Result<_, _>>()?)
}

/// Returns (url, kind) for listings in scope. kind is "sail", "motorsailer", "check" or "power".
pub fn filter(rules: &[Rule], site: &Url, urls: Vec<Url>) -> Result<Vec<(Url, String)>> {
    let host = site.host_str().unwrap_or("").trim_start_matches("www.");
    let ours: Vec<&Rule> = rules.iter().filter(|r| r.site == host || r.site == "*").collect();   // "*": every site (one row per builder we add)
    if !ours.iter().any(|r| r.site == host) {
        bail!("no sail scope rules for {host}: add its sail makes to data/scope/sail_slugs.csv (sailboats only)");
    }
    Ok(urls
        .into_iter()
        .filter_map(|u| {
            let slug = without_year(&slug_of(&u)).to_string();
            let anywhere = ours.iter().find(|r| r.slug_prefix.strip_prefix('*').is_some_and(|p| slug.contains(p)));
            let best = anywhere.or_else(|| {
                ours.iter()
                    .filter(|r| !r.slug_prefix.starts_with('*') && slug.starts_with(&r.slug_prefix))
                    .max_by_key(|r| r.slug_prefix.len())
            })?;
            matches!(best.kind.as_str(), "sail" | "motorsailer" | "check" | "power").then(|| (u, best.kind.clone()))
        })
        .collect())
}

/// A listing address's slug: its last path segment, or for IYBA search sites (/yacht-details/?vessel=…&title=…) the title
/// without its leading length ("52-ft-princess-2015-v52-greenwich-…" -> "princess-2015-v52-greenwich-…")
pub fn slug_of(u: &Url) -> String {
    if let Some((_, t)) = u.query_pairs().find(|(k, _)| k == "title") {
        let t = t.to_lowercase();
        let digits = t.chars().take_while(|c| c.is_ascii_digit()).count();
        return match t[digits..].strip_prefix("-ft-") { Some(rest) if digits > 0 => rest.to_string(), _ => t };
    }
    u.path_segments().and_then(|mut s| s.rfind(|x| !x.is_empty())).unwrap_or("").to_string()
}

/// "2006-morris-36-belle" -> "morris-36-belle" (some brokers put the year first)
fn without_year(slug: &str) -> &str {
    let b = slug.as_bytes();
    if b.len() > 5 && b[..4].iter().all(|c| c.is_ascii_digit()) && (b[4] == b'-' || b[4] == b'_') {
        &slug[5..]
    } else {
        slug
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn rule(p: &str, k: &str) -> Rule {
        Rule { site: "hinckleybrokerage.com".into(), slug_prefix: p.into(), kind: k.into(), notes: String::new() }
    }

    #[test]
    fn leading_year_skipped() {
        assert_eq!(without_year("2006-morris-36-belle"), "morris-36-belle");
        assert_eq!(without_year("1990_windsor-craft-26"), "windsor-craft-26");
        assert_eq!(without_year("morris-m36-2005-10378580"), "morris-m36-2005-10378580");
        assert_eq!(without_year("2027"), "2027");
    }

    #[test]
    fn sail_and_power_kept_banned_dropped() {
        let rules = vec![rule("hinckley-bermuda", "sail"), rule("little-harbor-", "motorsailer"),
                         rule("little-harbor-whisperjet", "power"), rule("lyman-morse", "check"), rule("*-express-", "power"),
                         rule("island-packet", "exclude")];
        let site = Url::parse("https://hinckleybrokerage.com").unwrap();
        let u = |s: &str| Url::parse(&format!("https://hinckleybrokerage.com/yachts-for-sale/{s}/")).unwrap();
        let got = filter(&rules, &site, vec![
            u("hinckley-bermuda-40-1967-10336485"),
            u("grand-banks-54-2003-10360814"),
            u("little-harbor-whisperjet-38-2004-1"),
            u("little-harbor-58-1990-2"),
            u("lyman-morse-38-express-2005-3"),
            u("lyman-morse-seguin-52-2004-4"),
            u("island-packet-45-1999-5"),
        ]).unwrap();
        let kinds: Vec<(&str, &str)> = got.iter().map(|(u, k)| (u.path(), k.as_str())).collect();
        assert_eq!(kinds, vec![
            ("/yachts-for-sale/hinckley-bermuda-40-1967-10336485/", "sail"),
            ("/yachts-for-sale/little-harbor-whisperjet-38-2004-1/", "power"),
            ("/yachts-for-sale/little-harbor-58-1990-2/", "motorsailer"),
            ("/yachts-for-sale/lyman-morse-38-express-2005-3/", "power"),
            ("/yachts-for-sale/lyman-morse-seguin-52-2004-4/", "check"),
        ]);
    }

    #[test]
    fn iyba_title_slug() {
        let u = Url::parse("https://southpawyachtsales.com/yacht-details/?id=84494&vessel=2803796&title=52-ft-princess-2015-v52-greenwich-connecticut").unwrap();
        assert_eq!(slug_of(&u), "princess-2015-v52-greenwich-connecticut");
        let rules = vec![Rule { site: "southpawyachtsales.com".into(), slug_prefix: "hinckley-".into(), kind: "check".into(), notes: String::new() }];
        let h = Url::parse("https://southpawyachtsales.com/yacht-details/?vessel=1&title=44-ft-hinckley-2004-talaria-44-maine").unwrap();
        let got = filter(&rules, &Url::parse("https://southpawyachtsales.com").unwrap(), vec![u, h]).unwrap();
        assert_eq!(got.len(), 1);
        assert_eq!(slug_of(&Url::parse("https://knot10.com/boat/1985-passport-47/").unwrap()), "1985-passport-47");
    }
    #[test]
    fn unknown_site_refused() {
        let site = Url::parse("https://example.com").unwrap();
        assert!(filter(&[rule("x", "sail")], &site, vec![]).is_err());
    }
}
