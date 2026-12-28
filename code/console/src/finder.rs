//! Classic Buyer's Guide (/finder): a short questionnaire that ranks the sailing classes for a buyer and says why.
//! /finder?kind=power is the power version (BJ Dec 2): where you run, how fast, which style, from the power facts on the class
//! (power_style, hull_form, drive_type, cruise_speed_kn, range_nm) where we hold them
//! (business/MEMBERSHIP.md). Works from what we hold for every class (registered length and beam, years built, hulls on
//! file, asking prices) plus curated traits in ref.design_trait (rig, centerboard, draft, brightwork, galley, headroom,
//! transom) where BJ has filled them. What we do not know is said, never guessed.

use anyhow::Result;
use sqlx::{PgConnection, Row};
use std::collections::HashMap;

use crate::esc;

#[derive(serde::Deserialize, Default)]
pub struct Ask {
    #[serde(default)] pub water: String,   // thin / coastal / offshore
    #[serde(default)] pub crew: String,    // single / couple / crew / paid / captain
    #[serde(default)] pub budget: String,  // all-in USD, e.g. 150000
    #[serde(default)] pub era: String,     // 1960 / 1970 / 1980 / 1990 / 2000
    #[serde(default)] pub rig: String,     // sloop / cutter / yawl / ketch
    #[serde(default)] pub varnish: String, // love / some / none
    #[serde(default)] pub comfort: String, // sport / comfort
    #[serde(default)] pub kind: String,    // "" or sail / power
    #[serde(default)] pub speed: String,   // power: slow / cruise / fast
    #[serde(default)] pub style: String,   // power: downeast / express / trawler / sportfisherman / motor yacht / sedan
}

impl Ask {
    fn answered(&self) -> bool {
        [&self.water, &self.crew, &self.budget, &self.era, &self.rig, &self.varnish, &self.comfort, &self.speed, &self.style].iter().any(|s| !s.is_empty())
    }
    fn power(&self) -> bool { self.kind == "power" }
    fn budget(&self) -> Option<f64> {
        let d: String = self.budget.chars().filter(|c| c.is_ascii_digit()).collect();
        d.parse::<f64>().ok().filter(|v| *v > 0.0)
    }
}

#[derive(Clone)]
struct Class {
    id: String,
    name: String,
    hulls: i64,
    first: Option<i32>,
    last: Option<i32>,
    loa: Option<f64>,
    beam: Option<f64>,
    ask: Option<f64>,
    traits: HashMap<String, String>,
}

const SQL: &str = "SELECT g.design_id::text, g.design, g.hulls_on_file, g.first_year, g.last_year,
       coalesce((SELECT median_len::float8 FROM ref.design_cluster c WHERE c.design_id = g.design_id AND c.median_len IS NOT NULL ORDER BY c.boats DESC LIMIT 1),
                substring(g.design FROM '(?:^|\\s)([2-9][0-9])(?:\\s|$|[^0-9])')::float8) AS loa,
       (SELECT median_beam::float8 FROM ref.design_cluster c WHERE c.design_id = g.design_id AND c.median_beam IS NOT NULL ORDER BY c.boats DESC LIMIT 1) AS beam,
       (SELECT median_ask_today_usd::float8 FROM gold.design_price_trend t WHERE t.design_id = g.design_id AND t.median_ask_today_usd IS NOT NULL
         ORDER BY t.decade DESC LIMIT 1) AS ask,
       coalesce((SELECT jsonb_object_agg(trait, value) FROM ref.design_trait d WHERE d.design_id = g.design_id), '{}'::jsonb)
         || coalesce((SELECT jsonb_object_agg(c.attribute, c.value_text) FROM core.claim c WHERE c.entity_id = g.design_id AND c.status = 'accepted'
                       AND c.recorded_to IS NULL AND c.attribute IN ('power_style','hull_form','drive_type','cruise_speed_kn','max_speed_kn','range_nm')), '{}'::jsonb) AS traits
  FROM gold.design_production g
 WHERE g.hulls_on_file > 0
   AND gold.design_kind(g.design_id) = $1";

