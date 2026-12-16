//! Generic broker reader (Claude's file; BJ Nov 27: "make them as generic as possible to mitigate maintenance").
//! One reader for any broker site, so a new broker is usually a line in data/broker_sites.csv, not new code.
//!
//! Order of evidence (most stable first):
//!   1. schema.org structured data (JSON-LD Product / Vehicle / Boat / Offer, including @graph): sites keep it for Google
//!   2. label/value pairs anywhere on the page: <dt>/<dd>, table rows, "Label: value", or a label line followed by a value line
//!      (stopping where the site's "similar boats" strip starts: `stop` in the config)
//!   3. the page address: "1971-hinckley-bermuda-40-mk-ii-40-2765775" -> year, make, model, listing id
//! Labels go through one dictionary (Length = LOA = Length Overall; Builder = Make = Manufacturer = Brand ...).
//! A page that says it is a power boat (type/category Power, Motor Yacht, Trawler, Express ...) is dropped.

use crate::listing::Listing;
use anyhow::Result;
use serde_json::Value;
use url::Url;

/// Which field a page label means
#[derive(Clone, Copy, PartialEq, Debug)]
enum Field { Loa, Beam, Draft, Year, Make, Model, Designer, Hull, Displacement, Ballast, Kind, Location, Price, Name }

/// The label dictionary: lower-case label text -> field
const LABELS: [(&str, Field); 48] = [
    ("length", Field::Loa), ("loa", Field::Loa), ("boat length", Field::Loa), ("length overall (loa)", Field::Loa), ("length overall", Field::Loa), ("length (loa)", Field::Loa), ("l.o.a.", Field::Loa),
    ("beam", Field::Beam), ("max beam", Field::Beam), ("width", Field::Beam),
    ("draft", Field::Draft), ("max draft", Field::Draft), ("draft (max)", Field::Draft), ("draft - max", Field::Draft), ("draught", Field::Draft),
    ("year", Field::Year), ("year built", Field::Year), ("model year", Field::Year), ("built", Field::Year),
    ("make", Field::Make), ("builder", Field::Make), ("manufacturer", Field::Make), ("brand", Field::Make),
    ("model", Field::Model),
    ("designer", Field::Designer), ("naval architect", Field::Designer), ("design", Field::Designer),
    ("hull material", Field::Hull), ("hull", Field::Hull), ("construction", Field::Hull),
    ("displacement", Field::Displacement), ("ballast", Field::Ballast),
    ("type", Field::Kind), ("category", Field::Kind), ("class", Field::Kind), ("boat type", Field::Kind),
    ("location", Field::Location), ("lying", Field::Location), ("located", Field::Location),
    ("price", Field::Price), ("asking", Field::Price), ("asking price", Field::Price), ("yacht price", Field::Price),
    ("list price", Field::Price), ("sale price", Field::Price), ("our price", Field::Price),
    ("vessel name", Field::Name),
    ("name", Field::Name),            // CMAF: "Name: Nellie" (exact label only; the value must look like a boat name)
];

/// Two-word makes in page addresses
const MULTIWORD: [(&str, &str); 12] = [
    ("little-harbor", "Little Harbor"), ("nautor-swan", "Nautor Swan"), ("lyman-morse", "Lyman-Morse"),
    ("palmer-johnson", "Palmer Johnson"), ("van-de-stadt", "Van de Stadt"), ("pacific-seacraft", "Pacific Seacraft"),
    ("island-packet", "Island Packet"), ("hank-hinckley", "Hank Hinckley"), ("brooklin-boat-yard", "Brooklin Boat Yard"),
    ("hallberg-rassy", "Hallberg-Rassy"), ("sparkman-stephens", "Sparkman & Stephens"), ("cabo-rico", "Cabo Rico"),
];


