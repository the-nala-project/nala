//! Equipment reader (N8, DOSSIER_SPEC v0.2): finds equipment makers named in saved listing pages and proposes
//! `gear` facts on the hull, e.g. {"maker": "Raymarine", "category": "electronics", "mention": "...Raytheon radar..."}.
//!
//! How it works:
//!   1. the makers and their other names come from ref.equipment_maker (BJ edits that list, not this code)
//!   2. each saved page's visible text (no scripts, menus or footers) is searched for whole-word, capitalised names
//!   3. a few makers whose names are ordinary words (Monitor, Universal, Beta...) count only with a nearby hint word
//!   4. the page must already be loaded (bronze.source) and its listing linked to a hull; otherwise it is reported
//!   5. one fact per maker per page, PROPOSED for the curator; the short "mention" lets the curator check it
//! Dry run by default; re-running adds nothing twice.

use crate::uscg::{connect, finish};
use anyhow::Result;
use scraper::{Html, Node};
use serde_json::json;
use sqlx::Row;
use std::collections::BTreeMap;

/// Makers whose names are common words: they count only when one of these words is within 60 characters
const NEEDS_HINT: &[(&str, &[&str])] = &[
    ("Monitor", &["windvane", "wind vane", "self-steer", "self steer", "vane"]),
    ("Universal", &["engine", "diesel", "hp", "m-", "m2", "m3", "m4", "m5"]),
    ("Beta Marine", &["engine", "diesel", "hp"]),
    ("Spectra", &["watermaker", "water maker", "desal"]),
    ("Hood Sails", &["sail", "furl", "stoway", "main", "genoa", "jib"]),
    ("Maxwell", &["windlass", "capstan", "anchor"]),
    ("Quantum", &["sail", "main", "genoa", "jib"]),
    ("Edson", &["steer", "wheel", "pedestal", "pump", "binnacle"]),
    ("Doyle", &["sail", "main", "genoa", "jib", "stack"]),
];

struct Maker {
    maker: String,
    category: String,
    names: Vec<String>,
    hints: Vec<&'static str>,
}

