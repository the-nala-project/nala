//! Polite fetcher: our bot name, one request at a time, a delay between requests
//! (2 s, or the site's Crawl-delay if longer), and robots.txt Disallow rules honored
//! (prefix match with `*` wildcards and `$` end anchors) for User-agent: * or NalaProjectBot.
use anyhow::Result;
use sha2::{Digest, Sha256};
use std::time::Duration;
use url::Url;

pub const USER_AGENT: &str = "NalaProjectBot/0.1 (+https://github.com/the-nala-project; research; polite)";
pub const DELAY: Duration = Duration::from_secs(2);

pub struct Page {
    pub url: Url,
    pub status: u16,
    pub body: Vec<u8>,
    pub sha256: String,
}

pub struct Polite {
    client: reqwest::Client,
    disallow: Vec<String>,
    delay: Duration,
    first: bool,
    /// `Sitemap:` lines from robots.txt (they apply to every user agent)
    pub sitemaps: Vec<Url>,
}

impl Polite {
    pub async fn new(site: &Url) -> Result<Self> {
        let client = reqwest::Client::builder().user_agent(USER_AGENT).timeout(Duration::from_secs(30)).build()?;
        let robots = client.get(site.join("/robots.txt")?).send().await?.text().await.unwrap_or_default();
        let rules = parse_robots(&robots);
        let delay = rules.crawl_delay.map_or(DELAY, |s| DELAY.max(Duration::from_secs(s)));
        Ok(Self { client, disallow: rules.disallow, delay, first: true, sitemaps: rules.sitemaps })
    }

    pub async fn get(&mut self, url: &Url) -> Result<Page> {
        let target = match url.query() { Some(q) => format!("{}?{q}", url.path()), None => url.path().to_string() };
        if self.disallow.iter().any(|d| !d.is_empty() && robots_match(d, &target)) {
            anyhow::bail!("robots.txt disallows {url}");
        }
        if !self.first {
            tokio::time::sleep(self.delay).await;
        }
        self.first = false;
        let resp = self.client.get(url.clone()).send().await?;
        let status = resp.status().as_u16();
        let body = resp.bytes().await?.to_vec();
        let sha256 = hex::encode(Sha256::digest(&body));
        Ok(Page { url: url.clone(), status, body, sha256 })
    }
}

struct Robots {
    disallow: Vec<String>,
    crawl_delay: Option<u64>,
    sitemaps: Vec<Url>,
}

/// Reads the rules for `*` or NalaProjectBot. A Crawl-delay before any User-agent line
/// (seen on mysticseaport.org) is treated as applying to everyone.
fn parse_robots(txt: &str) -> Robots {
    let mut ours = false;
    let mut seen_ua = false;
    let mut out = Robots { disallow: vec![], crawl_delay: None, sitemaps: vec![] };
    for line in txt.lines().map(|l| l.split('#').next().unwrap_or("").trim()) {
        let Some((key, val)) = line.split_once(':') else { continue };
        let (key, val) = (key.trim().to_ascii_lowercase(), val.trim());
        match key.as_str() {
            "user-agent" => {
                seen_ua = true;
                ours = val == "*" || val.eq_ignore_ascii_case("NalaProjectBot");
            }
            "disallow" if ours => out.disallow.push(val.to_string()),
            "sitemap" => {
                if let Ok(u) = Url::parse(val) { out.sitemaps.push(u); }
            }
            "crawl-delay" if ours || !seen_ua => {
                if let Ok(secs) = val.parse::<f64>() {
                    let secs = secs.ceil() as u64;
                    out.crawl_delay = Some(out.crawl_delay.map_or(secs, |d| d.max(secs)));
                }
            }
            _ => {}
        }
    }
    out
}

/// robots.txt pattern match: prefix match, `*` = any run of characters, trailing `$` = end of path.
fn robots_match(pattern: &str, path: &str) -> bool {
    let (pat, anchored) = match pattern.strip_suffix('$') { Some(p) => (p, true), None => (pattern, false) };
    let parts: Vec<&str> = pat.split('*').collect();
    let mut pos = 0;
    for (i, part) in parts.iter().enumerate() {
        if i == 0 {
            if !path.starts_with(part) { return false; }
            pos = part.len();
        } else if let Some(found) = path[pos..].find(part) {
            pos += found + part.len();
        } else {
            return false;
        }
    }
    if anchored {
        // the last literal piece must end exactly at the end of the path
        parts.last().map_or(true, |last| last.is_empty() || path.ends_with(last)) && (parts.len() > 1 || pos == path.len())
    } else {
        true
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn wildcards_and_anchors() {
        assert!(robots_match("/repositories/*/tree/", "/repositories/2/tree/root"));
        assert!(!robots_match("/repositories/*/tree/", "/repositories/2/resources/9"));
        assert!(robots_match("/health$", "/health"));
        assert!(!robots_match("/health$", "/healthy"));
        assert!(robots_match("/wp-admin/", "/wp-admin/x"));
    }

    #[test]
    fn crawl_delay_for_us_and_global() {
        let mit = "User-agent: SiteimproveBot\nCrawl-delay: 120\n\nUser-agent: *\nCrawl-delay: 35\nDisallow: /oai\n";
        let r = parse_robots(mit);
        assert_eq!(r.crawl_delay, Some(35));
        assert_eq!(r.disallow, vec!["/oai"]);
        let mystic = "Crawl-delay: 10\nUser-agent: *\nDisallow:\n";
        assert_eq!(parse_robots(mystic).crawl_delay, Some(10));
        let sm = parse_robots("User-agent: *\nDisallow:\nSitemap: https://x.org/sitemap.xml\n");
        assert_eq!(sm.sitemaps.len(), 1);
    }
}
