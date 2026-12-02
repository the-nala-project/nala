//! Systems and block upgrades (migration 67, "the B-52 idea", BJ Dec 2 2026): reads saved listing pages and proposes
//! `system_refresh` facts on the hull, each dating one system block (propulsion, electronics, electrical, comfort, rig, hull):
//!   era     gear named on the page that was only sold from a known year (ref.tech_era, matched by the database's regex)
//!           -> {"system": "electronics", "year": 2017, "basis": "era", "detail": "Raymarine Axiom displays", "mention": "..."}
//!   stated  a year stated next to a refit word and a system word ("new 2019 Spectra watermaker", "engine rebuilt 2018")
//!           -> {"system": "comfort", "year": 2019, "basis": "stated", "detail": "watermaker", "mention": "..."}
//! Engine-record years are read by the database itself (gold.hull_system_evidence), not here.
//! Same page rules as the equipment reader (collector gear): loaded in bronze.source, linked to a hull. All PROPOSED.
//! Dry run by default; re-running adds nothing twice.

use crate::gear::{ceil, floor, hull_of_listing, visible_text};
use crate::uscg::{connect, finish};
use anyhow::Result;
use regex::Regex;
use serde_json::json;
use sqlx::Row;
use std::collections::{BTreeMap, BTreeSet};

/// Words that say something was done to the boat (a stated year needs one of these nearby)
const REFIT: &str = r"(?i)\b(new|newer|brand new|replaced|replacement|installed|install|rebuilt|rebuild|overhauled|overhaul|upgraded|upgrade|updated|repowered|repower|refit|refitted|rewired|re-?wired|recored|re-?cored|refinished|renewed|added|fitted|redone|re-?done|re-?bedded|rebedded|restored|painted|awlgripped|re-?rigged|re-?built|re-?powered|serviced and rebuilt)\b";
/// A year a refit could be in
const YEAR: &str = r"\b(19[5-9]\d|20[0-4]\d)\b";
/// After a year these words mean it is not a year (engine hours, prices, weights...)
const NOT_A_YEAR: &str = r"(?i)^\s*(\+|-?\s*hours?|-?\s*hrs|hp|lbs?|rpm|gal|gallons|nm|miles|ft|feet|'|cc|watts?|w\b|ah\b|amps?|series|psi)";

pub(crate) struct Sys { pub system: String, pub words: Regex }

/// The database's word boundaries (\m \M) become Rust's \b
pub(crate) fn rust_re(pg: &str) -> Result<Regex> {
    Ok(Regex::new(&format!("(?i){}", pg.replace(r"\m", r"\b").replace(r"\M", r"\b")))?)
}

/// Upkeep, not a refit: a year nearest one of these words is skipped (fresh bottom paint every spring is not a block)
const ROUTINE: &str = r"(?i)\b(bottom paint(ed)?|anti-?foul(ing)?|varnish(ed)?|brightwork|wax(ed)?|detailed|haul-?out|hauled|winteriz(ed|ation)|commissioned|serviced|survey(ed)?|bottom)\b";
/// Before a year these words mean it is a model or standard name, not a year ("NMEA 2000", "Series 2000"), or a date
const NOT_A_YEAR_BEFORE: &str = r"(?i)(\bnmea|\bseries|\bmodel|\bmk|\bmark|\btype|\bno\.?|#|/|\$)\s*$";
/// After a year: a model year or a date, not a refit ("a 1985 model", "2019-built")
const NOT_A_YEAR_AFTER: &str = r"(?i)^\s*(-?built|model\b|hull\b|launch|/)";
/// A year said as "new 2019 ...", "new (2019) ...", "new in May 2021 ...": the item follows the year
const NEW_BEFORE: &str = r"(?i)\b(new|brand new|newer)\s*(in\s+)?(\(\s*)?((jan|feb|mar|apr|may|jun|jul|aug|sep|sept|oct|nov|dec)[a-z]*\.?\s+)?$";

