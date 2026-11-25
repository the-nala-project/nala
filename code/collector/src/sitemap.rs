//! Sitemap reader. Finds a site's sitemap (explicit --sitemap, then robots.txt `Sitemap:` lines,
//! then /sitemap_index.xml and /sitemap.xml), follows sitemap indexes, and returns page URLs.
//! `filter` picks child sitemaps inside an index by file-name prefix (e.g. "inventory-sitemap" on WordPress/Yoast),
//! or page URLs when the sitemap is a single flat list (e.g. "yacht-profile" on Drupal).
use crate::fetch::Polite;
use anyhow::{bail, Result};
use url::Url;

/// Where to look, in order. The first candidate that returns a real sitemap wins.
pub fn candidates(site: &Url, explicit: Option<&Url>, from_robots: &[Url]) -> Result<Vec<Url>> {
    if let Some(u) = explicit {
        return Ok(vec![u.clone()]);
    }
    // only sitemaps on the same site: anything else would skip the site-policy gate
    let bare = |u: &Url| u.host_str().map(|h| h.trim_start_matches("www.").to_string());
    let mut out: Vec<Url> = from_robots.iter().filter(|u| bare(u) == bare(site)).cloned().collect();
    for path in ["/sitemap_index.xml", "/sitemap.xml"] {
        let u = site.join(path)?;
        if !out.contains(&u) { out.push(u); }
    }
    Ok(out)
}

pub async fn discover(fetch: &mut Polite, candidates: &[Url], filter: &str) -> Result<(Url, Vec<Url>)> {
    let mut tried = vec![];
    for c in candidates {
        match urls(fetch, c, filter, 0).await {
            Ok(found) => return Ok((c.clone(), found)),
            Err(e) => tried.push(format!("  {c}: {e}")),
        }
    }
    bail!("no usable sitemap found; tried:\n{}\n(pass --sitemap URL if the site keeps it elsewhere)", tried.join("\n"))
}

enum Kind { Index(Vec<Url>), UrlSet(Vec<Url>) }

async fn urls(fetch: &mut Polite, sitemap: &Url, filter: &str, depth: u8) -> Result<Vec<Url>> {
    let page = fetch.get(sitemap).await?;
    if !(200..300).contains(&page.status) {
        bail!("HTTP {}", page.status);
    }
    match parse(&page.body)? {
        Kind::UrlSet(locs) if depth == 0 => Ok(locs.into_iter().filter(|u| u.as_str().contains(filter)).collect()),
        Kind::UrlSet(locs) => Ok(locs),
        Kind::Index(children) if depth < 2 => {
            let mut out = vec![];
            // match the child sitemap's FILE NAME prefix, so "inventory-sitemap" does not pick up "sold-inventory-sitemap"
            let picks = |u: &Url| u.path_segments().and_then(|mut s| s.next_back()).is_some_and(|f| f.starts_with(filter));
            for child in children.into_iter().filter(|u| picks(u)) {
                out.extend(Box::pin(urls(fetch, &child, filter, depth + 1)).await?);
            }
            Ok(out)
        }
        Kind::Index(_) => bail!("sitemap indexes nested too deep at {sitemap}"),
    }
}

fn parse(xml: &[u8]) -> Result<Kind> {
    let text = String::from_utf8_lossy(xml);
    let head = text.trim_start();
    if head.get(..200).unwrap_or(head).to_ascii_lowercase().contains("<html") {
        bail!("got an HTML page, not a sitemap");
    }
    let doc = roxmltree::Document::parse(&text).map_err(|e| anyhow::anyhow!("not valid sitemap XML ({e})"))?;
    let locs = doc
        .descendants()
        .filter(|n| n.has_tag_name("loc"))
        .filter_map(|n| n.text().and_then(|t| Url::parse(t.trim()).ok()))
        .collect();
    match doc.root_element().tag_name().name() {
        "sitemapindex" => Ok(Kind::Index(locs)),
        "urlset" => Ok(Kind::UrlSet(locs)),
        other => bail!("unexpected root element <{other}>"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn index_vs_urlset_vs_html() {
        let idx = br#"<?xml version="1.0"?><sitemapindex xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"><sitemap><loc>https://x.org/inventory-sitemap1.xml</loc></sitemap></sitemapindex>"#;
        assert!(matches!(parse(idx).unwrap(), Kind::Index(v) if v.len() == 1));
        let set = br#"<?xml version="1.0"?><urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"><url><loc>https://x.org/yacht-profile/actaea</loc></url></urlset>"#;
        assert!(matches!(parse(set).unwrap(), Kind::UrlSet(v) if v.len() == 1));
        assert!(parse(b"<!DOCTYPE html><html><body>Not found</body></html>").is_err());
    }

    #[test]
    fn candidate_order() {
        let site = Url::parse("https://x.org").unwrap();
        let robots = vec![Url::parse("https://x.org/sitemap.xml").unwrap()];
        let c = candidates(&site, None, &robots).unwrap();
        assert_eq!(c.iter().map(|u| u.path()).collect::<Vec<_>>(), vec!["/sitemap.xml", "/sitemap_index.xml"]);
    }
}
