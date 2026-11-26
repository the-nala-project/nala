//! Wellington Yacht Partners adapter (Claude's file). Fills the same `Listing` as BJ's Hinckley parser.
//!
//! Page layout (checked on 13 saved pages, Nov 26, 2026):
//!   <h1><em>TONIC | Alerion | 41</em></h1>                      boat name | make | model
//!   <h3 class="… has-t-2-font-size"><em>$289,000</em></h3>     price ("Contact for price" = none)
//!   <p class="… listing-location …"><em>Annapolis, MD, US</em></p>
//!   <li class="block-listing-specifications__item">
//!     <p class="…dimensions-name">Beam:</p><p class="…dimensions-value">11.2</p>
//! No JSON-LD Product and no YachtBroker ID: the listing key is the URL slug.
//!
//! Units: Length says "ft"; Beam, Draft and Displacement have NO unit. Most values are decimal feet
//! (5.92 = 5 ft 11 in). A value whose decimals are not a whole number of inches (5.11, 11.2, 15.1) may be
//! feet.inches: `ambiguous()` lists those so the loader marks the claim and the curator decides.

use crate::listing::Listing;
use anyhow::Result;
use scraper::{ElementRef, Html, Selector};
use url::Url;

pub fn parse(url: &Url, html: &str) -> Result<Option<Listing>> {
    let Some(slug) = url.path_segments().and_then(|s| s.filter(|p| !p.is_empty()).next_back()) else {
        return Ok(None);
    };
    if !url.path().starts_with("/yacht-listing/") {
        return Ok(None);
    }
    let doc = Html::parse_document(html);
    let mut l = Listing { source_url: url.to_string(), ..Default::default() };

    // title: "TONIC | Alerion | 41"
    if let Some(h1) = first(&doc, "h1") {
        let parts: Vec<String> = clean(h1).split('|').map(|p| p.trim().to_string()).collect();
        if parts.len() >= 3 {
            l.boat_name = Some(parts[0].clone()).filter(|s| !s.is_empty());
            l.make = Some(parts[1].clone());
            l.model = Some(parts[2..].join(" | "));
        }
    }
    // price
    for h3 in select(&doc, "h3.has-t-2-font-size") {
        let t = clean(h3);
        if let Some((cur, amount)) = money(&t) {
            l.price_currency = Some(cur.to_string());
            l.asking_price = Some(amount);
            l.availability = Some("InStock".to_string());
            break;
        }
    }
    l.location = first(&doc, ".listing-location").map(clean).filter(|s| !s.is_empty());

    // specifications
    for (label, value) in specs(&doc) {
        match label.as_str() {
            "length" => l.loa_ft = feet(&value),
            "beam" => l.beam_ft = feet(&value),
            "draft" => l.draft_ft = feet(&value),
            "displacement" => l.displacement_lb = number(&value),
            "ballast" => l.ballast_lb = number(&value),
            "builder" => l.builder = Some(value),
            "designer" => l.designer = Some(value),
            "hull type" => l.hull_material = Some(value),
            "year" => l.year = value.parse().ok(),
            _ => {}
        }
    }
    if l.year.is_none() {
        l.year = slug.get(..4).and_then(|y| y.parse().ok());
    }
    Ok(Some(l))
}

/// Dimensions with no unit whose decimals are not a whole number of inches: (attribute, raw text)
pub fn ambiguous(html: &str) -> Vec<(&'static str, String)> {
    let doc = Html::parse_document(html);
    let mut out = Vec::new();
    for (label, value) in specs(&doc) {
        let attr = match label.as_str() {
            "beam" => "beam_ft",
            "draft" => "draft_max_ft",
            "length" => "loa_ft",
            _ => continue,
        };
        if has_unit(&value) {
            continue;
        }
        if let Some((_, dec)) = value.split_once('.') {
            if !whole_inches(dec) {
                out.push((attr, value));
            }
        }
    }
    out
}

fn specs(doc: &Html) -> Vec<(String, String)> {
    let item = Selector::parse("li.block-listing-specifications__item").unwrap();
    let name = Selector::parse(".block-listing-specifications__dimensions-name").unwrap();
    let val = Selector::parse(".block-listing-specifications__dimensions-value").unwrap();
    doc.select(&item)
        .filter_map(|it| {
            let n = clean(it.select(&name).next()?);
            let v = clean(it.select(&val).next()?);
            Some((n.trim_end_matches(':').trim().to_lowercase(), v)).filter(|(_, v)| !v.is_empty())
        })
        .collect()
}

/// "41ft", "41 ft", "41'", "57.34ft", "11.2" (no unit: decimal feet) -> feet
fn feet(s: &str) -> Option<f64> {
    let t = s.trim().trim_end_matches("ft").trim_end_matches('\'').trim();
    t.replace(',', "").parse().ok()
}

fn number(s: &str) -> Option<f64> {
    s.trim().trim_end_matches("lbs").trim_end_matches("lb").trim().replace(',', "").parse().ok()
}

fn has_unit(s: &str) -> bool {
    let l = s.to_lowercase();
    l.contains("ft") || l.contains('\'') || l.contains('"') || l.contains('m')
}

/// ".5", ".25", ".08", ".92" = whole inches as decimal feet; ".11", ".2", ".1" are not
fn whole_inches(dec: &str) -> bool {
    let Ok(d) = format!("0.{dec}").parse::<f64>() else { return false };
    (0..12).any(|i| (d - i as f64 / 12.0).abs() < 0.006)
}

/// "$289,000" -> ("USD", 289000). Anything without a currency sign ("Contact for price") -> None
fn money(s: &str) -> Option<(&'static str, rust_decimal::Decimal)> {
    let t = s.trim();
    let (cur, rest) = if let Some(r) = t.strip_prefix("US$").or_else(|| t.strip_prefix('$')) {
        ("USD", r)
    } else if let Some(r) = t.strip_prefix('€') {
        ("EUR", r)
    } else if let Some(r) = t.strip_prefix('£') {
        ("GBP", r)
    } else {
        return None;
    };
    rest.trim().replace(',', "").parse().ok().map(|d| (cur, d))
}

fn select<'a>(doc: &'a Html, css: &str) -> Vec<ElementRef<'a>> {
    let sel = Selector::parse(css).unwrap();
    doc.select(&sel).collect()
}

fn first<'a>(doc: &'a Html, css: &str) -> Option<ElementRef<'a>> {
    select(doc, css).into_iter().next()
}

fn clean(el: ElementRef) -> String {
    el.text().collect::<String>().split_whitespace().collect::<Vec<_>>().join(" ")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn units_and_money() {
        assert_eq!(feet("41ft"), Some(41.0));
        assert_eq!(feet("57.34ft"), Some(57.34));
        assert_eq!(feet("11.2"), Some(11.2));
        assert!(whole_inches("92")); // 11/12
        assert!(whole_inches("08")); // 1/12
        assert!(whole_inches("5"));
        assert!(!whole_inches("11")); // 5.11 might be 5 ft 11 in
        assert!(!whole_inches("2"));
        assert_eq!(money("$1,300,000").map(|m| m.0), Some("USD"));
        assert_eq!(money("Contact for price"), None);
    }
}