/// Every class of a kind with its figures: the whole catalog, so it is kept for 15 minutes
async fn classes(conn: &mut PgConnection, kind: &str) -> Result<std::sync::Arc<Vec<Class>>> {
    type Kept = HashMap<String, (std::time::Instant, std::sync::Arc<Vec<Class>>)>;
    static KEPT: std::sync::LazyLock<std::sync::Mutex<Kept>> = std::sync::LazyLock::new(Default::default);
    if let Some((t, v)) = KEPT.lock().expect("kept").get(kind) { if t.elapsed().as_secs() < 900 { return Ok(v.clone()) } }
    let v = std::sync::Arc::new(read_classes(conn, kind).await?);
    KEPT.lock().expect("kept").insert(kind.into(), (std::time::Instant::now(), v.clone()));
    Ok(v)
}
async fn read_classes(conn: &mut PgConnection, kind: &str) -> Result<Vec<Class>> {
    let have: bool = sqlx::query_scalar("SELECT to_regclass('ref.design_trait') IS NOT NULL").fetch_one(&mut *conn).await?;
    let sql = if have { SQL.to_string() } else { SQL.replace("(SELECT jsonb_object_agg(trait, value) FROM ref.design_trait d WHERE d.design_id = g.design_id)", "NULL::jsonb") };
    let rows = sqlx::query(sqlx::AssertSqlSafe(sql)).bind(kind).fetch_all(&mut *conn).await?;
    Ok(rows.into_iter().map(|r| {
        let t: Option<serde_json::Value> = r.get(8);
        let traits = t.and_then(|v| v.as_object().cloned()).unwrap_or_default().into_iter()
            .map(|(k, v)| (k, v.as_str().unwrap_or_default().to_lowercase())).collect();
        Class { id: r.get(0), name: r.get(1), hulls: r.get(2), first: r.get(3), last: r.get(4), loa: r.get(5), beam: r.get(6), ask: r.get(7), traits }
    }).collect())
}

/// The class's rig(s): curated first, else words in the class name ("Concordia Yawl", "Sou'wester Ketch")
fn rigs(c: &Class) -> Vec<String> {
    if let Some(r) = c.traits.get("rig") { return r.split(',').map(|s| s.trim().to_string()).filter(|s| !s.is_empty()).collect(); }
    let n = c.name.to_lowercase();
    ["yawl", "ketch", "cutter", "sloop", "schooner"].iter().filter(|w| n.contains(*w)).map(|w| w.to_string()).collect()
}
fn centerboard(c: &Class) -> Option<bool> {
    if let Some(v) = c.traits.get("centerboard") { return Some(v.starts_with('y')); }
    let n = c.name.to_lowercase();
    if n.contains("c/b") || n.contains(" cb") || n.contains("centerboard") || n.contains("centreboard") { Some(true) } else { None }
}
fn num(c: &Class, k: &str) -> Option<f64> { c.traits.get(k).and_then(|v| v.parse().ok()) }

fn money(v: f64) -> String {
    let k = (v / 1000.0).round() as i64;
    if k >= 1000 { format!("${:.1}M", v / 1_000_000.0) } else { format!("${k}k") }
}