pub async fn run(dirs: &[String], commit: bool) -> Result<()> {
    let mut conn = connect().await?;
    let mut tx = sqlx::Connection::begin(&mut conn).await?;
    let makers: Vec<Maker> = sqlx::query("SELECT maker, category, aliases FROM ref.equipment_maker ORDER BY maker")
        .fetch_all(&mut *tx).await?
        .into_iter()
        .map(|r| {
            let maker: String = r.get(0);
            let mut names = vec![maker.clone()];
            names.extend(r.get::<Vec<String>, _>(2));
            let hints = NEEDS_HINT.iter().filter(|(m, _)| *m == maker).flat_map(|(_, h)| h.iter().copied()).collect();
            Maker { category: r.get(1), names, hints, maker }
        })
        .collect();

    // fitted features (migration 39), matched by the database's own regex engine; skipped if the table isn't there yet
    let has_features: bool = sqlx::query_scalar("SELECT to_regclass('ref.equipment_feature') IS NOT NULL").fetch_one(&mut *tx).await?;
    let mut feature_facts = 0;
    let mut per_feature: BTreeMap<String, u32> = BTreeMap::new();
    let (mut pages, mut claims, mut not_loaded, mut no_hull) = (0, 0, 0, 0);
    let mut per_maker: BTreeMap<String, u32> = BTreeMap::new();
    for dir in dirs {
        let manifest = std::fs::read_to_string(format!("{dir}/manifest.jsonl"))?;
        let mut seen = std::collections::BTreeSet::new();
        for line in manifest.lines() {
            let m: serde_json::Value = serde_json::from_str(line)?;
            let (Some(url), Some(sha)) = (m["url"].as_str(), m["sha256"].as_str()) else { continue };
            if m["status"].as_u64() != Some(200) || !seen.insert((url.to_string(), sha.to_string())) { continue; }
            let Ok(html) = std::fs::read_to_string(format!("{dir}/{sha}.html")) else { continue };
            // the page must already be in the database, and its listing linked to a hull (following merges)
            let Some(src) = sqlx::query("SELECT source_id, fetched_at::date::text FROM bronze.source WHERE url = $1 AND content_hash = $2")
                .bind(url).bind(sha).fetch_optional(&mut *tx).await? else { not_loaded += 1; continue };
            let (source_id, fetched): (i64, String) = (src.get(0), src.get(1));
            let Some(hull) = hull_of_listing(&mut tx, url).await? else { no_hull += 1; continue };
            pages += 1;
            let text = visible_text(&html);
            if has_features {
                let found = sqlx::query(
                    "SELECT feature, label, regexp_instr($1, pattern, 1, 1, 0, 'i') FROM ref.equipment_feature WHERE $1 ~* pattern ORDER BY sort")
                    .bind(&text).fetch_all(&mut *tx).await?;
                for f in found {
                    let (feature, label, pos): (String, String, i32) = (f.get(0), f.get(1), f.get(2));
                    // character position from the database -> byte offset here, then ~80 characters around it
                    let at = text.char_indices().nth((pos.max(1) - 1) as usize).map(|(b, _)| b).unwrap_or(0);
                    let mention = format!("…{}…", text[floor(&text, at.saturating_sub(40))..ceil(&text, (at + 50).min(text.len()))].trim());
                    let value = json!({"feature": feature, "label": label, "mention": mention});
                    let exists = sqlx::query("SELECT 1 FROM core.claim WHERE entity_id = $1::uuid AND attribute = 'feature' AND value->>'feature' = $2
                                                AND source_id = $3 AND recorded_to IS NULL")
                        .bind(&hull).bind(&feature).bind(source_id).fetch_optional(&mut *tx).await?;
                    if exists.is_some() { continue; }
                    sqlx::query(
                        "INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, basis, asserted_by, asserted_kind, confidence, note)
                         VALUES ($1::uuid, 'feature', $2, daterange($3::date, NULL), $4, 'broker_claimed', 'collector:gear', 'agent', 'broker_claimed',
                                 'feature named on the listing page')")
                        .bind(&hull).bind(&value).bind(&fetched).bind(source_id).execute(&mut *tx).await?;
                    feature_facts += 1;
                    *per_feature.entry(label).or_default() += 1;
                }
            }
            for mk in &makers {
                let Some(mention) = find(&text, mk) else { continue };
                let value = json!({"maker": mk.maker, "category": mk.category, "mention": mention});
                let exists = sqlx::query(
                    "SELECT 1 FROM core.claim WHERE entity_id = $1::uuid AND attribute = 'gear' AND value->>'maker' = $2
                       AND source_id = $3 AND recorded_to IS NULL")
                    .bind(&hull).bind(&mk.maker).bind(source_id).fetch_optional(&mut *tx).await?;
                if exists.is_some() { continue; }
                sqlx::query(
                    "INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, basis, asserted_by, asserted_kind, confidence, note)
                     VALUES ($1::uuid, 'gear', $2, daterange($3::date, NULL), $4, 'broker_claimed', 'collector:gear', 'agent', 'broker_claimed',
                             'equipment named on the listing page')")
                    .bind(&hull).bind(&value).bind(&fetched).bind(source_id).execute(&mut *tx).await?;
                claims += 1;
                if !commit && claims % 25 == 1 { println!("  e.g. {:<14} {}", mk.maker, value["mention"].as_str().unwrap_or("")); }
                *per_maker.entry(mk.maker.clone()).or_default() += 1;
            }
        }
    }
    println!("pages read: {pages}   gear facts proposed: {claims}   not loaded yet: {not_loaded}   no hull linked: {no_hull}");
    for (m, n) in &per_maker { println!("  {n:>4}  {m}"); }
    if has_features {
        println!("feature facts proposed: {feature_facts}");
        for (f, n) in &per_feature { println!("  {n:>4}  {f}"); }
    }
    finish(tx, commit).await
}

/// First match of any of the maker's names as a whole, capitalised word; returns ~80 characters around it
fn find(text: &str, mk: &Maker) -> Option<String> {
    for name in &mk.names {
        let mut from = 0;
        while let Some(i) = text[from..].find(name.as_str()).map(|i| i + from) {
            let end = i + name.len();
            let before_ok = text[..i].chars().next_back().is_none_or(|c| !c.is_alphanumeric());
            let after_ok = text[end..].chars().next().is_none_or(|c| !c.is_alphanumeric());
            from = end;
            if !(before_ok && after_ok) { continue; }
            let (a, b) = (floor(text, i.saturating_sub(40)), ceil(text, (end + 40).min(text.len())));
            let around = &text[a..b];
            if !mk.hints.is_empty() {
                let near = &text[floor(text, i.saturating_sub(60))..ceil(text, (end + 60).min(text.len()))].to_lowercase();
                if !mk.hints.iter().any(|h| near.contains(h)) { continue; }
            }
            return Some(format!("…{}…", around.trim()));
        }
    }
    None
}

/// The hull a listing page belongs to (its listing's `listing_of`, following merges), if any
pub(crate) async fn hull_of_listing(conn: &mut sqlx::PgConnection, url: &str) -> Result<Option<String>> {
    Ok(sqlx::query_scalar(
        "WITH RECURSIVE h AS (
           SELECT r.to_entity AS id, 0 AS hop FROM core.claim c
             JOIN core.relationship r ON r.from_entity = c.entity_id AND r.rel_type = 'listing_of'
                                     AND r.recorded_to IS NULL AND r.status <> 'rejected'
            WHERE c.attribute = 'listing_url' AND c.value = to_jsonb($1::text) AND c.recorded_to IS NULL
           UNION
           SELECT e.merged_into, h.hop + 1 FROM h JOIN core.entity e ON e.entity_id = h.id
            WHERE e.merged_into IS NOT NULL AND h.hop < 5)
         SELECT h.id::text FROM h JOIN core.entity e ON e.entity_id = h.id AND e.merged_into IS NULL LIMIT 1")
        .bind(url).fetch_optional(&mut *conn).await?)
}

pub(crate) fn floor(s: &str, mut i: usize) -> usize { while !s.is_char_boundary(i) { i -= 1; } i }
pub(crate) fn ceil(s: &str, mut i: usize) -> usize { while !s.is_char_boundary(i) { i += 1; } i }

/// The page's readable text: scripts, styles, menus, headers and footers left out; whitespace collapsed
pub(crate) fn visible_text(html: &str) -> String {
    let doc = Html::parse_document(html);
    let skip = ["script", "style", "noscript", "nav", "header", "footer", "svg", "form"];
    let mut out = String::new();
    for node in doc.tree.nodes() {
        let Node::Text(t) = node.value() else { continue };
        let hidden = node.ancestors().any(|a| a.value().as_element().is_some_and(|e| skip.contains(&e.name())));
        if hidden { continue; }
        out.push_str(t);
        out.push(' ');
    }
    out.split_whitespace().collect::<Vec<_>>().join(" ")
}

#[cfg(test)]
mod tests {
    use super::*;
    fn mk(maker: &str, names: &[&str], hints: Vec<&'static str>) -> Maker {
        Maker { maker: maker.into(), category: "x".into(), names: names.iter().map(|s| s.to_string()).collect(), hints }
    }
    #[test]
    fn whole_words_and_aliases() {
        let r = mk("Raymarine", &["Raymarine", "Raytheon"], vec![]);
        assert!(find("New Raytheon radar 2004", &r).is_some());
        assert!(find("RaytheonX", &r).is_none());
        let m = mk("Monitor", &["Monitor"], vec!["windvane", "vane"]);
        assert!(find("Engine Monitor panel", &m).is_none());
        assert!(find("Monitor windvane self-steering", &m).is_some());
    }
    #[test]
    fn text_skips_scripts_and_menus() {
        let t = visible_text("<html><nav>Lewmar</nav><script>Harken</script><p>Lewmar 48 winches</p></html>");
        assert_eq!(t, "Lewmar 48 winches");
    }
}
