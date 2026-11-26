//! Scope gate: The Nala Project covers SAILING yachts only (classic, mostly 35 ft+).
//! Brokers mix power and sail in one sitemap, so before fetching we keep only listing URLs whose
//! slug starts with a known sail make/model (data/scope/sail_slugs.csv). Fail closed: a site with
//! no rows is refused.
//! Rules: `slug_prefix` matches the start of the slug; a pattern starting with `*` matches anywhere
//! in the slug, and those `*` rules win (so "*-express-" drops a power model of a sail make).
//! A leading build year in the slug ("2006-morris-36-belle", "1990_windsor-craft") is skipped before matching.
//! Otherwise the longest matching prefix wins:
//!   sail        = keep
//!   motorsailer = keep, tag motorsailer; must pass the sail check SA/D >= 12 (ADMISSION_STANDARD 7.3)
//!   check       = builder does sail and power: keep only if the page shows a rig and SA/D >= 12
//!   exclude     = drop (power boat, or under 35 ft)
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

/// Returns (url, kind) for listings in scope. kind is "sail", "motorsailer" or "check".
pub fn filter(rules: &[Rule], site: &Url, urls: Vec<Url>) -> Result<Vec<(Url, String)>> {
    let host = site.host_str().unwrap_or("").trim_start_matches("www.");
    let ours: Vec<&Rule> = rules.iter().filter(|r| r.site == host).collect();
    if ours.is_empty() {
        bail!("no sail scope rules for {host}: add its sail makes to data/scope/sail_slugs.csv (sailboats only)");
    }
    Ok(urls
        .into_iter()
        .filter_map(|u| {
            let slug = without_year(u.path_segments()?.filter(|s| !s.is_empty()).next_back()?).to_string();
            let anywhere = ours.iter().find(|r| r.slug_prefix.strip_prefix('*').is_some_and(|p| slug.contains(p)));
            let best = anywhere.or_else(|| {
                ours.iter()
                    .filter(|r| !r.slug_prefix.starts_with('*') && slug.starts_with(&r.slug_prefix))
                    .max_by_key(|r| r.slug_prefix.len())
            })?;
            matches!(best.kind.as_str(), "sail" | "motorsailer" | "check").then(|| (u, best.kind.clone()))
        })
        .collect())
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
    fn sail_kept_power_dropped() {
        let rules = vec![rule("hinckley-bermuda", "sail"), rule("little-harbor-", "motorsailer"),
                         rule("little-harbor-whisperjet", "exclude"), rule("lyman-morse", "check"), rule("*-express-", "exclude")];
        let site = Url::parse("https://hinckleybrokerage.com").unwrap();
        let u = |s: &str| Url::parse(&format!("https://hinckleybrokerage.com/yachts-for-sale/{s}/")).unwrap();
        let got = filter(&rules, &site, vec![
            u("hinckley-bermuda-40-1967-10336485"),
            u("grand-banks-54-2003-10360814"),
            u("little-harbor-whisperjet-38-2004-1"),
            u("little-harbor-58-1990-2"),
            u("lyman-morse-38-express-2005-3"),
            u("lyman-morse-seguin-52-2004-4"),
        ]).unwrap();
        let kinds: Vec<(&str, &str)> = got.iter().map(|(u, k)| (u.path(), k.as_str())).collect();
        assert_eq!(kinds, vec![
            ("/yachts-for-sale/hinckley-bermuda-40-1967-10336485/", "sail"),
            ("/yachts-for-sale/little-harbor-58-1990-2/", "motorsailer"),
            ("/yachts-for-sale/lyman-morse-seguin-52-2004-4/", "check"),
        ]);
    }

    #[test]
    fn unknown_site_refused() {
        let site = Url::parse("https://example.com").unwrap();
        assert!(filter(&[rule("x", "sail")], &site, vec![]).is_err());
    }
}
