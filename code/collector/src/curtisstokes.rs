//! Curtis Stokes & Associates adapter (Claude's file). Fills the same `Listing` as BJ's Hinckley parser.
//!
//! Page layout (checked on saved pages, Nov 27, 2026):
//!   JSON-LD Product (live listings only): brand.name = make, model, productionDate = year, offers.price/priceCurrency/
//!     availability, name = "1980 Nautor Swan 371 — Flying Tiger" (boat name after the dash), additionalProperty Location
//!   Spec list: <dt>Length</dt><dd>40'</dd> <dt>Draft</dt><dd>8' 9"</dd> <dt>Year</dt> <dt>Type</dt><dd>Sail</dd> <dt>Hull</dt> ...
//!     After it comes a "similar boats" strip with OTHER boats' Length / Lying / Asking: we stop at the first "Lying".
//!   Sold listings have no Product block: make/model then come from the URL slug.
//! Power boats ("Type: Power") are dropped here, which settles builders that made both (Sabre, Hinckley).

use crate::listing::Listing;
use anyhow::Result;
use serde_json::Value;
use url::Url;

/// Makes whose names are two words in a slug ("little-harbor-53" is Little Harbor, not Little)
const MULTIWORD: [(&str, &str); 9] = [
    ("little-harbor", "Little Harbor"), ("nautor-swan", "Nautor Swan"), ("lyman-morse", "Lyman-Morse"),
    ("palmer-johnson", "Palmer Johnson"), ("van-de-stadt", "Van de Stadt"), ("pacific-seacraft", "Pacific Seacraft"),
    ("island-packet", "Island Packet"), ("hank-hinckley", "Hank Hinckley"), ("brooklin-boat-yard", "Brooklin Boat Yard"),
];

pub fn parse(url: &Url, page: &str) -> Result<Option<Listing>> {
    if !url.path().starts_with("/listings/") {
        return Ok(None);
    }
    let slug = url.path().trim_end_matches('/').rsplit('/').next().unwrap_or("");
    let specs = specs(page);
    let get = |k: &str| specs.iter().find(|(n, _)| n.eq_ignore_ascii_case(k)).map(|(_, v)| v.clone());
    // power boats are out (BJ's rule): the page says so outright
    if get("Type").map(|t| t.eq_ignore_ascii_case("power")).unwrap_or(false) {
        return Ok(None);
    }
    let mut l = Listing { source_url: url.to_string(), ..Default::default() };
    l.yachtbroker_id = slug.rsplit('-').next().filter(|id| id.chars().all(|c| c.is_ascii_digit())).map(str::to_string);
    l.loa_ft = get("Length").as_deref().and_then(feet_inches);
    l.beam_ft = get("Beam").as_deref().and_then(feet_inches);
    l.draft_ft = get("Draft").as_deref().and_then(feet_inches);
    l.hull_material = get("Hull");
    l.year = get("Year").and_then(|y| y.parse().ok());

    if let Some(p) = product(page) {
        l.make = p["brand"]["name"].as_str().map(str::to_string);
        l.model = p["model"].as_str().map(str::to_string);
        if l.year.is_none() {
            l.year = p["productionDate"].as_str().and_then(|y| y.parse().ok());
        }
        l.boat_name = p["name"].as_str().and_then(|n| n.split_once(" — ")).map(|(_, b)| b.trim().to_string()).filter(|b| !b.is_empty());
        let offer = &p["offers"];
        l.asking_price = offer["price"].as_f64().and_then(|v| rust_decimal::Decimal::from_f64_retain(v)).map(|d| d.round_dp(2));
        l.price_currency = offer["priceCurrency"].as_str().map(str::to_string);
        l.availability = offer["availability"].as_str().map(|a| a.rsplit('/').next().unwrap_or(a).to_string());
        l.location = p["additionalProperty"].as_array().and_then(|a| {
            a.iter().find(|x| x["name"] == "Location").and_then(|x| x["value"].as_str()).map(str::to_string)
        });
    }
    // sold pages (no Product block): make/model from the slug "1971-hinckley-bermuda-40-mk-ii-40-2765775"
    // anything the structured data left blank comes from the page address
    if l.make.is_none() || l.model.as_deref().map(str::is_empty).unwrap_or(true) {
        let (make, model) = from_slug(slug);
        if l.make.is_none() {
            l.make = make;
        }
        if l.model.as_deref().map(str::is_empty).unwrap_or(true) {
            l.model = model;
        }
    }
    if page.contains("l-sold-label") && l.availability.is_none() {
        l.availability = Some("SoldOut".into());
    }
    if l.year.is_none() {
        l.year = slug.get(..4).and_then(|y| y.parse().ok());
    }
    Ok(Some(l))
}

