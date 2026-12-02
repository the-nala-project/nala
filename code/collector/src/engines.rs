//! Engine reader (migration 43: power boats join). Reads the engine lines of saved listing pages that are already in the
//! database and linked to a hull, and proposes engine records for the curator:
//!   "Engines: 2 x Caterpillar C18 1,015 HP (new 2021)"  -> two engines (port, starboard), Caterpillar C18, 1,015 hp, 2021
//!   "Engine Hours: Port 2,225; Stbd 2,230 (May 2026)"  -> hours on each engine, dated May 2026 (else the page's date)
//!   "ENGINE Yanmar 4JH4 ENGINE/FUEL TYPE Diesel ENGINE POWER 54 hp" (Hinckley's spec table) -> one diesel Yanmar, 54 hp
//! Each engine is its own record (entity_type 'engine') linked to the boat by `engine_of`; the boat gets engine_count.
//! Everything is PROPOSED with the page as source, like the equipment reader. A boat that already has engine records
//! gets no new ones (a repower is the curator's call); their hours are still added. Dry run unless `--commit`.

use crate::gear::{ceil, floor, hull_of_listing, visible_text};
use crate::uscg::{connect, finish};
use anyhow::Result;
use regex::Regex;
use serde_json::json;
use sqlx::Row;
use std::sync::LazyLock;

/// Makers, longest names first so "Volvo Penta" wins over "Volvo"; (pattern, the name we record)
const MAKERS: &[(&str, &str)] = &[
    (r"volvo[\s-]+penta", "Volvo Penta"), (r"detroit\s+diesel", "Detroit Diesel"), (r"john\s+deere", "John Deere"),
    (r"beta\s+marine", "Beta Marine"), (r"caterpillar", "Caterpillar"), (r"cummins", "Cummins"), (r"yanmar", "Yanmar"),
    (r"westerbeke", "Westerbeke"), (r"universal", "Universal"), (r"perkins", "Perkins"), (r"mercruiser", "MerCruiser"),
    (r"mercury", "Mercury"), (r"yamaha", "Yamaha"), (r"suzuki", "Suzuki"), (r"kubota", "Kubota"), (r"vetus", "Vetus"),
    (r"nanni", "Nanni"), (r"scania", "Scania"), (r"iveco", "Iveco"), (r"mtu", "MTU"), (r"volvo", "Volvo Penta"),
    (r"deere", "John Deere"), (r"detroit", "Detroit Diesel"), (r"cat", "Caterpillar"), (r"man", "MAN"),
];

static MAKER: LazyLock<Regex> = LazyLock::new(|| {
    let alts: Vec<String> = MAKERS.iter().map(|(p, _)| format!("(?:{p})")).collect();
    // CAT and MAN only in capitals (they are ordinary words otherwise); the rest in any case
    Regex::new(&format!(r"(?i:\b(?:{})\b)|\bCAT\b|\bMAN\b", alts.iter().filter(|a| !a.contains("cat)") && !a.contains("man)")).cloned().collect::<Vec<_>>().join("|"))).unwrap()
});
static ENGINE_WORD: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"(?i)\b(?:main\s+)?engines?\b|\bpower\s*:").unwrap());
static HP: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"(?i)\b(\d{1,2},\d{3}|\d{2,4})\s*(?:-\s*)?(?:hp|bhp|horse\s*power|mhp)\b").unwrap());
static COUNT: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"(?i)\b(?:(\d)\s*[x×]|(twin|two|triple|three|quad|four|single|one)\b)").unwrap());
static YEAR: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"(?i)\b(?:new|installed|repowered|re-powered|replaced)\s*(?:in\s*)?\(?((?:19|20)\d\d)\b").unwrap());
static MODEL: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"^\s*([A-Z0-9][A-Za-z0-9]*(?:[-/.][A-Za-z0-9]+)*)").unwrap());
static FUEL: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"(?i)\b(diesel|gasoline|gas|petrol|electric|hybrid)\b").unwrap());
static HOURS: LazyLock<Regex> = LazyLock::new(|| Regex::new(
    r"(?i)\b(?:engine|main)\s*hours?\s*[:\-]?\s*(?:(?:port|p)\s*[:\-]?\s*)?(\d{1,3}(?:,\d{3})+|\d+)(?:\s*(?:hrs?|hours))?(?:\s*[;,/&]\s*(?:and\s*)?(?:stbd|starboard|s)\s*[:\-]?\s*(\d{1,3}(?:,\d{3})+|\d+))?(?:\s*(?:hrs?|hours))?\s*(?:\((?:as\s+of\s+)?([^)]{3,20})\))?").unwrap());