/// Power: score one class against the answers (same shape as the sail score)
fn score_power(c: &Class, a: &Ask) -> (i32, Vec<String>, Vec<String>, Vec<&'static str>) {
    let (mut s, mut good, mut bad, mut unk) = (0i32, Vec::new(), Vec::new(), Vec::new());
    let loa = c.loa;
    let style = c.traits.get("power_style").cloned();
    let form = c.traits.get("hull_form").cloned();
    let jet = c.traits.get("drive_type").map(|d| d == "jet").unwrap_or(false);
    let cruise = num(c, "cruise_speed_kn");
    let range = num(c, "range_nm");
    match a.water.as_str() {
        "thin" => {
            if jet { s += 3; good.push("waterjets: no running gear below her, so thin water is no worry".into()) }
            match num(c, "draft_ft") {
                Some(d) if d <= 3.0 => { s += 3; good.push(format!("{d:.1} ft draft suits thin water")) }
                Some(d) if d > 4.5 => { s -= 2; bad.push(format!("{d:.1} ft draft is a lot for thin water")) }
                Some(_) => {}
                None if !jet => unk.push("draft"),
                None => {}
            }
            if style.as_deref() == Some("sportfisherman") { s -= 1; bad.push("a sportfisherman draws and wants open water".into()) }
        }
        "offshore" => {
            match loa {
                Some(l) if l >= 42.0 => { s += 2; good.push(format!("{l:.0} ft: offshore length")) }
                Some(l) if l < 34.0 => { s -= 2; bad.push(format!("{l:.0} ft is small for open water")) }
                _ => {}
            }
            match range { Some(r) if r >= 300.0 => { s += 2; good.push(format!("about {r:.0} nm range")) } Some(r) if r < 200.0 => { s -= 1; bad.push(format!("about {r:.0} nm range")) } Some(_) => {} None => unk.push("range") }
            if matches!(style.as_deref(), Some("sportfisherman" | "trawler" | "motor yacht")) { s += 1; good.push(format!("a {}: built for open water", style.as_deref().unwrap_or(""))) }
        }
        "coastal" => if let Some(l) = loa { if (30.0..=50.0).contains(&l) { s += 1; good.push(format!("{l:.0} ft: a handy coastal boat")) } },
        _ => {}
    }
    match a.speed.as_str() {
        "slow" => match (style.as_deref(), form.as_deref()) {
            (Some("trawler"), _) | (_, Some("displacement")) => { s += 3; good.push("a displacement or trawler hull: easy on fuel at 7-10 kn".into()) }
            (_, Some("semi-displacement")) => { s += 1; good.push("semi-displacement: happy slow, can hurry".into()) }
            (Some("sportfisherman" | "express"), _) => { s -= 2; bad.push(format!("a {} wants to run fast", style.as_deref().unwrap_or(""))) }
            (None, None) => unk.push("hull form"),
            _ => {}
        },
        "fast" => match (cruise, style.as_deref(), form.as_deref()) {
            (Some(k), _, _) if k >= 25.0 => { s += 3; good.push(format!("cruises about {k:.0} kn")) }
            (Some(k), _, _) if k < 15.0 => { s -= 3; bad.push(format!("cruises about {k:.0} kn")) }
            (_, Some("trawler"), _) | (_, _, Some("displacement")) => { s -= 3; bad.push("a trawler hull: 7-10 kn".into()) }
            (_, Some("express" | "sportfisherman" | "downeast"), _) | (_, _, Some("planing")) => { s += 2; good.push("a planing hull: 25 kn and up".into()) }
            _ => unk.push("cruising speed"),
        },
        "cruise" => match (style.as_deref(), form.as_deref()) {
            (Some("downeast" | "express" | "sedan"), _) | (_, Some("semi-displacement")) => { s += 2; good.push("a sea-kindly hull that cruises in the high teens to mid-20s".into()) }
            (None, None) => unk.push("hull form"),
            _ => {}
        },
        _ => {}
    }
    if !a.style.is_empty() {
        match style.as_deref() {
            Some(st) if st == a.style => { s += 3; good.push(format!("a {st}")) }
            Some(st) => { s -= 2; bad.push(format!("a {st}, not a {}", a.style)) }
            None => unk.push("style"),
        }
    }
    if let Some(l) = loa {
        match a.crew.as_str() {
            "paid" | "captain" => professional(a.crew.as_str(), l, &mut s, &mut good, &mut bad),
            "single" => if l <= 42.0 { s += 2; good.push(format!("{l:.0} ft is manageable alone")) } else if l > 50.0 { s -= 3; bad.push(format!("{l:.0} ft is a lot of boat for one")) },
            "couple" => if (32.0..=52.0).contains(&l) { s += 2; good.push(format!("{l:.0} ft: right for a couple")) } else if l > 60.0 { s -= 2; bad.push(format!("{l:.0} ft wants a captain or crew")) },
            "crew" => if l >= 46.0 { s += 2; good.push(format!("{l:.0} ft: room for a crowd")) } else if l < 36.0 { s -= 1; bad.push(format!("{l:.0} ft is snug for a crowd")) },
            _ => {}
        }
    } else if !a.crew.is_empty() { unk.push("length") }
    common(c, a, &mut s, &mut good, &mut bad, &mut unk);
    (s, good, bad, unk)
}

/// Run by professionals (BJ Dec 12 2026): paid crew need a berth of their own; a captain often lives aboard, moves her between
/// weekends and manages the yard work, so is worth having from a somewhat smaller boat up
fn professional(who: &str, l: f64, s: &mut i32, good: &mut Vec<String>, bad: &mut Vec<String>) {
    let (yes, no, fits, small) = if who == "paid" { (50.0, 42.0, "room for paid crew to live aboard", "no room for paid crew to live aboard") }
        else { (45.0, 36.0, "room for a captain to live aboard, and enough boat to need one", "a small boat for a full-time captain, and nowhere for one to live") };
    if l >= yes { *s += 2; good.push(format!("{l:.0} ft: {fits}")) } else if l < no { *s -= 2; bad.push(format!("{l:.0} ft: {small}")) }
}