/// Years stated next to a refit word and a system word: (system, year, word, mention). `upto` = the page's year.
pub(crate) fn stated(text: &str, systems: &[Sys], upto: i32) -> Vec<(String, i32, String, String)> {
    let (year_re, refit, not_year) = (Regex::new(YEAR).unwrap(), Regex::new(REFIT).unwrap(), Regex::new(NOT_A_YEAR).unwrap());
    let (not_before, not_after, new_before, routine) = (Regex::new(NOT_A_YEAR_BEFORE).unwrap(), Regex::new(NOT_A_YEAR_AFTER).unwrap(),
        Regex::new(NEW_BEFORE).unwrap(), Regex::new(ROUTINE).unwrap());
    let verb_before = Regex::new(&format!(r"{}\s*(in\s+)?(\(\s*)?$", REFIT)).unwrap();
    let breaks = Regex::new(r"[.;•|!?]\s|:\s").unwrap();
    let commas = Regex::new(r",\s").unwrap();
    let mut out = Vec::new();
    let mut seen = BTreeSet::new();
    for m in year_re.find_iter(text) {
        let y: i32 = m.as_str().parse().unwrap_or(0);
        if y > upto { continue; }
        let head = &text[floor(text, m.start().saturating_sub(12))..m.start()];
        let tail = &text[m.end()..ceil(text, (m.end() + 12).min(text.len()))];
        if not_before.is_match(head) || not_after.is_match(tail) || not_year.is_match(tail) { continue; }
        // the phrase around the year: up to ~60 characters each way, cut at sentence and list breaks; it needs a refit word
        let (a, b) = (floor(text, m.start().saturating_sub(60)), ceil(text, (m.end() + 50).min(text.len())));
        let start = breaks.find_iter(&text[a..m.start()]).last().map(|x| a + x.end()).unwrap_or(a);
        let end = breaks.find(&text[m.end()..b]).map(|x| m.end() + x.start()).unwrap_or(b);
        let seg = &text[start..end];
        // the item the year belongs to: within the same list entry (cut at commas too)
        let s2 = commas.find_iter(&text[start..m.start()]).last().map(|x| start + x.end()).unwrap_or(start);
        let e2 = commas.find(&text[m.end()..end]).map(|x| m.end() + x.start()).unwrap_or(end);
        let (before, after) = (&text[s2..m.start()], &text[m.end()..e2]);
        // nearest word before (distance from its end to the year) and after, among the systems and the upkeep words
        let mut cands: Vec<(&str, &Regex)> = systems.iter().map(|s| (s.system.as_str(), &s.words)).collect();
        cands.push(("routine", &routine));
        let near_before = cands.iter().filter_map(|(sys, re)| re.find_iter(before).last().map(|w| (before.len() - w.end(), *sys, w.as_str().to_lowercase()))).min();
        let near_after = cands.iter().filter_map(|(sys, re)| re.find(after).map(|w| (w.start(), *sys, w.as_str().to_lowercase()))).min();
        let parenthesised = Regex::new(r"^\s*([)]|[-–,]\s*\d)").unwrap().is_match(after) && Regex::new(r"\(\s*((new|newer|replaced|installed|rebuilt|updated|upgraded)\s+)?(in\s+)?$").unwrap().is_match(&before.to_lowercase());
        // it needs a refit word, or an item named just before a year in brackets ("Starlink sat system (2023)": an equipment list)
        if !refit.is_match(seg) && !(parenthesised && near_before.as_ref().is_some_and(|x| x.0 <= 30)) { continue; }
        let pick = if parenthesised {
            near_before.or(near_after)            // "watermaker (2018)", "start battery (new 2026)"
        } else if new_before.is_match(before) {
            near_after.or(near_before)            // "new 2019 Spectra watermaker"
        } else if verb_before.is_match(before) {
            near_before                           // "chain replaced 2018 ...": the item is before, or not named
        } else {
            match (near_before, near_after) { (Some(x), Some(y)) => Some(if y.0 < x.0 { y } else { x }), (x, y) => x.or(y) }
        };
        let Some((_, system, word)) = pick else { continue };
        if system == "routine" || !seen.insert((system.to_string(), y)) { continue; }
        out.push((system.to_string(), y, word, format!("…{}…", seg.trim())));
    }
    out
}