/// Other ways listings give the total hours (one reading): "3,645 hours on hour meter August 2026", "986 hours shown on hour
/// meter September, 2026", "Engine hour meter reads approximately 600 hrs", "Diesel · 4,500 hrs". Not "hours since rebuild".
static HOURS_ALT: LazyLock<Regex> = LazyLock::new(|| Regex::new(
    r"(?i)\b(\d{1,3}(?:,\d{3})+|\d+)\s*(?:total\s+)?(?:hrs?|hours)\s+(?:shown\s+)?on\s+(?:the\s+)?(?:engine\s+)?hour\s*meters?\b\s*(?:as\s+of\s+)?((?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?,?\s+(?:19|20)\d\d)?|\bhour\s*meter\s+(?:reads|shows|reading)\s*:?\s*(?:approximately\s+|approx\.?\s+|about\s+|~\s*)?(\d{1,3}(?:,\d{3})+|\d+)|\bdiesel\s*·\s*(\d{1,3}(?:,\d{3})+|\d+)\s*hrs\b").unwrap());

/// Hour-meter warnings (migration 68, BJ Dec 2 2026: "engine hours on tachometer ????", like spinning an odometer back):
/// (kind, pattern). Matched on the whole page; a generator's meter does not count.
static HOUR_NOTES: LazyLock<Vec<(&'static str, Regex)>> = LazyLock::new(|| vec![
    ("no_meter", Regex::new(r"(?i)\bno\s+(?:engine\s+)?hour\s*meter\b|\bengine\s+hours\s+(?:not\s+(?:recorded|known|available)|unknown)\b|\bhours\s+(?:are\s+)?unknown\b").unwrap()),
    ("meter_mismatch", Regex::new(r"(?i)\bhour\s*meter\s+(?:was\s+)?not\s+replaced\s+(?:when|with)\s+the\s+engine").unwrap()),
    ("per_tach", Regex::new(r"(?i)\bhours?\s+(?:per|from|as\s+shown\s+on)\s+(?:the\s+)?(?:tach|tachometer)\b|\bper\s+tach\b").unwrap()),
    ("meter_replaced", Regex::new(r"(?i)\b(?:engine\s+)?(?:hour\s*meter|tachometer)\s+(?:was\s+)?(?:replaced|renewed|installed)\b|\b(?:replace[sd]?|new|installed\s+a\s+new|a\s+new)\s+(?:(?:analog|digital)\s+)?(?:engine\s+)?(?:hour\s*meter|tachometer)\b").unwrap()),
    ("since_rebuild", Regex::new(r"(?i)\b(\d{1,3}(?:,\d{3})+|\d+)\s*(?:hrs?|hours)\s+since\s+(?:a\s+|the\s+)?(?:rebuild|overhaul|major\s+overhaul|top\s*end)\b").unwrap()),
]);
static NOTE_YEAR: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"\b((?:19|20)\d\d)\b|[’'‘](\d\d)\b").unwrap());
static GENSET: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"(?i)\b(genset|generator|gen\s+set)\b").unwrap());

/// Hour-meter warnings on a page: (kind, year, hours, mention)
pub fn hour_notes(text: &str) -> Vec<(&'static str, Option<i32>, Option<u32>, String)> {
    let mut out = Vec::new();
    for (kind, re) in HOUR_NOTES.iter() {
        for c in re.captures_iter(text) {
            let m = c.get(0).unwrap();
            let before = &text[floor(text, m.start().saturating_sub(30))..m.start()];
            if GENSET.is_match(before) || GENSET.is_match(m.as_str()) { continue; }
            let after = &text[m.end()..ceil(text, (m.end() + 16).min(text.len()))];
            let near = format!("{before} {after}");
            let year = NOTE_YEAR.captures(&near).and_then(|y| y.get(1).map(|x| x.as_str().parse().ok())
                .unwrap_or_else(|| y.get(2).and_then(|x| x.as_str().parse::<i32>().ok()).map(|n| if n < 50 { 2000 + n } else { 1900 + n })));
            let hours = c.get(1).and_then(|x| num(x.as_str()));
            let (a, b) = (floor(text, m.start().saturating_sub(50)), ceil(text, (m.end() + 50).min(text.len())));
            out.push((*kind, if *kind == "since_rebuild" { None } else { year }, hours, format!("…{}…", text[a..b].trim())));
            break;   // one of each kind per page
        }
    }
    out
}

