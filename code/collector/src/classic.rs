//! Brokers of one-offs (Claude's file; BJ Dec 16 2026): Brooklin Boat Yard, Sandeman, Artisan Boatworks, Concordia.
//! Their boats are mostly custom, so the builder scope rules do not apply. One small reader per page layout, then BJ's rules:
//!   Brooklin   everything they list; whatever trips a rule goes to the curation list with the reason
//!   Sandeman   asking price of $200,000 or more AND 35 ft or more, both together ("for now")
//!   Artisan    the same two rules
//!   Concordia  Concordia yawls always, at any price and also when sold; the rest by the same two rules
//! A figure the page does not give is never guessed: the boat goes to the curation list. Nothing is dropped without a printed reason.

use crate::admit::{self, Verdict};
use crate::generic::{items, json_ld, length_ft, lines, money, weight_lb};
use crate::listing::Listing;
use crate::scope;
use crate::sites::{site_for, Site};
use anyhow::Result;
use regex::Regex;
use rust_decimal::{prelude::ToPrimitive, Decimal};
use url::Url;

pub const MIN_USD: f64 = 200_000.0;
/// European Central Bank, Dec 15 2026. Within CLOSE of the line the boat goes to the curation list, so the exact day does not matter
const USD_PER_EUR: f64 = 1.07;
const USD_PER_GBP: f64 = 1.28;
const CLOSE: f64 = 0.05;

#[derive(Debug, PartialEq)]
pub enum Judgment {
    Take,
    /// Loaded, with the reasons shown to the curator
    Review(Vec<String>),
    Skip(String),
}

impl From<Judgment> for Verdict {
    fn from(j: Judgment) -> Verdict {
        match j {
            Judgment::Take => Verdict::Pass,
            Judgment::Review(why) => Verdict::Review(why.join("; ")),
            Judgment::Skip(why) => Verdict::Fail(why),
        }
    }
}

/// Which addresses to read: for these sites every listing page, for all others the builder scope rules
pub fn in_scope(rules: &[scope::Rule], site: &Url, all: Vec<Url>) -> Result<Vec<(Url, String)>> {
    match site_for(site.host_str().unwrap_or("")).filter(|s| !s.mode.is_empty()) {
        Some(s) => Ok(all.into_iter().filter(|u| is_listing(s, u)).map(|u| (u, "check".to_string())).collect()),
        None => scope::filter(rules, site, all),
    }
}

fn is_listing(site: &Site, u: &Url) -> bool {
    site.listing_path.split('|').any(|p| u.path().find(p).is_some_and(|i| u.path()[i + p.len()..].trim_matches('/').len() > 1))
}

pub fn parse(site: &Site, url: &Url, html: &str) -> Option<Listing> {
    if !is_listing(site, url) { return None; }
    let mut l = match site.mode {
        "brooklin" => brooklin(html),
        "sandeman" => sandeman(html),
        "artisan" => artisan(html),
        _ => concordia(url, html),
    }?;
    l.source_url = url.to_string();
    if let Some(m) = yawl(&l) {
        l.make = Some("Concordia".into());
        l.model = Some(m);
    }
    Some(l)
}

/// "39", "41", or "Yawl" when the page does not say which of the two
fn yawl(l: &Listing) -> Option<String> {
    let t = format!("{} {}", l.make.as_deref().unwrap_or(""), l.model.as_deref().unwrap_or("")).to_lowercase();
    if !t.contains("concordia") { return None; }
    if t.contains("concordia 41") { return Some("41".into()); }
    if t.contains("concordia 39") { return Some("39".into()); }
    t.contains("concordia yawl").then(|| "Yawl".into())
}

pub fn usd(l: &Listing) -> Option<f64> {
    let p = l.asking_price.as_ref()?.to_f64()?;
    Some(p * match l.price_currency.as_deref() { Some("EUR") => USD_PER_EUR, Some("GBP") => USD_PER_GBP, _ => 1.0 })
}