/// Budget, era, comfort and hulls on file: the same for sail and power
fn common(c: &Class, a: &Ask, s: &mut i32, good: &mut Vec<String>, bad: &mut Vec<String>, unk: &mut Vec<&'static str>) {
    if let Some(b) = a.budget() {
        match c.ask {
            Some(p) if p <= b * 0.6 => { *s += 3; good.push(format!("asking about {} today: leaves room for the first-year work", money(p))) }
            Some(p) if p <= b => { *s += 2; good.push(format!("asking about {} today: inside your budget", money(p))) }
            Some(p) if p <= b * 1.25 => { bad.push(format!("asking about {} today: a stretch", money(p))) }
            Some(p) => { *s -= 4; bad.push(format!("asking about {} today: over budget", money(p))) }
            None => unk.push("asking prices"),
        }
    }
    if let Ok(dec) = a.era.parse::<i32>() {
        match (c.first, c.last) {
            (Some(f), Some(l)) if f <= dec + 9 && l >= dec => { *s += 2; good.push(format!("built in the {dec}s")) }
            (Some(f), Some(l)) => { *s -= 1; bad.push(format!("built {f}–{l}, not the {dec}s")) }
            _ => unk.push("years built"),
        }
    }
    if a.comfort == "comfort" {
        match (c.traits.get("galley").map(String::as_str), num(c, "headroom_ft")) {
            (Some("real"), _) => { *s += 2; good.push("a real galley".into()) }
            (_, Some(h)) if h >= 6.2 => { *s += 1; good.push(format!("{h:.1} ft headroom")) }
            (Some("basic"), _) => { *s -= 1; bad.push("a basic galley".into()) }
            (None, None) => if let Some(l) = c.loa { if l >= 40.0 { *s += 1; good.push(format!("{l:.0} ft: room for a proper galley and head")) } else if l < 34.0 { *s -= 1; bad.push(format!("{l:.0} ft: camping comforts")) } } else { unk.push("galley") },
            _ => {}
        }
    }
    if c.hulls >= 25 { *s += 1; good.push(format!("{} hulls on file: plenty to choose from", c.hulls)) }
}

/// Score one class against the answers: (score, reasons for, reasons against, unknowns)
fn score(c: &Class, a: &Ask) -> (i32, Vec<String>, Vec<String>, Vec<&'static str>) {
    let (mut s, mut good, mut bad, mut unk) = (0i32, Vec::new(), Vec::new(), Vec::new());
    let loa = c.loa;
    let draft = num(c, "draft_ft");
    let cb = centerboard(c);
    match a.water.as_str() {
        "thin" => {
            if cb == Some(true) { s += 3; good.push("centerboard: she'll go where the keelboats can't".into()) }
            match draft {
                Some(d) if d <= 5.0 => { s += 3; good.push(format!("{d:.1} ft draft suits thin water")) }
                Some(d) if d > 6.0 => { s -= 3; bad.push(format!("{d:.1} ft draft is a lot for thin water")) }
                Some(_) => {}
                None if cb.is_none() => unk.push("draft"),
                None => {}
            }
            if let Some(l) = loa { if l > 46.0 { s -= 1; bad.push(format!("{l:.0} ft is big for gunkholing")) } }
        }
        "offshore" => {
            match loa {
                Some(l) if l >= 38.0 => { s += 2; good.push(format!("{l:.0} ft: offshore length")) }
                Some(l) if l < 34.0 => { s -= 2; bad.push(format!("{l:.0} ft is small for open-ocean passages")) }
                _ => {}
            }
            if cb == Some(true) { s -= 1; bad.push("a centerboarder: fine offshore for some, a worry for others".into()) }
            if let (Some(l), Some(b)) = (loa, c.beam) { if b / l < 0.31 { s += 1; good.push("a narrow, sea-kindly hull form".into()) } }
        }
        "coastal" => if let Some(l) = loa { if (32.0..=48.0).contains(&l) { s += 1; good.push(format!("{l:.0} ft: a handy coastal cruiser")) } },
        _ => {}
    }
    if let Some(l) = loa {
        match a.crew.as_str() {
            "paid" | "captain" => professional(a.crew.as_str(), l, &mut s, &mut good, &mut bad),
            "single" => if l <= 40.0 { s += 2; good.push(format!("{l:.0} ft is manageable singlehanded")) } else if l > 46.0 { s -= 3; bad.push(format!("{l:.0} ft is a lot of boat for one")) },
            "couple" => if (34.0..=47.0).contains(&l) { s += 2; good.push(format!("{l:.0} ft: right for a couple")) } else if l > 54.0 { s -= 2; bad.push(format!("{l:.0} ft wants more than two")) },
            "crew" => if l >= 44.0 { s += 2; good.push(format!("{l:.0} ft: room for a crew")) } else if l < 36.0 { s -= 1; bad.push(format!("{l:.0} ft is snug for a full crew")) },
            _ => {}
        }
    } else if !a.crew.is_empty() { unk.push("length") }
    if !a.rig.is_empty() {
        let r = rigs(c);
        if r.iter().any(|x| x == &a.rig) { s += 3; good.push(format!("comes as a {}", a.rig)) }
        else if !r.is_empty() { s -= 2; bad.push(format!("a {}, not a {}", r.join(" or "), a.rig)) }
        else { unk.push("rig") }
    }
    if !a.varnish.is_empty() {
        match c.traits.get("brightwork").map(String::as_str) {
            Some(bw) => {
                let fit = matches!((a.varnish.as_str(), bw), ("love", "lots") | ("some", "some") | ("none", "little"));
                let clash = matches!((a.varnish.as_str(), bw), ("none", "lots") | ("love", "little"));
                if fit { s += 2; good.push(format!("{bw} brightwork, as you like it")) } else if clash { s -= 2; bad.push(format!("{bw} brightwork")) }
            }
            None => unk.push("brightwork"),
        }
    }
    common(c, a, &mut s, &mut good, &mut bad, &mut unk);
    (s, good, bad, unk)
}