pub fn parse(url: &Url, page: &str, listing_path: &str, stop: &str) -> Result<Option<Listing>> {
    if !listing_path.is_empty() && !url.path().contains(listing_path) {
        return Ok(None);
    }
    let slug = crate::scope::slug_of(url);
    let mut l = Listing { source_url: url.to_string(), ..Default::default() };
    if let Some((_, v)) = url.query_pairs().find(|(k, _)| k == "vessel") { l.yachtbroker_id = Some(v.to_string()); }

    // 1. structured data
    let mut kinds: Vec<String> = Vec::new();
    for v in json_ld(page) {
        for item in items(&v) {
            let t = item["@type"].as_str().unwrap_or("").to_lowercase();
            if !matches!(t.as_str(), "product" | "vehicle" | "boat" | "offer" | "individualproduct") {
                continue;
            }
            let s = |k: &str| item[k].as_str().map(str::to_string).filter(|x| !x.trim().is_empty());
            l.make = l.make.take().or_else(|| item["brand"]["name"].as_str().or(item["manufacturer"]["name"].as_str()).map(str::to_string))
                .or_else(|| s("brand")).or_else(|| s("manufacturer"));
            l.model = l.model.take().or_else(|| s("model"));
            l.year = l.year.or_else(|| ["productionDate", "vehicleModelDate", "modelDate", "releaseDate"].iter()
                .find_map(|k| item[*k].as_str().and_then(|y| y.get(..4)).and_then(|y| y.parse().ok())));
            if l.boat_name.is_none() {
                l.boat_name = item["name"].as_str().and_then(|n| n.split_once(" — ").or(n.split_once(" - ")))
                    .map(|(_, b)| b.trim().to_string()).filter(|b| !b.is_empty() && b.len() < 40);
            }
            let offer = if item["offers"].is_array() { item["offers"][0].clone() } else { item["offers"].clone() };
            let offer = if t == "offer" { item.clone() } else { offer };
            if l.asking_price.is_none() {
                l.asking_price = offer["price"].as_f64().or_else(|| offer["price"].as_str().and_then(|p| p.replace(',', "").parse().ok()))
                    .filter(|p| *p > 0.0).and_then(rust_decimal::Decimal::from_f64_retain).map(|d| d.round_dp(2));
                l.price_currency = offer["priceCurrency"].as_str().map(str::to_string);
                l.availability = offer["availability"].as_str().map(|a| a.rsplit('/').next().unwrap_or(a).to_string());
            }
            if let Some(c) = s("category") { kinds.push(c); }
            if let Some(props) = item["additionalProperty"].as_array() {
                for p in props {
                    if let (Some(n), Some(val)) = (p["name"].as_str(), p["value"].as_str().map(str::to_string).or(p["value"].as_f64().map(|f| f.to_string()))) {
                        apply(&mut l, &mut kinds, n, &val);
                    }
                }
            }
        }
    }

    // 2. label/value pairs on the page, up to the "similar boats" strip
    let body = if stop.is_empty() { page } else { &page[..page.find(stop).unwrap_or(page.len())] };
    for (label, value) in pairs(body) {
        apply(&mut l, &mut kinds, &label, &value);
    }

    // power boats are read like sailboats since Nov 30 2026 (migration 43); scope rules and admission decide what is ours
    let _ = &kinds;

    // 3. the page address fills what is still missing
    let iyba = url.query_pairs().any(|(k, _)| k == "title");
    let (y, make, model, id) = if iyba { iyba_title(&slug) } else { from_slug(&slug) };
    l.year = l.year.or(y);
    if l.make.is_none() { l.make = make; }
    if l.model.as_deref().map(str::is_empty).unwrap_or(true) { l.model = model; }
    l.yachtbroker_id = l.yachtbroker_id.take().or(id);
    if page.contains("sold-label") || page.contains(">SOLD<") || page.contains(">Sold<") {
        l.availability.get_or_insert_with(|| "SoldOut".into());
    }
    Ok(Some(l))
}