pub fn judge(mode: &str, l: &Listing) -> Judgment {
    let keep_all = mode == "brooklin";
    let sold = l.availability.as_deref() == Some("SoldOut");
    if l.make.as_deref() == Some("Concordia") {
        let mut why = vec![];
        if l.model.as_deref() == Some("Yawl") { why.push("a Concordia yawl, but the page does not say 39 or 41".to_string()); }
        if sold { why.push("sold: kept for the record, not for sale".to_string()); }
        return if why.is_empty() { Judgment::Take } else { Judgment::Review(why) };
    }
    let text = format!("{} {}", l.make.as_deref().unwrap_or(""), l.model.as_deref().unwrap_or("")).to_lowercase();
    if !keep_all && ["dinghy", "rib ", "inflatable", "tender"].iter().any(|w| format!("{text} ").contains(w)) {
        return Judgment::Skip("a dinghy or tender".into());
    }
    let (mut out, mut ask) = (vec![], vec![]); // out = breaks a rule; ask = the page does not settle it
    if sold { out.push("sold".to_string()); }
    if let Some(b) = admit::BANNED_BRANDS.iter().find(|b| has_words(&text, b)) { out.push(format!("banned brand: {b}")); }
    // BJ: nothing built in mainland China; Cheoy Lee kept off on purpose. Judged by the yard, so a China word is his call
    let yard = format!("{text} {} {}", l.builder.as_deref().unwrap_or(""), l.location.as_deref().unwrap_or("")).to_lowercase();
    if has_words(&yard, "cheoy lee") { out.push("Cheoy Lee".into()); }
    if ["china", "shanghai", "zhuhai", "xiamen", "qingdao", "hong kong"].iter().any(|w| has_words(&yard, w)) { ask.push("the page names China or Hong Kong: check the yard".into()); }
    if let Verdict::Fail(w) = admit::center_console_check(l) { out.push(w); }
    match admit::loa_check(l) {
        Verdict::Fail(w) => out.push(w),
        Verdict::Review(w) => ask.push(w),
        _ => {}
    }
    match usd(l) {
        None => ask.push("no asking price on the page".into()),
        Some(p) if (p / MIN_USD - 1.0).abs() < CLOSE && l.price_currency.as_deref() != Some("USD") => {
            ask.push(format!("about ${} in dollars: too close to $200,000 to settle by exchange rate", commas(p)))
        }
        Some(p) if p < MIN_USD => out.push(format!("asking ${}, under $200,000", commas(p))),
        _ => {}
    }
    if l.make.is_none() { ask.push("no builder on the page".into()); }
    if !out.is_empty() && !keep_all { return Judgment::Skip(out.join("; ")); }
    out.extend(ask);
    if out.is_empty() { Judgment::Take } else { Judgment::Review(out) }
}

/// Whole words only: "Surfhunter" is not a Hunter
fn has_words(text: &str, words: &str) -> bool {
    Regex::new(&format!(r"(?i)\b{}\b", regex::escape(words))).is_ok_and(|r| r.is_match(text))
}

fn commas(p: f64) -> String {
    let n = p.round() as u64;
    if n < 1000 { n.to_string() } else { format!("{},{:03}", commas((n / 1000) as f64), n % 1000) }
}

fn some(s: &str) -> Option<String> {
    let t = s.trim();
    (!t.is_empty() && t != "-").then(|| t.to_string())
}

fn year(s: &str) -> Option<u16> {
    Regex::new(r"\b(1[89]\d\d|20\d\d)\b").ok()?.find(s)?.as_str().parse().ok()
}