#[derive(Debug, Default, PartialEq)]
pub struct Engines {
    pub count: Option<u8>,
    pub make: Option<String>,
    pub model: Option<String>,
    pub hp: Option<u32>,
    pub fuel: Option<String>,
    pub year: Option<u16>,
    pub hours: Vec<u32>,           // one per engine (port first), or one for all
    pub hours_as_of: Option<String>,
    pub mention: String,
}

fn num(s: &str) -> Option<u32> { s.replace(',', "").parse().ok() }

/// What the page says about its engines, read from the first "engine" passage that names a maker
pub fn read(text: &str) -> Option<Engines> {
    let mut e = Engines::default();
    for w in ENGINE_WORD.find_iter(text) {
        let end = ceil(text, (w.end() + 140).min(text.len()));
        let window = &text[w.start()..end];
        let Some(m) = MAKER.find(window) else { continue };
        let found = m.as_str().to_lowercase();
        e.make = MAKERS.iter().find(|(p, _)| Regex::new(&format!("(?i)^(?:{p})$")).unwrap().is_match(&found)).map(|(_, n)| n.to_string());
        let after = &window[m.end()..];
        e.model = MODEL.captures(after).map(|c| c[1].to_string())
            .filter(|x| x.chars().any(|c| c.is_ascii_digit()) && !HP.is_match(&format!("{x} hp")) || x.len() >= 2 && x.chars().any(|c| c.is_ascii_digit()))
            .filter(|x| !x.chars().all(|c| c.is_ascii_digit() || c == ','));
        let before = &window[..m.start()];
        e.count = COUNT.captures(before).and_then(|c| match (c.get(1), c.get(2).map(|x| x.as_str().to_lowercase())) {
            (Some(d), _) => d.as_str().parse().ok(),
            (_, Some(w)) => Some(match w.as_str() { "twin" | "two" => 2, "triple" | "three" => 3, "quad" | "four" => 4, _ => 1 }),
            _ => None,
        });
        e.hp = HP.captures(window).and_then(|c| num(&c[1])).filter(|h| (5..=5000).contains(h));
        e.fuel = FUEL.captures(window).map(|c| match c[1].to_lowercase().as_str() { "gas" | "petrol" => "gasoline".into(), f => f.to_string() });
        e.year = YEAR.captures(window).and_then(|c| c[1].parse().ok());
        e.mention = format!("…{}…", text[floor(text, w.start())..end].trim());
        break;
    }
    e.make.as_ref()?;
    if let Some(h) = HOURS.captures(text) {
        e.hours = [h.get(1), h.get(2)].into_iter().flatten().filter_map(|x| num(x.as_str())).filter(|n| *n < 100_000).collect();
        e.hours_as_of = h.get(3).map(|x| x.as_str().trim().to_string());
    } else if let Some(h) = HOURS_ALT.captures(text) {
        e.hours = [h.get(1), h.get(3), h.get(4)].into_iter().flatten().filter_map(|x| num(x.as_str())).filter(|n| *n < 100_000).take(1).collect();
        e.hours_as_of = h.get(2).map(|x| x.as_str().replace(',', "").trim().to_string());
    }
    Some(e)
}