fn apply(l: &mut Listing, kinds: &mut Vec<String>, label: &str, value: &str) {
    let key = label.trim().trim_end_matches(':').trim().to_lowercase();
    let Some((_, f)) = LABELS.iter().find(|(k, _)| *k == key) else { return };
    let v = value.trim();
    if v.is_empty() { return; }
    match f {
        Field::Loa => { l.loa_ft = l.loa_ft.or_else(|| length_ft(v)); }
        Field::Beam => { l.beam_ft = l.beam_ft.or_else(|| length_ft(v)); }
        Field::Draft => { l.draft_ft = l.draft_ft.or_else(|| length_ft(v)); }
        Field::Year => { l.year = l.year.or_else(|| v.get(..4).and_then(|y| y.parse().ok()).filter(|y: &u16| (1850..=2100).contains(y))); }
        Field::Make => { if l.make.is_none() { l.make = Some(v.to_string()); } }
        Field::Model => { if l.model.is_none() { l.model = Some(v.to_string()); } }
        Field::Designer => { if l.designer.is_none() { l.designer = Some(v.to_string()); } }
        Field::Hull => { if l.hull_material.is_none() { l.hull_material = Some(v.to_string()); } }
        Field::Displacement => { l.displacement_lb = l.displacement_lb.or_else(|| weight_lb(v)); }
        Field::Ballast => { l.ballast_lb = l.ballast_lb.or_else(|| weight_lb(v)); }
        Field::Kind => kinds.push(v.to_string()),
        Field::Location => { if l.location.is_none() { l.location = Some(v.to_string()); } }
        Field::Price => {
            if l.asking_price.is_none() {
                if let Some((cur, p)) = money(v) { l.asking_price = Some(p); l.price_currency = Some(cur.into()); }
            }
        }
        Field::Name => { if l.boat_name.is_none() && v.chars().count() <= 40 && !v.contains(['@', ':']) { l.boat_name = Some(v.to_string()); } }
    }
}

/// All JSON-LD blocks on the page
pub fn json_ld(page: &str) -> Vec<Value> {
    let mut out = Vec::new();
    let mut rest = page;
    while let Some(i) = rest.find("application/ld+json") {
        let Some(open) = rest[i..].find('>') else { break };
        let after = &rest[i + open + 1..];
        let Some(end) = after.find("</script>") else { break };
        if let Ok(v) = serde_json::from_str::<Value>(after[..end].trim()) { out.push(v); }
        rest = &after[end..];
    }
    out
}

/// A JSON-LD value can be one item, a list, or {"@graph": [...]}
pub fn items(v: &Value) -> Vec<Value> {
    match v {
        Value::Array(a) => a.iter().flat_map(items).collect(),
        Value::Object(o) if o.contains_key("@graph") => items(&o["@graph"]),
        Value::Object(_) => vec![v.clone()],
        _ => vec![],
    }
}

