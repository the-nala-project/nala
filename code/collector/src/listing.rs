//! BERNARD'S FILE: the listing struct and the parser. This is the real engineering.
//!
//! Goal: turn one raw listing page (bronze) into facts that become PROPOSED claims.
//! Rules (ADMISSION_STANDARD.md, decision 33): facts only. No photos, no broker prose,
//! no owner names, no prices stored as truth (asking price is a dated listing fact).
//!
//! Suggested fields (each becomes a core.claim on the listing or hull entity):
//!   yachtbroker_id (from the URL tail, e.g. 10305617): cross-broker match key
//!   builder, model, year, loa_ft, beam_ft, draft_ft, displacement_lb, hull_material,
//!   designer, hull_number / HIN, location, status (for_sale | sold), asking_price_usd
//! Tip: look for a JSON-LD <script type="application/ld+json"> or the spec table first;
//! parse the HTML with the `scraper` crate (cargo add scraper).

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
    pub displacement_lb: Option<f64>
}
};
// PARSER
pub fn parse(url: &url::Url, _html: &str) -> anyhow::Result<Option<Listing>> {
    // 1. the last non-empty part of the path is the slug: "morris-m36-2005-10378580"
    let Some(slug) = url.path_segments().and_then(|s| s.filter(|p| !p.is_empty()).last()) else {
        return Ok(None);
    }

    let parts: Vec<&str> = slug.split('-').collect();

    let mut listing = Listing { source_url: url.to_string(), ..Default::default() };

    listing.yachtbroker_id = parts.last()
        .filter(|p| p.chars().all(|c| c.is_ascii_digit()))
        .map(|p| p.to_string());

    listing.year = parts.iter().rev().nth(1).and_then(|p| p.parse::<u16>().ok());

    Ok(Some(listing))
}