/// "May 2026", "12/1/2023", "June 2026", "2025" -> an ISO date for the hours reading (else None: the page's date is used)
fn as_of_date(s: &str) -> Option<String> {
    const MONTHS: [&str; 12] = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"];
    let s = s.trim().trim_end_matches('.').to_lowercase();
    let parts: Vec<&str> = s.split(|c: char| c == ' ' || c == '/' || c == ',' || c == '-').filter(|x| !x.is_empty()).collect();
    let year = |y: &str| y.parse::<u16>().ok().map(|y| if y < 100 { 2000 + y } else { y }).filter(|y| (1950..=2100).contains(y));
    match parts.as_slice() {
        [m, y] if MONTHS.iter().any(|x| m.starts_with(x)) => Some(format!("{}-{:02}-01", year(y)?, MONTHS.iter().position(|x| m.starts_with(x))? + 1)),
        [m, d, y] if m.parse::<u8>().is_ok() => Some(format!("{}-{:02}-{:02}", year(y)?, m.parse::<u8>().ok()?, d.parse::<u8>().ok()?)),
        [y] => Some(format!("{}-01-01", year(y)?)),
        _ => None,
    }
}

fn positions(n: usize) -> Vec<&'static str> {
    match n { 1 => vec!["single"], 2 => vec!["port", "starboard"], 3 => vec!["port", "center", "starboard"], _ => vec!["engine"; n] }
}

