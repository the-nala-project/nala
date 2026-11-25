//! Polite fetcher: our bot name, one request at a time, a fixed delay between requests,
//! and robots.txt honored (simple Disallow prefix check for User-agent: *).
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
    first: bool,
}

impl Polite {
    pub async fn new(site: &Url) -> Result<Self> {
        let client = reqwest::Client::builder().user_agent(USER_AGENT).timeout(Duration::from_secs(30)).build()?;
        let robots = client.get(site.join("/robots.txt")?).send().await?.text().await.unwrap_or_default();
        Ok(Self { client, disallow: parse_robots(&robots), first: true })
    }

    pub async fn get(&mut self, url: &Url) -> Result<Page> {
        if self.disallow.iter().any(|d| !d.is_empty() && url.path().starts_with(d.as_str())) {
            anyhow::bail!("robots.txt disallows {url}");
        }
        if !self.first {
            tokio::time::sleep(DELAY).await;
        }
        self.first = false;
        let resp = self.client.get(url.clone()).send().await?;
        let status = resp.status().as_u16();
        let body = resp.bytes().await?.to_vec();
        let sha256 = hex::encode(Sha256::digest(&body));
        Ok(Page { url: url.clone(), status, body, sha256 })
    }
}

fn parse_robots(txt: &str) -> Vec<String> {
    let mut ours = false;
    let mut out = vec![];
    for line in txt.lines().map(|l| l.split('#').next().unwrap_or("").trim()) {
        if let Some(ua) = line.strip_prefix("User-agent:").or(line.strip_prefix("user-agent:")) {
            let ua = ua.trim();
            ours = ua == "*" || ua.eq_ignore_ascii_case("NalaProjectBot");
        } else if ours {
            if let Some(p) = line.strip_prefix("Disallow:").or(line.strip_prefix("disallow:")) {
                out.push(p.trim().to_string());
            }
        }
    }
    out
}