/// The answers in a few words, above the results
fn asked(a: &Ask) -> String {
    let word = |k: &str, v: &str| -> String { match (k, v) {
        ("water", "thin") => "thin water", ("water", "coastal") => "coastal", ("water", "offshore") => "offshore",
        ("crew", "single") => "singlehanded", ("crew", "couple") => "a couple", ("crew", "crew") => "a crew", ("crew", "paid") => "paid crew", ("crew", "captain") => "a captain / project manager",
        ("varnish", "love") => "loves varnish", ("varnish", "some") => "some varnish", ("varnish", "none") => "no varnish",
        ("comfort", "comfort") => "real comfort below", ("comfort", "sport") => "good sports",
        ("speed", "slow") => "slow and far", ("speed", "cruise") => "a good clip", ("speed", "fast") => "fast",
        _ => return esc(v) }.to_string() };
    let mut out: Vec<String> = [("water", &a.water), ("crew", &a.crew), ("rig", &a.rig), ("varnish", &a.varnish), ("comfort", &a.comfort), ("speed", &a.speed), ("style", &a.style)]
        .iter().filter(|(_, v)| !v.is_empty()).map(|(k, v)| word(k, v)).collect();
    if !a.era.is_empty() { out.push(format!("{}s", esc(&a.era))) }
    if !a.budget.trim().is_empty() { out.push(format!("up to ${}", esc(a.budget.trim().trim_start_matches('$')))) }
    out.join(", ")
}