pub async fn run(dirs: &[String], commit: bool) -> Result<()> {
    let mut conn = connect().await?;
    let mut tx = sqlx::Connection::begin(&mut conn).await?;
    let (mut pages, mut with_engines, mut new_engines, mut claims, mut not_loaded, mut no_hull, mut notes) = (0, 0, 0, 0, 0, 0, 0);
    let mut makes: std::collections::BTreeMap<String, u32> = Default::default();
    const BY: &str = "collector:engines";
    for dir in dirs {
        let manifest = std::fs::read_to_string(format!("{dir}/manifest.jsonl"))?;
        let mut seen = std::collections::BTreeSet::new();
        for line in manifest.lines() {
            let m: serde_json::Value = serde_json::from_str(line)?;
            let (Some(url), Some(sha)) = (m["url"].as_str(), m["sha256"].as_str()) else { continue };
            if m["status"].as_u64() != Some(200) || !seen.insert((url.to_string(), sha.to_string())) { continue; }
            let Ok(html) = std::fs::read_to_string(format!("{dir}/{sha}.html")) else { continue };
            let Some(src) = sqlx::query("SELECT source_id, fetched_at::date::text FROM bronze.source WHERE url = $1 AND content_hash = $2")
                .bind(url).bind(sha).fetch_optional(&mut *tx).await? else { not_loaded += 1; continue };
            let (source_id, fetched): (i64, String) = (src.get(0), src.get(1));
            let Some(hull) = hull_of_listing(&mut tx, url).await? else { no_hull += 1; continue };
            pages += 1;
            let text = visible_text(&html);
            // hour-meter warnings go on the hull, engine details or not (migration 68)
            for (kind, year, hours, mention) in hour_notes(&text) {
                let have = sqlx::query("SELECT 1 FROM core.claim WHERE entity_id = $1::uuid AND attribute = 'engine_hours_note' AND source_id = $2
                                          AND value->>'kind' = $3 AND recorded_to IS NULL")
                    .bind(&hull).bind(source_id).bind(kind).fetch_optional(&mut *tx).await?;
                if have.is_some() { continue; }
                claim(&mut tx, &hull, "engine_hours_note", &json!({"kind": kind, "year": year, "hours": hours, "mention": mention}), &fetched, None, source_id, &mention).await?;
                claims += 1;
                notes += 1;
            }
            let Some(e) = read(&text) else { continue };
            with_engines += 1;
            *makes.entry(e.make.clone().unwrap_or_default()).or_default() += 1;
            if !commit && with_engines % 20 == 1 { println!("  e.g. {e:?}"); }

            // the hull's current engines (port first), or new ones
            let mut engines: Vec<String> = sqlx::query_scalar(
                "SELECT r.from_entity::text FROM core.relationship r JOIN core.entity e ON e.entity_id = r.from_entity AND e.merged_into IS NULL
                  WHERE r.to_entity = $1::uuid AND r.rel_type = 'engine_of' AND r.recorded_to IS NULL AND r.status <> 'rejected'
                    AND (r.valid_period IS NULL OR upper_inf(r.valid_period)) ORDER BY e.label")
                .bind(&hull).fetch_all(&mut *tx).await?;
            let n = e.count.map(usize::from).unwrap_or(e.hours.len().max(1)).clamp(1, 4);
            if engines.is_empty() {
                let label: String = sqlx::query_scalar("SELECT label FROM core.entity WHERE entity_id = $1::uuid").bind(&hull).fetch_one(&mut *tx).await?;
                for pos in positions(n) {
                    let id: String = sqlx::query_scalar("INSERT INTO core.entity (entity_type, label, created_by) VALUES ('engine', $1, $2) RETURNING entity_id::text")
                        .bind(format!("{label} · {pos} engine")).bind(BY).fetch_one(&mut *tx).await?;
                    sqlx::query("INSERT INTO core.relationship (from_entity, to_entity, rel_type, valid_period, source_id, asserted_by, confidence, note)
                                 VALUES ($1::uuid, $2::uuid, 'engine_of', daterange(make_date($3, 1, 1), NULL), $4, $5, 'broker_claimed', $6)")
                        .bind(&id).bind(&hull).bind(e.year.map(i32::from)).bind(source_id).bind(BY).bind(&e.mention).execute(&mut *tx).await?;
                    let mut facts = vec![("engine_position", json!(pos))];
                    if let Some(x) = &e.make { facts.push(("engine_make", json!(x))); }
                    if let Some(x) = &e.model { facts.push(("engine_model", json!(x))); }
                    if let Some(x) = e.hp { facts.push(("engine_hp", json!(x))); }
                    if let Some(x) = &e.fuel { facts.push(("engine_fuel", json!(x))); }
                    if let Some(x) = e.year { facts.push(("engine_year", json!(x))); }
                    for (attr, v) in facts {
                        claim(&mut tx, &id, attr, &v, &fetched, None, source_id, &e.mention).await?;
                        claims += 1;
                    }
                    engines.push(id);
                    new_engines += 1;
                }
                claim(&mut tx, &hull, "engine_count", &json!(n), &fetched, None, source_id, &e.mention).await?;
                claims += 1;
            }
            // hours: one reading per engine (port, starboard) or the same reading for each; dated by the page's "(as of …)"
            if !e.hours.is_empty() {
                let when = e.hours_as_of.as_deref().and_then(as_of_date).unwrap_or(fetched.clone());
                for (i, id) in engines.iter().enumerate() {
                    let h = if e.hours.len() == engines.len() { e.hours[i] } else { e.hours[0] };
                    let have = sqlx::query("SELECT 1 FROM core.claim WHERE entity_id = $1::uuid AND attribute = 'engine_hours' AND source_id = $2 AND recorded_to IS NULL")
                        .bind(id).bind(source_id).fetch_optional(&mut *tx).await?;
                    if have.is_some() { continue; }
                    claim(&mut tx, id, "engine_hours", &json!(h), &when, Some(&when), source_id, &e.mention).await?;
                    claims += 1;
                }
            }
        }
    }
    println!("pages read: {pages}   with engine details: {with_engines}   engines proposed: {new_engines}   facts proposed: {claims} (hour-meter warnings {notes})   not loaded yet: {not_loaded}   no hull linked: {no_hull}");
    for (m, n) in &makes { println!("  {n:>4}  {m}"); }
    finish(tx, commit).await
}

/// A proposed fact from the listing page; `until` set = a reading on one day (hours), else true from that day on
#[allow(clippy::too_many_arguments)]
async fn claim(tx: &mut sqlx::PgConnection, entity: &str, attr: &str, value: &serde_json::Value, from: &str, until: Option<&str>,
               source_id: i64, mention: &str) -> Result<()> {
    let note = format!("engine line on the listing page: {}", &mention[..floor(mention, mention.len().min(220))]);
    sqlx::query(
        "INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, basis, asserted_by, asserted_kind, confidence, note)
         VALUES ($1::uuid, $2, $3, daterange($4::date, $5::date, '[]'), $6, 'broker_claimed', 'collector:engines', 'agent', 'broker_claimed', $7)")
        .bind(entity).bind(attr).bind(value).bind(from).bind(until).bind(source_id).bind(note).execute(&mut *tx).await?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn twin_caterpillars_with_hours() {
        let t = "Overview Engines: 2 x Caterpillar C18 1,015 HP (new 2021) • Engine Hours: Port 2,225; Stbd 2,230 (May 2026) • Generator";
        let e = read(t).unwrap();
        assert_eq!((e.count, e.make.as_deref(), e.model.as_deref(), e.hp, e.year), (Some(2), Some("Caterpillar"), Some("C18"), Some(1015), Some(2021)));
        assert_eq!(e.hours, vec![2225, 2230]);
        assert_eq!(e.hours_as_of.as_deref().and_then(as_of_date).as_deref(), Some("2026-05-01"));
    }
    #[test]
    fn hinckley_spec_table() {
        let e = read("ENGINE Yanmar 4JH4 ENGINE/FUEL TYPE Diesel ENGINE POWER 54 hp LOA 40 ft").unwrap();
        assert_eq!((e.make.as_deref(), e.model.as_deref(), e.fuel.as_deref(), e.hp), (Some("Yanmar"), Some("4JH4"), Some("diesel"), Some(54)));
        assert_eq!(e.count, None);
    }
    #[test]
    fn hour_meter_warnings() {
        let n = hour_notes("Yanmar 4JH3-TE (75HP) diesel (’02) Hour meter was not replaced when the engine was; hour meter reads 3,000");
        assert_eq!(n[0].0, "meter_mismatch");
        let n = hour_notes("Indirect injection Engine Hours NOT recorded No hour meter Disclaimer");
        assert_eq!(n[0].0, "no_meter");
        let n = hour_notes("Rebuild hydraulic backstay (2018) Replace engine tachometer (2018) New dodger");
        assert_eq!((n[0].0, n[0].1), ("meter_replaced", Some(2018)));
        assert!(hour_notes("Northern Lights 5Kw generator Genset hour meter replaced (’15) 53 hours").is_empty());
        let n = hour_notes("Westerbeke 82hp diesel; 1,850 hours since rebuild; fresh water cooled");
        assert_eq!((n[0].0, n[0].2), ("since_rebuild", Some(1850)));
        assert!(hour_notes("Engine panel with tachometer, hour meter, water temperature").is_empty());
    }
    #[test]
    fn hours_without_commas_and_other_phrasings() {
        let e = read("MAIN ENGINE: Volvo D3-150 diesel. Main engine hours: 1000 (May 2026)").unwrap();
        assert_eq!(e.hours, vec![1000]);
        let e = read("Engine Yanmar 4JH2 diesel, 3,645 hours on hour meter August 2026").unwrap();
        assert_eq!(e.hours, vec![3645]);
        assert_eq!(e.hours_as_of.as_deref().and_then(as_of_date).as_deref(), Some("2026-08-01"));
        let e = read("Engine Westerbeke 46 46 HP · Diesel · 4,500 hrs Talk to the broker").unwrap();
        assert_eq!(e.hours, vec![4500]);
        let e = read("Engine: Yanmar 3YM30 diesel. Engine hour meter reads approximately 600 hrs.").unwrap();
        assert_eq!(e.hours, vec![600]);
        // hours since a rebuild are not the engine's total
        let e = read("Engine: Westerbeke 82hp diesel; 1,850 hours since rebuild").unwrap();
        assert!(e.hours.is_empty());
    }
    #[test]
    fn twin_volvo_penta_and_single_hours() {
        let e = read("Power: twin Volvo Penta IPS 600 435 hp diesel. Engine hours: 1,200 hrs (12/1/2023).").unwrap();
        assert_eq!((e.count, e.make.as_deref(), e.hp), (Some(2), Some("Volvo Penta"), Some(435)));
        assert_eq!(e.hours, vec![1200]);
        assert_eq!(e.hours_as_of.as_deref().and_then(as_of_date).as_deref(), Some("2023-12-01"));
    }
    #[test]
    fn no_maker_no_engine() {
        assert_eq!(read("The engine room is spotless and the man at the helm is happy"), None);
        assert_eq!(read("Engine: rebuilt, see survey"), None);
    }
    #[test]
    fn capital_cat_only() {
        assert_eq!(read("Main engines: CAT 3196 660hp").unwrap().make.as_deref(), Some("Caterpillar"));
        assert_eq!(read("Engines: the cat sleeps by the 300 hp outboard"), None);
    }
}
