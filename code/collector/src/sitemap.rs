//! Sitemap reader: follows a sitemap index to its child sitemaps and returns page URLs.
use crate::fetch::Polite;
use anyhow::Result;
use url::Url;

pub async fn urls(fetch: &mut Polite, index: &Url, child_filter: &str) -> Result<Vec<Url>> {
    let idx = fetch.get(index).await?;
    let mut out = vec![];
    for child in locs(&idx.body)?.into_iter().filter(|u| u.as_str().contains(child_filter)) {
        let page = fetch.get(&child).await?;
        out.extend(locs(&page.body)?);
    }
    Ok(out)
}

fn locs(xml: &[u8]) -> Result<Vec<Url>> {
    let text = String::from_utf8_lossy(xml);
    let doc = roxmltree::Document::parse(&text)?;
    Ok(doc
        .descendants()
        .filter(|n| n.has_tag_name("loc"))
        .filter_map(|n| n.text().and_then(|t| Url::parse(t.trim()).ok()))
        .collect())
}