fn radio(name: &str, cur: &str, opts: &[(&str, &str)]) -> String {
    opts.iter().map(|(v, l)| format!(r#"<label><input type="radio" name="{name}" value="{v}"{}> {l}</label>"#, if *v == cur { " checked" } else { "" })).collect()
}

/// What a captain does (BJ Dec 12 2026), under the "who runs the boat" question
const CAPTAIN: &str = r#"<p class="muted"><small>A captain looks after the boat for the owner, and often lives aboard: doubles the lines when a front comes through,
moves her during the week to wherever the owner wants her for the next weekend or regatta, does the routine work, and manages the yard for the rest.
The good ones are family heirlooms: they go with the boat. If the captain comes with her, take the captain.</small></p>"#;

fn form_power(a: &Ask) -> String {
    format!(r#"<form class="finder" method="get" action="/finder"><input type="hidden" name="kind" value="power">
<fieldset><legend>Where do you run?</legend>{}</fieldset>
<fieldset><legend>How fast do you want to go?</legend>{}</fieldset>
<fieldset><legend>Which kind of boat?</legend>{}</fieldset>
<fieldset><legend>Who runs the boat?</legend>{}{CAPTAIN}</fieldset>
<fieldset><legend>All-in budget (price plus the first year's work)</legend><label>$ <input name="budget" inputmode="numeric" size="10" placeholder="250,000" value="{}"></label></fieldset>
<fieldset><legend>Which era speaks to you?</legend>{}</fieldset>
<fieldset><legend>Do your guests need a real galley and a hot shower?</legend>{}</fieldset>
<p><button class="ok">Find my classes</button> <a href="/finder?kind=power">Start over</a></p></form>"#,
        radio("water", &a.water, &[("thin", "Thin water (Chesapeake, Bahamas, coastal Florida waters)"), ("coastal", "Coastal: day trips and weekends"), ("offshore", "Offshore: the canyons, Bermuda, the Bahamas crossing")]),
        radio("speed", &a.speed, &[("", "Don't care"), ("slow", "Slow and far: 7-10 kn, easy on fuel"), ("cruise", "A good clip: high teens to mid-20s"), ("fast", "Fast: 25 kn and up")]),
        radio("style", &a.style, &[("", "Any"), ("downeast", "Downeast"), ("express", "Express"), ("trawler", "Trawler"), ("sportfisherman", "Sportfisherman"), ("motor yacht", "Motor yacht"), ("sedan", "Sedan / flybridge")]),
        radio("crew", &a.crew, &[("single", "Me, alone"), ("couple", "A couple"), ("crew", "Family and friends"), ("paid", "Paid crew"), ("captain", "A captain / project manager")]),
        esc(&a.budget),
        radio("era", &a.era, &[("", "Any"), ("1960", "1960s"), ("1970", "1970s"), ("1980", "1980s"), ("1990", "1990s"), ("2000", "2000s")]),
        radio("comfort", &a.comfort, &[("", "Don't care"), ("sport", "They'll rough it"), ("comfort", "They need comfort")]),
    )
}

fn form(a: &Ask) -> String {
    format!(r#"<form class="finder" method="get" action="/finder">
<fieldset><legend>Where do you sail?</legend>{}</fieldset>
<fieldset><legend>Who handles the boat?</legend>{}{CAPTAIN}</fieldset>
<fieldset><legend>All-in budget to get her sailing (price plus the first year's work)</legend><label>$ <input name="budget" inputmode="numeric" size="10" placeholder="200,000" value="{}"></label>
<p class="muted"><small>Nala's general rule is at least $200,000 all in: the price plus what it takes to put her right. <a href="/guide/cheap-classic">Why</a></small></p></fieldset>
<fieldset><legend>Which era speaks to you?</legend>{}</fieldset>
<fieldset><legend>Sloop, cutter, yawl or ketch?</legend>{}</fieldset>
<fieldset><legend>How do you feel about varnish?</legend>{}</fieldset>
<fieldset><legend>Who sails with you, and do they need a real galley and a hot shower?</legend>{}</fieldset>
<p><button class="ok">Find my classes</button> <a href="/finder">Start over</a></p></form>"#,
        radio("water", &a.water, &[("thin", "Thin water (Chesapeake, Bahamas, coastal Florida waters)"), ("coastal", "Coastal: day hops and weekends"), ("offshore", "Offshore: Bermuda and beyond")]),
        radio("crew", &a.crew, &[("single", "Me, alone"), ("couple", "A couple"), ("crew", "A crew of friends"), ("paid", "Paid crew"), ("captain", "A captain / project manager")]),
        esc(&a.budget),
        radio("era", &a.era, &[("", "Any"), ("1960", "1960s"), ("1970", "1970s"), ("1980", "1980s"), ("1990", "1990s"), ("2000", "2000s")]),
        radio("rig", &a.rig, &[("", "Don't care"), ("sloop", "Sloop"), ("cutter", "Cutter"), ("yawl", "Yawl"), ("ketch", "Ketch")]),
        radio("varnish", &a.varnish, &[("", "Don't care"), ("love", "I love it: it's therapy"), ("some", "Some is fine"), ("none", "None, thank you")]),
        radio("comfort", &a.comfort, &[("", "Don't care"), ("sport", "Good sports: they'll rough it"), ("comfort", "They need comfort")]),
    )
}

const SAIL_LINKS: &str = r##"<p><a href="/guide/who-yah-got">Who yah got? Good boats, side by side</a></p>
<p><a href="/guide/do-you-really-want-to">Do you really want to do this? The bad cop and the good cop</a></p>
<p><a href="/guide/where-dreams-meet-heartbreak">Where dreams meet heartbreak: poor ZARIK</a></p>
<p><a href="#condo-or-passage">Before you shop: condo or passage?</a></p>
<p><a href="#speak-boat">Does your broker speak boat?</a></p>
<p><a href="#good-witch">Are you a good witch, or a bad witch?</a></p>
<p><a href="#two-wheels">What two wheels are telling you</a></p>
<p><a href="#fix-first">What to fix first</a></p>
<p><a href="#get-at-it">Can you get at it?</a></p>
<p><a href="#one-good-head">One good head beats three</a></p>
<p><a href="#duesenberg">Why no two are alike: every one is a Duesenberg</a></p>
<p><a href="#paint-last">Paint comes last</a></p>
<p><a href="#accustomed-to">The style she is accustomed to</a></p>
<p><a href="#jib-and-jigger">Jib and jigger: why a yawl has two masts</a></p>
<p><a href="#yard-bills">Even the pros guess low</a></p>
<p><a href="#where-to-sail">Where will you sail her?</a></p>
<p><a href="#pick-the-yard">Boatyard pirates: pick the yard before you pick the boat</a></p>
<p><a href="#old-boats-win">The old boats keep winning: the Cal 40 and the Bermuda Race</a></p>
<p><a href="#on-a-budget">Pedigree on a budget</a></p>
<p><a href="#small-fortune">How to make a small fortune</a></p>"##;
const POWER_ESSAYS: &str = r##"<p><a href="#small-fortune">How to make a small fortune</a></p>
<p class="muted"><i>More essays for power buyers are being written.</i></p>"##;
fn essays(power: bool) -> String { if power { crate::editorial::buyers_essay("small-fortune") } else { crate::editorial::buyers_essays() } }

pub async fn page(conn: &mut PgConnection, a: &Ask) -> Result<String> {
    let power = a.power();
    let tabs = if power { r#"<a href="/finder">Sail</a> · <b>Power</b>"# } else { r#"<b>Sail</b> · <a href="/finder?kind=power">Power</a>"# };
    let mut h = format!(r##"<article class="report finder-page"><p class="kicker">Classic Buyer's Guide</p><p class="tabs">{tabs}</p><h1>Which classic is right for you?</h1>
<p class="muted">Seven plain questions. We rank the {} classes on file and say why: each answer for or against her, and what we don't know yet.
Then open the Class Profile, and buy the Hull Dossier on the boat you're serious about.</p>
"##, if power { "power" } else { "sailing" });
    // the essays are about sail; the power tab gets its own once BJ writes them (BJ Dec 28 2026)
    h += if power { POWER_ESSAYS } else { SAIL_LINKS };
    let questions = if power { form_power(a) } else { form(a) };
    if !a.answered() { return Ok(h + &questions + &essays(power) + "</article>") }
    {
        let mut all: Vec<(i32, Class, Vec<String>, Vec<String>, Vec<&'static str>)> = classes(conn, if power { "power" } else { "sail" }).await?.iter().cloned()
            .map(|c| { let (s, g, b, u) = if power { score_power(&c, a) } else { score(&c, a) }; (s, c, g, b, u) }).collect();
        all.sort_by(|x, y| y.0.cmp(&x.0).then(y.1.hulls.cmp(&x.1.hulls)));
        h += &format!(r##"<p><b>You asked for:</b> {} · <a href="#questions">change your answers</a></p><h2>Your classes</h2><ol class="finder-results">"##, asked(a));
        for (s, c, good, bad, unk) in all.iter().take(12) {
            let years = match (c.first, c.last) { (Some(f), Some(l)) if f != l => format!("{f}–{l}"), (Some(f), _) => f.to_string(), _ => String::new() };
            let facts = [c.loa.map(|l| format!("{l:.0} ft")), (!years.is_empty()).then_some(years), Some(format!("{} hull{} on file", c.hulls, if c.hulls == 1 { "" } else { "s" })),
                         c.ask.map(|p| format!("asking about {} today", money(p)))].into_iter().flatten().collect::<Vec<_>>().join(" · ");
            h += &format!(r#"<li><a href="/class/{}"><b>{}</b></a> <small class="muted">{facts} · fit {s}</small>"#, crate::public::slug(&c.name), esc(&c.name));
            if !good.is_empty() { h += &format!(r#"<div class="pro">✓ {}</div>"#, esc(&good.join("; "))) }
            if !bad.is_empty() { h += &format!(r#"<div class="con">✗ {}</div>"#, esc(&bad.join("; "))) }
            if !unk.is_empty() { h += &format!(r#"<div class="muted"><small>Not on file yet: {}</small></div>"#, unk.join(", ")) }
            h += "</li>";
        }
        h += r#"</ol><p class="muted"><small>Asking prices are medians of listings we have seen, in today's dollars; length is the registered length.
A rank is a starting point for your own homework, not advice: have every boat surveyed.</small></p>"#;
    }
    // answered: the classes come first (a texted link must show its answer), the questions below to change them
    Ok(h + r#"<h2 id="questions">Change your answers</h2>"# + &questions + &essays(power) + "</article>")
}

/// "Similar classes" on a Class Profile (BJ Dec 2, after xplor's "similar yachts"): the same kind (sail or power), within about
/// 4 ft of her length and built in overlapping years, closest first, other yards before her own builder's other models
pub async fn similar(conn: &mut PgConnection, design: &str) -> Result<String> {
    let power: bool = sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM core.claim v WHERE v.entity_id = $1::uuid AND v.attribute = 'vessel_type'
          AND v.value_text = 'power' AND v.status = 'accepted' AND v.recorded_to IS NULL)").bind(design).fetch_one(&mut *conn).await?;
    let all = classes(conn, if power { "power" } else { "sail" }).await?;
    let Some(me) = all.iter().find(|c| c.id == design) else { return Ok(String::new()) };
    let (Some(len), Some(f0), Some(l0)) = (me.loa, me.first, me.last) else { return Ok(String::new()) };
    let word = |n: &str| n.split_whitespace().next().unwrap_or("").to_lowercase();
    let mut near: Vec<(f64, &Class)> = all.iter()
        .filter(|c| c.id != me.id && c.hulls >= 2)
        .filter_map(|c| {
            let (l, f, z) = (c.loa?, c.first?, c.last?);
            if (l - len).abs() > 4.0 || f > l0 + 5 || z < f0 - 5 { return None; }
            let same_yard = word(&c.name) == word(&me.name);
            Some(((l - len).abs() + if same_yard { 3.0 } else { 0.0 }, c))
        }).collect();
    near.sort_by(|a, b| a.0.partial_cmp(&b.0).unwrap_or(std::cmp::Ordering::Equal).then(b.1.hulls.cmp(&a.1.hulls)));
    if near.is_empty() { return Ok(String::new()); }
    let items: Vec<String> = near.iter().take(6).map(|(_, c)| {
        let years = match (c.first, c.last) { (Some(f), Some(l)) if f != l => format!("{f}–{l}"), (Some(f), _) => f.to_string(), _ => String::new() };
        format!(r#"<li><a href="/class/{}">{}</a> <small class="muted">{} ft · {years} · {} on file{}</small></li>"#, crate::public::slug(&c.name), esc(&c.name),
            c.loa.map(|l| format!("{l:.0}")).unwrap_or_default(), c.hulls, c.ask.map(|p| format!(" · asking about {}", money(p))).unwrap_or_default())
    }).collect();
    Ok(format!(r#"<section class="report"><h2>Similar classes</h2><p class="muted">The same size and era, from other yards first: worth a look if you like her.</p><ul>{}</ul>
<p><small><a href="/finder{}">Rank every {} class for you in the Buyer's Guide</a></small></p></section>"#,
        items.join(""), if power { "?kind=power" } else { "" }, if power { "power" } else { "sailing" }))
}

#[cfg(test)]
mod tests {
    use super::*;
    /// paid crew or a captain: the bigger boat ranks first, sail and power, and both choices are on both forms
    #[test]
    fn professionals_rank_bigger_boats_first() {
        let boat = |l: f64| Class { id: String::new(), name: String::new(), hulls: 1, first: None, last: None, loa: Some(l), beam: None, ask: None, traits: HashMap::new() };
        for who in ["paid", "captain"] {
            let a = Ask { crew: who.into(), ..Default::default() };
            assert!(score(&boat(58.0), &a).0 > score(&boat(32.0), &a).0);
            assert!(score_power(&boat(58.0), &a).0 > score_power(&boat(32.0), &a).0);
            assert!(form(&a).contains(&format!(r#"value="{who}" checked"#)) && form_power(&a).contains(&format!(r#"value="{who}" checked"#)));
            assert_ne!(asked(&a), who);
        }
    }
}
