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
    // TODO(Bernard): add the fields above with the types you choose (Option<f64> for numbers, etc.)
}

/// TODO(Bernard): parse one page. Return Ok(None) if it is not a listing page.
pub fn parse(_url: &url::Url, _html: &str) -> anyhow::Result<Option<Listing>> {
    todo!("Bernard writes the parser")
}