/// Label/value pairs: <dt>/<dd>, <th>/<td>, and text lines ("Label: value", or a label line then a value line)
fn pairs(body: &str) -> Vec<(String, String)> {
    let mut out = Vec::new();
    for (open_a, close_a, open_b, close_b) in [("<dt", "</dt>", "<dd", "</dd>"), ("<th", "</th>", "<td", "</td>")] {
        let mut rest = body;
        while let Some(i) = rest.find(open_a) {
            let Some(a) = rest[i..].find('>') else { break };
            let Some(b) = rest[i + a..].find(close_a) else { break };
            let label = text(&rest[i + a + 1..i + a + b]);
            let tail = &rest[i + a + b..];
            let next_label = tail[close_a.len()..].find(open_a).map(|x| x + close_a.len()).unwrap_or(tail.len());
            match tail.find(open_b) {
                Some(c) if c < next_label => {
                    let Some(d) = tail[c..].find('>') else { break };
                    let Some(e) = tail[c + d..].find(close_b) else { break };
                    out.push((label, text(&tail[c + d + 1..c + d + e])));
                    rest = &tail[c + d + e..];
                }
                _ => rest = &tail[close_a.len().min(tail.len())..],
            }
        }
    }
    // text lines
    let lines: Vec<String> = lines(body);
    for (k, line) in lines.iter().enumerate() {
        if let Some((a, b)) = line.split_once(':') {
            if a.len() <= 24 && !b.trim().is_empty() { out.push((a.to_string(), b.trim().to_string())); continue; }
        }
        // "LOA 43'" on one short line: a known label followed by its value
        if line.len() <= 40 {
            let low = line.to_lowercase();
            if let Some((l, _)) = LABELS.iter().filter(|(l, _)| low.starts_with(&format!("{l} "))).max_by_key(|(l, _)| l.len()) {
                let value = line[l.len()..].trim();
                if !value.is_empty() && value.chars().next().map(|c| c.is_ascii_digit() || c == '$').unwrap_or(false) {
                    out.push((line[..l.len()].to_string(), value.to_string()));
                    continue;
                }
            }
        }
        let key = line.trim().trim_end_matches(':').trim().to_lowercase();
        if LABELS.iter().any(|(l, _)| *l == key) {
            if let Some(next) = lines.get(k + 1) {
                if next.len() <= 60 && !LABELS.iter().any(|(l, _)| *l == next.trim().trim_end_matches(':').trim().to_lowercase()) {
                    out.push((line.clone(), next.clone()));
                }
            }
        }
    }
    out
}

/// Visible text split into lines at block boundaries
pub fn lines(html: &str) -> Vec<String> {
    let mut s = String::with_capacity(html.len() / 4);
    let mut rest = html;
    // drop scripts and styles
    loop {
        let next = ["<script", "<style"].iter().filter_map(|t| rest.find(t).map(|i| (i, *t))).min();
        match next {
            Some((i, tag)) => {
                s.push_str(&rest[..i]);
                let close = if tag == "<script" { "</script>" } else { "</style>" };
                rest = rest[i..].find(close).map(|j| &rest[i + j + close.len()..]).unwrap_or("");
            }
            None => { s.push_str(rest); break; }
        }
    }
    let mut out = String::with_capacity(s.len());
    let mut in_tag = false;
    let mut tag = String::new();
    for ch in s.chars() {
        match ch {
            '<' => { in_tag = true; tag.clear(); }
            '>' if in_tag => {
                in_tag = false;
                let t = tag.trim_start_matches('/').split(|c: char| c.is_whitespace()).next().unwrap_or("").to_lowercase();
                if matches!(t.as_str(), "br" | "p" | "div" | "li" | "tr" | "td" | "th" | "dt" | "dd" | "h1" | "h2" | "h3" | "h4" | "span" | "strong" | "label") {
                    out.push('\n');
                }
            }
            c if in_tag => tag.push(c),
            c => out.push(c),
        }
    }
    out.lines().map(|l| decode(l).split_whitespace().collect::<Vec<_>>().join(" ")).filter(|l| !l.is_empty()).collect()
}

fn text(s: &str) -> String {
    lines(s).join(" ")
}

/// HTML entities: the named ones we meet, plus ANY numbered one (&#039; &#8217; &#x27; ...)
fn decode(s: &str) -> String {
    let named = s.replace("&quot;", "\"").replace("&amp;", "&").replace("&nbsp;", " ").replace("&apos;", "'");
    let mut out = String::with_capacity(named.len());
    let mut rest = named.as_str();
    while let Some(i) = rest.find("&#") {
        out.push_str(&rest[..i]);
        let tail = &rest[i + 2..];
        match tail.find(';').filter(|j| *j <= 8) {
            Some(j) => {
                let code = &tail[..j];
                let n = if let Some(h) = code.strip_prefix(['x', 'X']) { u32::from_str_radix(h, 16).ok() } else { code.parse().ok() };
                match n.and_then(char::from_u32) {
                    // curly quotes and primes become plain foot/inch marks
                    Some('\u{2018}' | '\u{2019}' | '\u{2032}') => out.push('\''),
                    Some('\u{201C}' | '\u{201D}' | '\u{2033}') => out.push('"'),
                    Some(c) => out.push(c),
                    None => out.push_str(&rest[i..i + 2 + j + 1]),
                }
                rest = &tail[j + 1..];
            }
            None => { out.push_str("&#"); rest = tail; }
        }
    }
    out.push_str(rest);
    out
}