pub async fn run(dirs: &[String], commit: bool) -> Result<()> {
    let mut conn = connect().await?;
    let mut tx = sqlx::Connection::begin(&mut conn).await?;
    let systems: Vec<Sys> = sqlx::query("SELECT system, words FROM ref.hull_system ORDER BY sort").fetch_all(&mut *tx).await?
        .iter().map(|r| Ok(Sys { system: r.get(0), words: rust_re(&r.get::<String, _>(1))? })).collect::<Result<_>>()?;
    let (mut pages, mut not_loaded, mut no_hull, mut added) = (0, 0, 0, 0);
    let mut per: BTreeMap<(String, String), u32> = BTreeMap::new();
    for dir in dirs {
        let manifest = std::fs::read_to_string(format!("{dir}/manifest.jsonl"))?;
        let mut seen = BTreeSet::new();
        for line in manifest.lines() {
            let m: serde_json::Value = serde_json::from_str(line)?;
            let (Some(url), Some(sha)) = (m["url"].as_str(), m["sha256"].as_str()) else { continue };
            if m["status"].as_u64() != Some(200) || !seen.insert((url.to_string(), sha.to_string())) { continue; }
            let Ok(html) = std::fs::read_to_string(format!("{dir}/{sha}.html")) else { continue };
            let Some(src) = sqlx::query("SELECT source_id, fetched_at::date::text, extract(year FROM fetched_at)::int FROM bronze.source WHERE url = $1 AND content_hash = $2")
                .bind(url).bind(sha).fetch_optional(&mut *tx).await? else { not_loaded += 1; continue };
            let (source_id, fetched, page_year): (i64, String, i32) = (src.get(0), src.get(1), src.get(2));
            let Some(hull) = hull_of_listing(&mut tx, url).await? else { no_hull += 1; continue };
            pages += 1;
            let text = visible_text(&html);
            let mut found: Vec<serde_json::Value> = Vec::new();
            // 1. tech era: the database's own regex engine, as for fitted features
            for f in sqlx::query(
                "SELECT system, label, year_from, regexp_instr($1, pattern, 1, 1, 0, 'i') FROM ref.tech_era
                  WHERE $1 ~* pattern AND year_from <= $2 ORDER BY system, year_from DESC")
                .bind(&text).bind(page_year).fetch_all(&mut *tx).await? {
                let (system, label, year, pos): (String, String, i32, i32) = (f.get(0), f.get(1), f.get(2), f.get(3));
                let at = text.char_indices().nth((pos.max(1) - 1) as usize).map(|(b, _)| b).unwrap_or(0);
                let mention = format!("…{}…", text[floor(&text, at.saturating_sub(40))..ceil(&text, (at + 50).min(text.len()))].trim());
                found.push(json!({"system": system, "year": year, "basis": "era", "detail": label, "mention": mention}));
            }
            // 2. years the listing states
            for (system, year, word, mention) in stated(&text, &systems, page_year) {
                found.push(json!({"system": system, "year": year, "basis": "stated", "detail": word, "mention": mention}));
            }
            for v in found {
                let exists = sqlx::query(
                    "SELECT 1 FROM core.claim WHERE entity_id = $1::uuid AND attribute = 'system_refresh' AND source_id = $2 AND recorded_to IS NULL
                       AND value->>'system' = $3 AND value->>'year' = $4 AND value->>'basis' = $5 AND value->>'detail' = $6")
                    .bind(&hull).bind(source_id).bind(v["system"].as_str()).bind(v["year"].to_string())
                    .bind(v["basis"].as_str()).bind(v["detail"].as_str()).fetch_optional(&mut *tx).await?;
                if exists.is_some() { continue; }
                sqlx::query(
                    "INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, basis, asserted_by, asserted_kind, confidence, note)
                     VALUES ($1::uuid, 'system_refresh', $2, daterange($3::date, NULL), $4, 'broker_claimed', 'collector:systems', 'agent', 'broker_claimed',
                             'system block dated from the listing page')")
                    .bind(&hull).bind(&v).bind(&fetched).bind(source_id).execute(&mut *tx).await?;
                added += 1;
                if !commit && added % 20 == 1 {
                    println!("  e.g. {:<11} {} {:<6} {}", v["system"].as_str().unwrap_or(""), v["year"], v["basis"].as_str().unwrap_or(""), v["mention"].as_str().unwrap_or(""));
                }
                *per.entry((v["system"].as_str().unwrap_or("").into(), v["basis"].as_str().unwrap_or("").into())).or_default() += 1;
            }
        }
    }
    println!("pages read: {pages}   system dates proposed: {added}   not loaded yet: {not_loaded}   no hull linked: {no_hull}");
    for ((s, b), n) in &per { println!("  {n:>4}  {s:<12} {b}"); }
    finish(tx, commit).await
}

#[cfg(test)]
mod tests {
    use super::*;
    fn sys() -> Vec<Sys> {
        vec![
            Sys { system: "propulsion".into(), words: rust_re(r"\m(engine|transmission|shaft)\M").unwrap() },
            Sys { system: "comfort".into(), words: rust_re(r"\m(water ?maker|holding tank)\M").unwrap() },
            Sys { system: "rig".into(), words: rust_re(r"\m(rigging|mainsail|main)\M").unwrap() },
        ]
    }
    fn s2() -> Vec<Sys> {
        let mut v = sys();
        v.push(Sys { system: "electrical".into(), words: rust_re(r"\m(batter(y|ies)|alternator)\M").unwrap() });
        v.push(Sys { system: "electronics".into(), words: rust_re(r"\m(starlink|radar|gps)\M").unwrap() });
        v
    }
    #[test]
    fn stated_years() {
        let s = sys();
        let r = stated("Engine valves overhauled 2018 (2) aluminum propane tanks", &s, 2026);
        assert_eq!(r[0].0, "propulsion"); assert_eq!(r[0].1, 2018);
        let r = stated("Galley stove. New 2019 Spectra watermaker. Transmission rebuilt 2025", &s, 2026);
        assert!(r.iter().any(|x| x.0 == "comfort" && x.1 == 2019));
        assert!(r.iter().any(|x| x.0 == "propulsion" && x.1 == 2025));
        // engine hours, prices and years with no refit word are not refits
        assert!(stated("Yanmar engine 2000 hours", &s, 2026).is_empty());
        assert!(stated("Built 1985 by Hinckley, engine Westerbeke", &s, 2026).is_empty());
        assert!(stated("New mainsail $2019", &s, 2026).is_empty());
        // standards, model years and hours-reading dates are not refits
        assert!(stated("new NMEA 2000 network backbone and engine", &s, 2026).is_empty());
        assert!(stated("a 1985 model with new rigging", &s, 2026).is_empty());
        assert!(stated("engine new 2020 (610 hours, 11/2026)", &s, 2026).iter().all(|x| x.1 != 2026));
        // the item next to the year wins: before a bare year, after "new"
        let r = stated("holding tank replaced 2002 Complete spares for engine", &s, 2026);
        assert_eq!((r[0].0.as_str(), r[0].1), ("comfort", 2002));
        let r = stated("New standing rigging, 2023 mainsail, a new (2019) Yanmar diesel engine", &s, 2026);
        assert!(r.iter().any(|x| x.0 == "rig" && x.1 == 2023));
        assert!(r.iter().any(|x| x.0 == "propulsion" && x.1 == 2019));
        let r = stated("anchor chain replaced 2018 Shurflo deck wash pump, holding tank 2019", &s, 2026);
        assert!(r.iter().all(|x| x.1 != 2018));
        let r = stated("Engine start battery (new 2026) with separate engine alternator", &s2(), 2026);
        assert_eq!(r[0].0, "electrical");
        let r = stated("Yanmar 4JH2-DTE 110 hp diesel engine – new 2020 (610 hours)", &s, 2026);
        assert!(r.iter().any(|x| x.0 == "propulsion" && x.1 == 2020));
        let r = stated("Icom radio Starlink sat system (2023) Garmin GPS", &s2(), 2026);
        assert!(r.iter().any(|x| x.0 == "electronics" && x.1 == 2023));
        let r = stated("holding tank (new 2020 – 495 hours) mainsail", &s, 2026);
        assert_eq!(r[0].0, "comfort");
        // upkeep is not a refit
        assert!(stated("New Bottom Paint (2026)", &s, 2026).is_empty());
        // a year after the page was read is not a refit
        assert!(stated("new standing rigging 2027", &s, 2026).is_empty());
    }
}