/// The JSON-LD block of type Product, if the page has one
fn product(page: &str) -> Option<Value> {
    let mut rest = page;
    while let Some(i) = rest.find("<script type=\"application/ld+json\">") {
        let after = &rest[i + 35..];
        let end = after.find("</script>")?;
        if let Ok(v) = serde_json::from_str::<Value>(&after[..end]) {
            if v["@type"] == "Product" {
                return Some(v);
            }
        }
        rest = &after[end..];
    }
    None
}

/// This boat's <dt>/<dd> pairs, stopping before the "similar boats" strip (its first "Lying")
fn specs(page: &str) -> Vec<(String, String)> {
    let stop = page.find("<dt>Lying</dt>").unwrap_or(page.len());
    let body = &page[..stop];
    let mut out = Vec::new();
    let mut rest = body;
    while let Some(i) = rest.find("<dt") {
        let Some(a) = rest[i..].find('>') else { break };
        let Some(b) = rest[i + a..].find("</dt>") else { break };
        let name = clean(&rest[i + a + 1..i + a + b]);
        let tail = &rest[i + a + b..];
        let Some(c) = tail.find("<dd") else { break };
        let Some(d) = tail[c..].find('>') else { break };
        let Some(e) = tail[c + d..].find("</dd>") else { break };
        let value = clean(&tail[c + d + 1..c + d + e]);
        if !out.iter().any(|(n, _): &(String, String)| n == &name) {
            out.push((name, value));
        }
        rest = &tail[c + d + e..];
    }
    out
}

fn clean(s: &str) -> String {
    let mut t = String::new();
    let mut tag = false;
    for ch in s.chars() {
        match ch {
            '<' => tag = true,
            '>' => tag = false,
            c if !tag => t.push(c),
            _ => {}
        }
    }
    t.replace("&#x27;", "'").replace("&quot;", "\"").replace("&amp;", "&").split_whitespace().collect::<Vec<_>>().join(" ")
}

/// "40'" -> 40.0, "8' 9\"" -> 8.75, "37 ft" -> 37.0
fn feet_inches(s: &str) -> Option<f64> {
    let t = s.replace("ft", "'").replace(' ', "");
    let (ft, rest) = match t.split_once('\'') {
        Some((f, r)) => (f.parse::<f64>().ok()?, r),
        None => (t.trim_end_matches('"').parse::<f64>().ok()?, ""),
    };
    let inches = rest.trim_end_matches('"').parse::<f64>().unwrap_or(0.0);
    Some(((ft + inches / 12.0) * 100.0).round() / 100.0)
}

/// "1971-hinckley-bermuda-40-mk-ii-40-2765775" -> (Hinckley, "Bermuda 40 Mk Ii")
fn from_slug(slug: &str) -> (Option<String>, Option<String>) {
    let mut parts: Vec<&str> = slug.split('-').collect();
    if parts.first().map(|p| p.len() == 4 && p.chars().all(|c| c.is_ascii_digit())).unwrap_or(false) {
        parts.remove(0);
    }
    // drop the trailing id, then a trailing length only if a model is still left ("sabre-34-2830039" keeps "34")
    if parts.last().map(|p| p.chars().all(|c| c.is_ascii_digit())).unwrap_or(false) {
        parts.pop();
    }
    if parts.len() > 2 && parts.last().map(|p| p.chars().all(|c| c.is_ascii_digit() || c == '.')).unwrap_or(false) {
        parts.pop();
    }
    let joined = parts.join("-");
    for (key, name) in MULTIWORD {
        if let Some(rest) = joined.strip_prefix(key) {
            return (Some(name.into()), Some(title(rest.trim_start_matches('-'))).filter(|m| !m.is_empty()));
        }
    }
    let make = parts.first().map(|m| title(m));
    let model = Some(title(&parts.get(1..).unwrap_or(&[]).join("-"))).filter(|m| !m.is_empty());
    (make, model)
}

fn title(s: &str) -> String {
    s.split('-').filter(|w| !w.is_empty()).map(|w| {
        let mut c = w.chars();
        c.next().map(|f| f.to_uppercase().collect::<String>() + c.as_str()).unwrap_or_default()
    }).collect::<Vec<_>>().join(" ")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn curtis_stokes_bits() {
        assert_eq!(feet_inches("40'"), Some(40.0));
        assert_eq!(feet_inches("8' 9\""), Some(8.75));
        assert_eq!(feet_inches("37 ft"), Some(37.0));
        let (m, model) = from_slug("1971-hinckley-bermuda-40-mk-ii-40-2765775");
        assert_eq!(m.as_deref(), Some("Hinckley"));
        assert_eq!(model.as_deref(), Some("Bermuda 40 Mk Ii"));
        let (m, model) = from_slug("1988-sabre-34-2830039");
        assert_eq!((m.as_deref(), model.as_deref()), (Some("Sabre"), Some("34")));
        let (m, model) = from_slug("1990-little-harbor-53-53-2860001");
        assert_eq!(m.as_deref(), Some("Little Harbor"));
        assert_eq!(model.as_deref(), Some("53"));
    }
}