/// 'length_ft' on the first figure only: `27'6" (with swim platform)`, `51 ft 5 in / 15.67 m`
fn feet(s: &str) -> Option<f64> {
    let t = s.replace(['’', '′'], "'").replace(['”', '″'], "\"").replace("feet", "ft").replace("inches", "in");
    let m = Regex::new(r#"^\D{0,3}(\d+(?:\.\d+)?)\s*(?:'|ft\.?|-ft)\s*(\d+(?:\.\d+)?)?"#).ok()?.captures(&t)?;
    let inches: f64 = m.get(2).and_then(|x| x.as_str().parse().ok()).filter(|i| *i < 12.0).unwrap_or(0.0);
    length_ft(&format!("{:.2}", m[1].parse::<f64>().ok()? + inches / 12.0))
}

/// Brooklin: everything is in the page's structured data. Name is "Madrigal — Sparkman & Stephens / Paul Luke Yawl"
fn brooklin(html: &str) -> Option<Listing> {
    let d = json_ld(html).iter().flat_map(items).find(|i| i["@type"] == "Product")?;
    let full = d["name"].as_str().unwrap_or("");
    let (name, kind) = full.split_once(" — ").unwrap_or((full, ""));
    let prop = |n: &str| d["additionalProperty"].as_array()?.iter().find(|p| p["name"] == n).and_then(|p| match &p["value"] {
        serde_json::Value::String(v) => some(v),
        serde_json::Value::Number(v) => some(&v.to_string()), // the year is a bare number on their pages
        _ => None,
    });
    let builder = d["manufacturer"]["name"].as_str().and_then(some);
    Some(Listing {
        boat_name: some(name), make: builder.clone(), builder, model: some(kind),
        year: prop("Year").as_deref().and_then(year),
        loa_ft: prop("Length").as_deref().and_then(feet),
        beam_ft: prop("Beam").as_deref().and_then(feet),
        draft_ft: prop("Draft").as_deref().and_then(feet),
        displacement_lb: prop("Displacement").as_deref().and_then(weight_lb),
        ballast_lb: prop("Ballast").as_deref().and_then(weight_lb),
        hull_material: prop("Hull Material"), designer: prop("Designer"),
        asking_price: d["offers"]["price"].as_f64().and_then(Decimal::from_f64_retain).map(|p| p.round_dp(2)).filter(|p| !p.is_zero()),
        price_currency: d["offers"]["priceCurrency"].as_str().map(str::to_string).or(Some("USD".into())),
        availability: d["offers"]["availability"].as_str().map(|a| a.rsplit('/').next().unwrap_or(a).to_string()),
        ..Default::default()
    })
}

/// Sandeman: label and value lines between "Specification" and the first "Download Specification"
/// (similar boats with their own labels follow further down)
fn sandeman(html: &str) -> Option<Listing> {
    let all = lines(html);
    let end = all.iter().position(|x| x == "Download Specification")?;
    let start = all[..end].iter().rposition(|x| x == "Specification")?;
    let b = &all[start + 1..end];
    const L: [&str; 13] = ["Designer", "Builder", "Date", "Length overall", "Length deck", "Length waterline", "Beam", "Draft",
        "Displacement", "Construction", "Engine", "Location", "Price"];
    let v = |k: &str| b.iter().position(|x| x == k).and_then(|i| b.get(i + 1)).filter(|x| !L.contains(&x.as_str())).and_then(|x| some(x));
    let price = v("Price").unwrap_or_default();
    let name = b.first().filter(|x| !L.contains(&x.as_str())).and_then(|x| some(x));
    let kind = b.get(1).filter(|x| !L.contains(&x.as_str())).cloned().unwrap_or_default();
    let (cur, p) = money(&price).map(|(c, p)| (Some(c.to_string()), Some(p))).unwrap_or((None, None));
    // "Abeking & Rasmussen 51 ft 80 sq m Seefahrtkreuzer Sloop 1936/2013": the words after the size say what she is
    let rig = Regex::new(r"(?i)^.*?\d+\s*ft\s*").ok()?.replace(&kind, "").to_string();
    let rig = Regex::new(r"\s*\d{4}(/\d{4})?.*$").ok()?.replace(&rig, "").to_string();
    let hull = v("Length deck").as_deref().and_then(feet);
    Some(Listing {
        boat_name: name, make: v("Builder"), builder: v("Builder"), designer: v("Designer"), model: some(&rig),
        year: v("Date").as_deref().and_then(year),
        loa_ft: hull.or_else(|| v("Length overall").as_deref().and_then(feet)), // "overall" counts a bowsprit: the deck is the boat
        beam_ft: v("Beam").as_deref().and_then(feet), draft_ft: v("Draft").as_deref().and_then(feet),
        displacement_lb: v("Displacement").as_deref().and_then(weight_lb), hull_material: v("Construction"), location: v("Location"),
        availability: Some(if price.to_lowercase().contains("sold") || kind.ends_with("Sold") { "SoldOut" } else { "InStock" }.into()),
        asking_price: p, price_currency: cur,
        ..Default::default()
    })
}

/// Artisan: NAME, "1958 Concordia Yawl", Status / Location / Price and their values; sizes only inside the text
fn artisan(html: &str) -> Option<Listing> {
    let all = lines(html);
    let b = &all[all.iter().position(|x| x == "All Brokerage Boats")? + 1..];
    let end = b.iter().position(|x| x == "Gallery").unwrap_or(b.len().min(200));
    let b = &b[..end];
    let k = b.iter().take(3).position(|x| x.get(..4).is_some_and(|y| y.parse::<u16>().is_ok()))?;
    let v = |n: &str| b.iter().position(|x| x == n).and_then(|i| b.get(i + 1)).and_then(|x| some(x));
    let words = b[k][4..].trim();
    let (custom, words) = match words.split_once(' ') { Some(("Custom" | "Classic", r)) => (true, r), _ => (false, words) };
    let text = b.join("\n").replace(['’', '′'], "'").replace(['”', '″'], "\"");
    let find = |labels: &str| -> Option<f64> {
        let re = Regex::new(&format!(r"(?im)(?:^|[\s(])(?:{labels}):?\s*([0-9][^\n]{{0,16}})")).ok()?;
        let hit = re.captures(&text)?;
        feet(&hit[1])
    };
    let (cur, p) = v("Price").and_then(|x| money(&x)).map(|(c, p)| (Some(c.to_string()), Some(p))).unwrap_or((None, None));
    let make = if words.starts_with("Herreshoff") { Some("Herreshoff".to_string()) }
        else if custom || words.contains("Concordia") { None }
        else { words.split(' ').next().and_then(some) };
    let status = v("Status").unwrap_or_default().to_lowercase();
    Some(Listing {
        boat_name: (k > 0).then(|| b[0].clone()), year: b[k][..4].parse().ok(),
        make, model: some(words), location: v("Location"),
        loa_ft: find("length on deck|LOD").or_else(|| find("LOA|length overall")),
        beam_ft: find("beam"), draft_ft: find("draft"),
        asking_price: p, price_currency: cur,
        availability: Some(if status.contains("sold") { "SoldOut" } else { "InStock" }.into()),
        ..Default::default()
    })
}

/// Concordia: the page title says what she is and whether she is sold; the price is the first one in the text
fn concordia(url: &Url, html: &str) -> Option<Listing> {
    let t = Regex::new(r"(?s)<title>(.*?)</title>").ok()?.captures(html)?[1].replace("&mdash;", "—").replace("&amp;", "&").replace("&#39;", "'");
    let t = t.split(" — ").next().unwrap_or("").trim().to_string();
    let slug = scope::slug_of(url).replace('-', " ");
    if t.contains("Multiple Available") { return None; }
    let sold = t.to_uppercase().starts_with("SOLD");
    let words = Regex::new(r"(?i)^(sold|for sale):\s*").ok()?.replace(&t, "").to_string();
    let words = words.trim_end_matches("For Sale").trim().to_string();
    let y = year(&words).or_else(|| year(&slug));
    let words = y.map_or(words.clone(), |y| words.replacen(&y.to_string(), "", 1)).trim().to_string();
    let money_re = Regex::new(r"\$\s?[\d,]{5,}").ok()?;
    let price = lines(html).iter().find_map(|x| money_re.find(x).and_then(|m| money(m.as_str())));
    let mut l = Listing {
        year: y, asking_price: price.as_ref().map(|p| p.1), price_currency: price.map(|p| p.0.to_string()),
        availability: Some(if sold { "SoldOut" } else { "InStock" }.into()),
        ..Default::default()
    };
    let both = format!("{words} {slug}").to_lowercase();
    if both.contains("concordia") && (both.contains("yawl") || both.contains("concordia 39") || both.contains("concordia 41")) {
        let size = if both.contains("concordia 41") { "41" } else if both.contains("concordia 39") { "39" } else { "Yawl" };
        l.make = Some("Concordia".into());
        l.model = Some(format!("Concordia {size}"));
        // the name is what is left of the title, else of the address ("1957-concordia-41-firefly-2bere")
        let extra = Regex::new(r"(?i)\b(concordia|yawl|sold|for|sale|restored|refinished|[a-z0-9]*\d[a-z0-9]*)\b|[&—-]").ok()?;
        let left = |t: &str| some(&extra.replace_all(t, " ").split_whitespace().collect::<Vec<_>>().join(" ").to_uppercase());
        l.boat_name = left(&words).or_else(|| left(&slug));
        return Some(l);
    }
    l.make = words.split(' ').next().and_then(some);
    l.model = words.split_once(' ').and_then(|(_, m)| some(m));
    l.loa_ft = None;
    Some(l)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn read(host: &str, path: &str, html: &str) -> (Listing, Judgment) {
        let site = site_for(host).expect("data/broker_sites.csv");
        let l = parse(&site, &Url::parse(&format!("https://{host}{path}")).unwrap(), html).expect("a listing");
        let j = judge(site.mode, &l);
        (l, j)
    }
    fn in_repo() { std::env::set_current_dir(concat!(env!("CARGO_MANIFEST_DIR"), "/../..")).unwrap(); }

    #[test]
    fn brooklin_drops_nothing() {
        in_repo();
        let page = |price: &str, len: &str| format!(r#"<script type="application/ld+json">{{"@type":"Product","name":"Susan — Brion Rieff 34 Sloop","manufacturer":{{"name":"Brion Rieff"}},
            "additionalProperty":[{{"name":"Year","value":2023}},{{"name":"Length","value":"{len}"}}],"offers":{{"price":{price},"priceCurrency":"USD","availability":"https://schema.org/InStock"}}}}</script>"#);
        let (l, j) = read("brokerage.brooklinboatyard.com", "/sail/susan/", &page("350000", "33'9\\\""));
        assert_eq!((l.boat_name.as_deref(), l.loa_ft, l.year), (Some("Susan"), Some(33.75), Some(2023)));
        assert!(matches!(j, Judgment::Review(w) if w.len() == 1 && w[0].contains("under 35")));
        assert_eq!(read("brokerage.brooklinboatyard.com", "/sail/x1/", &page("450000", "48'")).1, Judgment::Take);
        assert!(matches!(read("brokerage.brooklinboatyard.com", "/sail/x1/", &page("4000", "48'")).1, Judgment::Review(_)));
    }

    #[test]
    fn sandeman_needs_both_figures() {
        in_repo();
        let page = |deck: &str, price: &str| format!("<p>Specification</p><p>UNDINE</p><p>Fife 60 ft Gaff Cutter 1895/2025</p><p>Builder</p><p>Fife, Fairlie</p><p>Date</p><p>1895</p>\
            <p>Length overall</p><p>60 ft 0 in / 18.3 m</p><p>Length deck</p><p>{deck}</p><p>Displacement</p><p>34 Tonnes</p><p>Price</p><p>{price}</p><p>Download Specification</p>\
            <p>Specification</p><p>Price</p><p>GBP 1</p>");
        let go = |d: &str, p: &str| read("www.sandemanyachtcompany.co.uk", "/yacht/1/undine", &page(d, p));
        let (l, j) = go("51 ft 6 in / 15.7 m", "EUR 840,000");
        assert_eq!((l.loa_ft, l.model.as_deref(), l.displacement_lb), (Some(51.5), Some("Gaff Cutter"), Some(74957.0)));
        assert_eq!(j, Judgment::Take);
        assert!(matches!(go("34 ft 0 in / 10.3 m", "EUR 840,000").1, Judgment::Skip(_)));
        assert!(matches!(go("51 ft 6 in", "GBP 100,000").1, Judgment::Skip(_)));
        assert!(matches!(go("51 ft 6 in", "GBP 157,000").1, Judgment::Review(_))); // about $201,000
        assert!(matches!(go("51 ft 6 in", "Price on application").1, Judgment::Review(_)));
        assert!(matches!(go("51 ft 6 in", "Sold").1, Judgment::Skip(_)));
    }

    #[test]
    fn concordia_yawls_always_in() {
        in_repo();
        let go = |path: &str, title: &str| read("www.concordiaboats.com", path, &format!("<title>{title} &mdash; Concordia Company</title><p>Asking $76,000</p>"));
        let (l, j) = go("/brokerage/1959-concordia-39-yawl-swift", "1959 Concordia 39 Yawl SWIFT");
        assert_eq!((l.make.as_deref(), l.model.as_deref(), l.boat_name.as_deref(), l.year), (Some("Concordia"), Some("39"), Some("SWIFT"), Some(1959)));
        assert_eq!(j, Judgment::Take);
        assert!(matches!(go("/brokerage/winnie", "SOLD: 1952 Concordia 39 Yawl - WINNIE").1, Judgment::Review(_)));
        assert!(matches!(go("/brokerage/julie", "FOR SALE: Bristol 35.5C").1, Judgment::Skip(_)));
        assert!(matches!(go("/brokerage/h25", "2007 Hunt Surfhunter 25").1, Judgment::Skip(w) if !w.contains("banned")));
    }
}
