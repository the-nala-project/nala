//! Policy gate (decisions 33-35, 39): the collector refuses any site that is not
//! YELLOW_OK or GREEN_LICENSED in data/site_policy.csv. This rule lives in code, not in memory.
use anyhow::{Context, Result, bail};
use serde::Deserialize;
use url::Url;

#[derive(Debug, Deserialize)]
pub struct SitePolicy {
    pub firm: String,
    pub website: String,
    pub checked_on: String,
    pub verdict: String,
}

pub fn load(path: &str) -> Result<Vec<SitePolicy>> {
    let mut rdr = csv::Reader::from_path(path).with_context(|| format!("reading {path}"))?;
    Ok(rdr.deserialize().collect::<Result<_, _>>()?)
}

/// Returns the policy row that allows `target`, or an error explaining why not.
pub fn check<'a>(policies: &'a [SitePolicy], target: &Url) -> Result<&'a SitePolicy> {
    let host = target.host_str().unwrap_or_default().trim_start_matches("www.");
    let row = policies
        .iter()
        .find(|p| {
            Url::parse(&p.website)
                .ok()
                .and_then(|u| u.host_str().map(|h| h.trim_start_matches("www.") == host))
                .unwrap_or(false)
        })
        .with_context(|| format!("{host} has no site-policy verdict: run tools/site_policy_check.py and get Bernard's OK first"))?;
    match row.verdict.as_str() {
        "YELLOW_OK" | "GREEN_LICENSED" => Ok(row),
        v => bail!("{host} verdict is {v}: automated collection is not allowed"),
    }
    // TODO(90-day rule): refuse if checked_on is older than 90 days.
}
