//! BERNARD'S FILE: the listing struct and the parser. This is the real engineering.
//!
//! Goal: turn one raw listing page (bronze) into facts that become PROPOSED claims.
//! Rules (ADMISSION_STANDARD.md, decision 33): facts only. No photos, no broker prose,
//! no owner names, no prices stored as truth (asking price is a dated listing fact).

use scraper::{Html, Selector};
use serde_json::Value;
#[derive(Debug, Default, serde::Serialize)]
pub struct Listing {
    pub source_url: String,
    pub yachtbroker_id: Option<String>,
    pub year: Option<u16>,
    // from JSON-LD
    pub make: Option<String>,
    pub model: Option<String>,
    pub boat_name: Option<String>,
    pub asking_price: Option<rust_decimal::Decimal>,
    pub price_currency: Option<String>,
    pub availability: Option<String>,
    // from the specs grid
    pub loa_ft: Option<f64>,
    pub beam_ft: Option<f64>,
    pub draft_ft: Option<f64>,
    pub hull_material: Option<String>,
    // from the overview list
    pub builder: Option<String>,
    pub designer: Option<String>,
    pub location: Option<String>,
    pub ballast_lb: Option<f64>,
    pub displacement_lb: Option<f64>,
}
// PARSER
pub fn parse(url: &url::Url, html: &str) -> anyhow::Result<Option<Listing>> {
    // 1. the last non-empty part of the path is the slug: "morris-m36-2005-10378580"
    let Some(slug) = url
        .path_segments()
        .and_then(|s| s.filter(|p| !p.is_empty()).last())
    else {
        return Ok(None);
    };

    let parts: Vec<&str> = slug.split('-').collect();

    let mut listing = Listing {
        source_url: url.to_string(),
        ..Default::default()
    };

    listing.yachtbroker_id = parts
        .last()
        .filter(|p| p.chars().all(|c| c.is_ascii_digit()))
        .map(|p| p.to_string());

    listing.year = parts
        .iter()
        .rev()
        .nth(1)
        .and_then(|p| p.parse::<u16>().ok());
    // 3. JSON-LD: make, model, name, price
    let doc = Html::parse_document(html);
    if let Some(p) = product_json(&doc) {
        listing.make = text_at(&p, &["brand", "name"]);
        listing.model = text_at(&p, &["offers", "category"]);
        listing.boat_name = text_at(&p, &["offers", "name"]);
        listing.price_currency = text_at(&p, &["offers", "priceCurrency"]);
        listing.availability = text_at(&p, &["offers", "availability"]);
        listing.location = text_at(&p, &["offers", "availableAtOrFrom", "name"]);
        listing.asking_price =
            text_at(&p, &["offers", "price"]).and_then(|s| s.parse::<rust_decimal::Decimal>().ok());
    }
    // 3. Specs grid + overview list: (label, value) pairs
    for (label, value) in label_pairs(&doc) {
        match label.as_str() {
            "length" => listing.loa_ft = number(&value, "ft"),
            "beam" => listing.beam_ft = number(&value, "ft"),
            "max draft" => listing.draft_ft = number(&value, "ft"),
            "material" => listing.hull_material = Some(value),
            "builder" => listing.builder = Some(value),
            "designer" => listing.designer = Some(value),
            "ballast weight" => listing.ballast_lb = number(&value, "lb"),
            "displacement measure" => listing.displacement_lb = number(&value, "lb"),
            _ => {}
        }
    }
    Ok(Some(listing))
}
// Find the JSON-LD item whose @type is "Product"
fn product_json(doc: &Html) -> Option<Value> {
    let sel = Selector::parse(r#"script[type="application/ld+json"]"#).ok()?;
    for script in doc.select(&sel) {
        let text: String = script.text().collect();
        let Ok(json) = serde_json::from_str::<Value>(&text) else {
            continue;
        };
        let items = match json.get("@graph").and_then(|g| g.as_array()) {
            Some(graph) => graph.clone(),
            None => vec![json],
        };
        for item in items {
            if item["@type"] == "Product" {
                return Some(item);
            }
        }
    }
    None
}
// Walk a path of keys and return the text at the end
fn text_at(v: &Value, path: &[&str]) -> Option<String> {
    let mut cur = v;
    for key in path {
        cur = cur.get(*key)?;
    }
    cur.as_str().map(|s| s.to_string())
}
// Collect (label, value) pairs from the specs grid and the overview lists
fn label_pairs(doc: &Html) -> Vec<(String, String)> {
    let mut pairs = Vec::new();

    // specs grid: <div class="specs-item"> label + data </div>
    let item = Selector::parse(".specs-item").unwrap();
    let label = Selector::parse(".specs-label").unwrap();
    let data = Selector::parse(".specs-data").unwrap();
    for it in doc.select(&item) {
        let l = it.select(&label).next().map(clean);
        let d = it.select(&data).next().map(clean);
        if let (Some(l), Some(d)) = (l, d) {
            pairs.push((l.to_lowercase(), d));
        }
    }

    // overview list: <li>Builder: <span>Morris Yachts</span></li>
    let li = Selector::parse("ul.overview-list li").unwrap();
    let span = Selector::parse("span").unwrap();
    for it in doc.select(&li) {
        let full = clean(it);
        let v = it.select(&span).next().map(clean);
        if let (Some((l, _)), Some(v)) = (full.split_once(':'), v) {
            pairs.push((l.trim().to_lowercase(), v));
        }
    }

    pairs
}
// All the text inside an element, with runs of spaces/tabs/newlines squeezed to one space
fn clean(el: scraper::ElementRef) -> String {
    el.text()
        .collect::<String>()
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
}

// "3,855.88 lb" -> Some(3855.88) only if the unit matches; anything else -> None
fn number(s: &str, unit: &str) -> Option<f64> {
    let n = s.trim().strip_suffix(unit)?.trim().replace(',', "");
    n.parse().ok()
}