/// "40'", "40' 2\"", "40 ft", "12.19 m", "40.17" -> feet
pub fn length_ft(s: &str) -> Option<f64> {
    let t = s.to_lowercase().replace(['’', '′'], "'").replace(['”', '″'], "\"");
    let t = t.split('/').next().unwrap_or(&t).trim().to_string(); // "40' / 12.2 m" -> first
    let num = |x: &str| x.trim().replace(',', "").parse::<f64>().ok();
    let v = if let Some(m) = t.strip_suffix(" m").or(t.strip_suffix("m").filter(|x| !x.ends_with('f'))) {
        num(m)? * 3.280_84
    } else {
        let t = t.replace("ft.", "'").replace("ft", "'").replace("feet", "'").replace("in.", "\"").replace("in", "\"");
        match t.split_once('\'') {
            Some((f, r)) => num(f)? + num(r.trim().trim_end_matches('"')).unwrap_or(0.0) / 12.0,
            None => num(t.trim_end_matches('"'))?,
        }
    };
    Some((v * 100.0).round() / 100.0).filter(|v| *v > 1.0 && *v < 400.0)
}

/// "18,000 lbs", "8 165 kg", "12.5 Tonnes" -> pounds
pub fn weight_lb(s: &str) -> Option<f64> {
    let t = s.to_lowercase();
    let n: String = t.chars().take_while(|c| c.is_ascii_digit() || *c == ',' || *c == '.' || *c == ' ').collect();
    let v: f64 = n.replace([',', ' '], "").parse().ok()?;
    Some(if t.contains("kg") { v * 2.204_62 } else if t.contains("tonne") { v * 2_204.62 } else { v }).map(|v| v.round())
}

/// "$1,300,000", "US$ 289,000", "€450,000", "£" -> (currency, amount)
pub fn money(s: &str) -> Option<(&'static str, rust_decimal::Decimal)> {
    let t = s.trim();
    let cur = if t.contains('€') || t.to_uppercase().contains("EUR") { "EUR" }
        else if t.contains('£') || t.to_uppercase().contains("GBP") { "GBP" }
        else if t.contains('$') || t.to_uppercase().contains("USD") { "USD" }
        else { return None };
    let digits: String = t.chars().filter(|c| c.is_ascii_digit() || *c == '.').collect();
    digits.parse().ok().filter(|d: &rust_decimal::Decimal| !d.is_zero()).map(|d| (cur, d))
}

/// "1971-hinckley-bermuda-40-mk-ii-40-2765775" -> (1971, Hinckley, "Bermuda 40 Mk Ii", 2765775)
/// IYBA search titles put the make before the year ("princess-2015-v52-greenwich-connecticut-…"): year and make only;
/// the model runs into the town, so it is left to the page's own fields
pub fn iyba_title(slug: &str) -> (Option<u16>, Option<String>, Option<String>, Option<String>) {
    let parts: Vec<&str> = slug.split('-').filter(|p| !p.is_empty()).collect();
    let Some(i) = parts.iter().position(|p| p.len() == 4 && p.parse::<u16>().is_ok_and(|y| (1850..=2100).contains(&y))) else {
        return (None, None, None, None);
    };
    let joined = parts[..i].join("-");
    let make = MULTIWORD.iter().find(|(k, _)| joined == *k).map(|(_, n)| n.to_string()).or_else(|| Some(title(&joined))).filter(|m| !m.is_empty());
    (parts[i].parse().ok(), make, None, None)
}

pub fn from_slug(slug: &str) -> (Option<u16>, Option<String>, Option<String>, Option<String>) {
    let mut parts: Vec<&str> = slug.split(['-', '_']).filter(|p| !p.is_empty()).collect();
    let year = parts.first().filter(|p| p.len() == 4).and_then(|p| p.parse::<u16>().ok()).filter(|y| (1850..=2100).contains(y));
    if year.is_some() { parts.remove(0); }
    // a listing id: all digits ("2765775") or a long letters-and-digits code ("286a5137d681c7adb1730f2da7")
    let id = parts.last().filter(|p| (p.len() >= 5 && p.chars().all(|c| c.is_ascii_digit()))
        || (p.len() >= 16 && p.chars().all(|c| c.is_ascii_alphanumeric()) && p.chars().any(|c| c.is_ascii_digit())))
        .map(|p| p.to_string());
    if id.is_some() { parts.pop(); }
    if parts.len() > 2 && parts.last().map(|p| p.chars().all(|c| c.is_ascii_digit() || c == '.')).unwrap_or(false) { parts.pop(); }
    let joined = parts.join("-");
    for (key, name) in MULTIWORD {
        if let Some(rest) = joined.strip_prefix(key) {
            return (year, Some(name.into()), Some(title(rest.trim_start_matches('-'))).filter(|m| !m.is_empty()), id);
        }
    }
    let make = parts.first().map(|m| title(m));
    let model = Some(title(&parts.get(1..).unwrap_or(&[]).join("-"))).filter(|m| !m.is_empty());
    (year, make, model, id)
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
    fn generic_units_and_labels() {
        assert_eq!(length_ft("40'"), Some(40.0));
        assert_eq!(length_ft("8' 9\""), Some(8.75));
        assert_eq!(length_ft("37 ft"), Some(37.0));
        assert_eq!(length_ft("12.19 m"), Some(39.99));
        assert_eq!(length_ft("40' / 12.2 m"), Some(40.0));
        assert_eq!(weight_lb("18,000 lbs"), Some(18000.0));
        assert_eq!(money("$1,300,000").map(|m| m.0), Some("USD"));
        assert_eq!(money("Call for price"), None);
        assert_eq!(from_slug("1988-sabre-34-2830039").2.as_deref(), Some("34"));
        assert_eq!(from_slug("1985-tartan-40").1.as_deref(), Some("Tartan"));
        assert_eq!(iyba_title("nautor-swan-2013-53-bella-vela-jamestown-rhode-island").0, Some(2013));
        assert!(iyba_title("princess-2015-v52-greenwich").1.as_deref() == Some("Princess") && iyba_title("princess-2015-v52").2.is_none());
        let np = from_slug("1995-alerion-express-286ac57416367fe4488f09e8f9");
        assert_eq!((np.1.as_deref(), np.2.as_deref()), (Some("Alerion"), Some("Express")));
        let page = "<dl><dt>Length</dt><dd>40'</dd><dt>Type</dt><dd>Sail</dd></dl><p>Draft: 5' 6\"</p><div>Beam</div><div>11' 9\"</div>";
        let u = Url::parse("https://example.com/boat/1985-tartan-40/").unwrap();
        let l = parse(&u, page, "/boat/", "").unwrap().unwrap();
        assert_eq!((l.loa_ft, l.draft_ft, l.beam_ft, l.year), (Some(40.0), Some(5.5), Some(11.75), Some(1985)));
        let one_line = parse(&u, "<div>LOA 43'</div><div>Beam 12' 6\"</div>", "/boat/", "").unwrap().unwrap();
        assert_eq!((one_line.loa_ft, one_line.beam_ft), (Some(43.0), Some(12.5)));
        assert_eq!(decode("43&#039; 6&#8243;"), "43' 6\"");
        let power = "<dl><dt>Type</dt><dd>Power</dd></dl>";
        assert!(parse(&u, power, "/boat/", "").unwrap().is_some()); // power boats are read since Nov 30 2026 (migration 43)
    }
}
