//! "Where has she been?" (4.0 #1b; her whole story since Dec 12 2026, with story.rs): a map of her life and her stops from AIS.
//!
//!   /dossier/<hull>/voyages?from=2024-06-01&to=2025-09-30&region=caribbean   the map for one boat, optionally narrowed
//!   /voyages                  the boats we have position history for (sail and power lists, A to Z), to pick one
//! Open to everyone, free (BJ Dec 3 2026, decision 81; before that it came only with a bought dossier, decision 78).
//! Data: bronze.ais_position (migration 51, one row per boat per day) for her accepted MMSI(s) and an owner-given MMSI.
//! A stop = days in a row whose night spot is within 3 nautical miles of the first; positions rounded to 0.01° (~0.6 nm). BJ: nautical miles only.
//! The owner is never named here (memory ais-mmsi-public).

use anyhow::Result;
use sqlx::{PgConnection, Row};

use crate::esc;

/// BJ's "festive" little brass boat (Dec 1 2026: "we are voyaging to the Caribbean"): the map's stop marker and its links.
/// The home page uses the classic yawl instead (public::sloop).
/// Power boats get a classic motorboat in the same bronze (BJ Dec 3 2026); motor sailors keep the sails.
const SAIL_PATHS: &str = r#"<path d="M15 2v19h1V2z"/><path d="M14 4 4.5 20H14z"/><path d="M17 6.5 25 20h-8z"/><path d="M2 22h28l-3.2 4.2H5.6z"/>"#;
const POWER_PATHS: &str = r#"<path d="M10.5 1h1v6h-1z"/><path d="M11.5 1.2 16.5 2.8 11.5 4.4z"/><path d="M7 10.4V7.2h8.6l1.8 3.2z"/><path fill-rule="evenodd" d="M4.5 18.2v-7h14.2l4 6.2zM7 12.8v2.8h3.6v-2.8zM12.2 12.8v2.8h6.6l-1.8-2.8z"/><path d="M1 18.8 31 16.6Q28.6 23.4 24.6 26.2H4Q1.8 23 1 18.8z"/>"#;
fn paths(power: bool) -> &'static str { if power { POWER_PATHS } else { SAIL_PATHS } }
fn icon(power: bool) -> String {
    format!(r#"<span class="vy-icon" style="color:var(--brass);display:inline-block;vertical-align:-4px"><svg viewBox="0 0 32 28" width="22" height="19" aria-hidden="true" fill="currentColor">{}</svg></span>"#, paths(power))
}

/// A power boat by her class (gold.design_kind); no accepted class = not power
async fn is_power(conn: &mut PgConnection, hull: &str) -> Result<bool> {
    Ok(sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity::text = $1 AND r.rel_type = 'instance_of_design'
                             AND r.recorded_to IS NULL AND r.status = 'accepted' AND gold.design_kind(r.to_entity) = 'power')")
        .bind(hull).fetch_one(&mut *conn).await?)
}

pub const SOURCE: &str = "NOAA / BOEM Marine Cadastre AIS (US receivers)";

/// Regions to ask about: key, label, south, north, west, east (degrees). Boxes overlap a little at the edges.
pub const REGIONS: &[(&str, &str, f64, f64, f64, f64)] = &[
    ("caribbean", "The Caribbean", 9.0, 22.0, -88.0, -59.0),
    ("virgins", "Virgin Islands & Puerto Rico", 17.4, 19.0, -68.0, -64.0),
    ("bahamas", "The Bahamas & Turks and Caicos", 20.5, 27.5, -79.5, -71.0),
    ("florida", "Florida & the Keys", 24.3, 31.0, -87.7, -79.8),
    ("gulf", "Gulf of Mexico", 18.0, 31.0, -98.0, -81.0),
    ("southeast", "US East Coast: Georgia to New Jersey", 30.5, 40.5, -82.0, -72.0),
    ("newengland", "New York & New England", 40.4, 45.2, -74.5, -66.8),
    ("maritimes", "Canadian Maritimes", 43.0, 50.0, -67.0, -59.0),
    ("lakes", "Great Lakes", 41.0, 49.5, -93.0, -76.0),
    ("westcoast", "US West Coast", 32.0, 49.0, -125.0, -117.0),
    ("hawaii", "Hawaii", 18.5, 22.5, -161.0, -154.0),
];

#[derive(serde::Deserialize, Default)]
pub struct Ask {
    #[serde(default)] pub from: String,
    #[serde(default)] pub to: String,
    #[serde(default)] pub region: String,
    /// the search box: boat name, builder and model, or USCG number
    #[serde(default)] pub q: String,
    /// "sail" or "power", asked before the name (BJ Dec 13 2026: names overlap so often); anything else = both
    #[serde(default)] pub craft: String,
    /// the Stripe checkout that bought her dossier (the proof of payment, like /dossier/<hull>?cs=)
    #[serde(default)] pub cs: String,
}

impl Ask {
    /// "&cs=..." to carry the proof of payment on every link of the map page
    fn pass(&self) -> String {
        if !self.cs.is_empty() && self.cs.len() < 200 && self.cs.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'_') { format!("&amp;cs={}", self.cs) } else { String::new() }
    }
}

/// The name of the place a night spot is in (most specific region first); None = somewhere else
fn region_of(lat: f64, lon: f64) -> Option<&'static str> {
    for key in ["virgins", "bahamas", "florida", "gulf", "southeast", "newengland", "maritimes", "lakes", "westcoast", "hawaii", "caribbean"] {
        let r = REGIONS.iter().find(|r| r.0 == key)?;
        if lat >= r.2 && lat <= r.3 && lon >= r.4 && lon <= r.5 { return Some(r.1); }
    }
    None
}

/// "Winter 2023-24" (Nov-Apr) or "Summer 2024" (May-Oct) for a yyyy-mm-dd day
fn season(day: &str) -> (i32, String) {
    let (y, m): (i32, u32) = (day[..4].parse().unwrap_or(0), day[5..7].parse().unwrap_or(1));
    match m {
        5..=10 => (y * 2 + 1, format!("Summer {y}")),
        11 | 12 => (y * 2 + 2, format!("Winter {y}-{:02}", (y + 1) % 100)),
        _ => (y * 2, format!("Winter {}-{:02}", y - 1, y % 100)),
    }
}

fn date_ok(s: &str) -> bool { s.len() == 10 && s.bytes().enumerate().all(|(i, b)| if i == 4 || i == 7 { b == b'-' } else { b.is_ascii_digit() }) }

struct Stop { from: String, to: String, days: i64, lat: f64, lon: f64, sog: f64 }

fn nm(a: (f64, f64), b: (f64, f64)) -> f64 {
    let (la1, la2) = (a.0.to_radians(), b.0.to_radians());
    let (dla, dlo) = (la2 - la1, (b.1 - a.1).to_radians());
    let h = (dla / 2.0).sin().powi(2) + la1.cos() * la2.cos() * (dlo / 2.0).sin().powi(2);
    3440.065 * 2.0 * h.sqrt().asin()   // Earth radius in nautical miles
}

const MMSI_SQL: &str = "SELECT value_text FROM core.claim WHERE entity_id::text = $1 AND attribute = 'mmsi' AND status = 'accepted' AND recorded_to IS NULL
                        UNION SELECT mmsi FROM member.owned_boat WHERE hull_id::text = $1 AND ended_at IS NULL AND mmsi IS NOT NULL";

/// Her stops (filtered), the MMSIs, and the first and last day we hold for her at all
async fn stops(conn: &mut PgConnection, hull: &str, ask: &Ask) -> Result<(Vec<String>, Vec<Stop>, Option<(String, String)>)> {
    let mmsi: Vec<String> = sqlx::query_scalar(MMSI_SQL).bind(hull).fetch_all(&mut *conn).await?;
    let all: Option<(Option<String>, Option<String>)> = sqlx::query_as("SELECT min(day)::text, max(day)::text FROM bronze.ais_position WHERE mmsi = ANY($1)")
        .bind(&mmsi).fetch_optional(&mut *conn).await?;
    let held = all.and_then(|(a, b)| Some((a?, b?)));
    let bx = REGIONS.iter().find(|r| r.0 == ask.region).map(|r| (r.2, r.3, r.4, r.5)).unwrap_or((-90.0, 90.0, -180.0, 180.0));
    let rows = sqlx::query("SELECT day::text, night_lat::float8, night_lon::float8, coalesce(max_sog, 0)::float8 FROM bronze.ais_position
                             WHERE mmsi = ANY($1) AND night_lat IS NOT NULL
                               AND day >= coalesce($2::date, '-infinity') AND day <= coalesce($3::date, 'infinity')
                               AND night_lat BETWEEN $4 AND $5 AND night_lon BETWEEN $6 AND $7 ORDER BY day")
        .bind(&mmsi)
        .bind(date_ok(&ask.from).then_some(ask.from.as_str())).bind(date_ok(&ask.to).then_some(ask.to.as_str()))
        .bind(bx.0).bind(bx.1).bind(bx.2).bind(bx.3)
        .fetch_all(&mut *conn).await?;
    let mut out: Vec<Stop> = Vec::new();
    for r in rows {
        let (day, lat, lon, sog): (String, f64, f64, f64) = (r.get(0), r.get(1), r.get(2), r.get(3));
        match out.last_mut() {
            Some(s) if nm((s.lat, s.lon), (lat, lon)) < 3.0 => { s.to = day; s.days += 1; s.sog = s.sog.max(sog); }
            _ => out.push(Stop { from: day.clone(), to: day, days: 1, lat, lon, sog }),
        }
    }
    Ok((mmsi, out, held))
}

/// What we have read so far, from the list of NOAA days on file (migration 90), so the note stays true as the history fills in
async fn coverage(conn: &mut PgConnection) -> Result<String> {
    let (n, from, to): (i64, Option<String>, Option<String>) = sqlx::query_as(
        "SELECT count(*), to_char(min(day), 'FMMonth YYYY'), to_char(max(day), 'FMMonth YYYY') FROM bronze.ais_day").fetch_one(&mut *conn).await?;
    Ok(match (from, to) {
        (Some(a), Some(b)) => format!("History so far: {n} days read between {a} and {b}, with gaps we are still filling. NOAA publishes its files some months late, so this is where she was, not where she is this minute."),
        _ => String::new(),
    })
}

/// The question form: dates and region
fn form(hull: &str, ask: &Ask, held: &Option<(String, String)>) -> String {
    let (lo, hi) = held.clone().unwrap_or_default();
    let mut opts = format!(r#"<option value=""{}>Anywhere</option>"#, if ask.region.is_empty() { " selected" } else { "" });
    for r in REGIONS {
        opts += &format!(r#"<option value="{}"{}>{}</option>"#, r.0, if ask.region == r.0 { " selected" } else { "" }, r.1);
    }
    format!(r#"<form class="vy-ask" method="get" action="/dossier/{hull}/voyages">
<label>Where <select name="region">{opts}</select></label>
<label>From <input type="date" name="from" value="{}" min="{lo}" max="{hi}"></label>
<label>To <input type="date" name="to" value="{}" min="{lo}" max="{hi}"></label>
{hidden}<button>Show</button> <a href="/dossier/{hull}/voyages?x=1{pass}">All her history</a>
<a href="/dossier/{hull}/voyages?region=caribbean&amp;from=2024-06-01&amp;to=2025-09-30{pass}">Caribbean, Jun 2024 to Sep 2025</a></form>"#,
        esc(&ask.from), esc(&ask.to), pass = ask.pass(),
        hidden = if ask.pass().is_empty() { String::new() } else { format!(r#"<input type="hidden" name="cs" value="{}">"#, esc(&ask.cs)) })
}

/// The map page: her story (story.rs) with her AIS stops. Asking about a region or dates shows the AIS stops alone. None when there is no such boat
pub async fn page(conn: &mut PgConnection, hull: &str, ask: &Ask) -> Result<Option<String>> {
    let Some(label): Option<String> = sqlx::query_scalar(
        "SELECT label FROM core.entity WHERE entity_id::text = $1 AND entity_type = 'hull' AND merged_into IS NULL")
        .bind(hull).fetch_optional(&mut *conn).await? else { return Ok(None) };
    let power = is_power(conn, hull).await?;
    let (mmsi, stops, held) = stops(conn, hull, ask).await?;
    let name = esc(label.split(" [").next().unwrap_or(&label));
    let region = REGIONS.iter().find(|r| r.0 == ask.region);
    let narrowed = region.is_some() || date_ok(&ask.from) || date_ok(&ask.to);
    let question = match region { Some(r) => format!("Where in {} has she been?", r.1.trim_start_matches("The ")
                                                     .split(':').next().unwrap_or(r.1)).replace("in Caribbean", "in the Caribbean")
                                                     .replace("in Bahamas", "in the Bahamas"),
                                  None => "Where has she been?".into() };
    let mut h = format!(r#"<article class="report"><p class="kicker">{}</p><h1>{name}</h1>"#, esc(&question));
    let mut ev = if narrowed { vec![] } else { crate::story::events(conn, hull).await? };
    let days: i64 = stops.iter().map(|s| s.days).sum();
    let count = |n: usize, what: &str| format!("{n} {what}{}", if n == 1 { "" } else { "s" });
    if !narrowed {
        // one plain sentence: what the page holds
        let (races, films) = (ev.iter().filter(|e| e.kind == "race").count(), ev.iter().filter(|e| e.kind == "film").count());
        let mut s: Vec<String> = ev.iter().filter(|e| e.kind == "built").map(|e| if e.when.is_empty() { esc(&e.title) } else { format!("{} in {}", esc(&e.title), esc(&e.when)) }).collect();
        if races > 0 { s.push(count(races, "race")) }
        if !stops.is_empty() { s.push(format!("seen by AIS on {days} day{} at {}", if days == 1 { "" } else { "s" }, count(stops.len(), "stop"))) }
        if films > 0 { s.push(count(films, "film")) }
        s.extend(ev.iter().filter(|e| e.kind == "port").map(|e| esc(&e.title.replacen("Port on", "port on", 1))));
        if !s.is_empty() { let mut t = s.join(", "); t[..1].make_ascii_uppercase(); h += &format!(r#"<p class="lede">{t}.</p>"#) }
    }
    let seen = !mmsi.is_empty() && held.is_some();
    if seen {
        h += &form(hull, ask, &held);
        let (lo, hi) = held.clone().unwrap_or_default();
        let period = match (date_ok(&ask.from), date_ok(&ask.to)) {
            (true, true) => format!("between {} and {}", ask.from, ask.to),
            (true, false) => format!("since {}", ask.from), (false, true) => format!("up to {}", ask.to),
            _ => format!("in the history we hold ({lo} to {hi})"),
        };
        let place = region.map(|r| format!(" in {}", r.1.replacen("The ", "the ", 1))).unwrap_or_default();
        h += &if stops.is_empty() {
            format!(r#"<p><b>Not seen{place} {period}.</b> <span class="muted">That means no US-receiver AIS night position there on the days we hold;
she may have been out of receiver range, her AIS off, or the days not yet loaded.</span></p>"#)
        } else {
            format!(r#"<p><b>AIS, US waters so far: {}{place} {period}</b>, seen on {days} day{}. One {} per stop; click one for its dates and place.</p>"#,
                count(stops.len(), "stop"), if days == 1 { "" } else { "s" }, if power { "motorboat" } else { "sailboat" })
        };
    } else {
        h += if mmsi.is_empty() { r#"<p class="muted">Not on AIS: we do not know her radio identity (MMSI) yet, so we cannot follow her day by day.</p>"# }
             else { r#"<p class="muted">No AIS positions for her in the history we hold so far.</p>"# };
    }
    // her AIS stops, one line of the story per season; every stop has its own boat on the map
    let round = |x: f64| (x * 100.0).round() / 100.0;
    let mut at: Option<(i32, usize)> = None;
    let mut regions: Vec<Vec<&str>> = vec![];
    for (i, s) in stops.iter().enumerate() {
        let (k, when) = season(&s.from);
        if at.map(|a| a.0) != Some(k) {
            at = Some((k, ev.len()));
            regions.push(vec![]);
            ev.push(crate::story::Event { kind: "ais", sort: s.from.clone(), when, ..Default::default() });
        }
        let e = &mut ev[at.expect("set above").1];
        let dates = if s.from == s.to { s.from.clone() } else { format!("{} to {}", s.from, s.to) };
        e.pins.push((round(s.lat), round(s.lon), format!("<b>Stop {}</b><br>{dates}{}<br>{:.2}, {:.2}<br><small>{SOURCE}</small>", i + 1,
            if s.days > 1 { format!(" ({} days seen)", s.days) } else { String::new() }, s.lat, s.lon)));
        let r = region_of(s.lat, s.lon).unwrap_or("Offshore");
        let last = regions.last_mut().expect("pushed above");
        if !last.contains(&r) { last.push(r) }
    }
    for (e, r) in ev.iter_mut().filter(|e| e.kind == "ais").zip(&regions) {
        e.title = r.join(", then ");
        e.text = format!("{} seen by AIS.", count(e.pins.len(), "stop"));
    }
    ev.sort_by(|a, b| a.sort.cmp(&b.sort));
    let has = |k: &str| ev.iter().any(|e| e.kind == k);
    let mapped = ev.iter().any(|e| e.at.is_some() || !e.pins.is_empty());
    let rows: String = ev.iter().map(|e| {
        let body = format!(r#"<span class="dot {}"></span><span><small>{}</small><b>{}</b><small>{}</small></span>"#, e.kind, esc(&e.when), esc(&e.title), esc(&e.text));
        match &e.url {
            Some(u) => format!(r#"<li><a class="row" href="{}" target="_blank" rel="noopener">{body}</a></li>"#, esc(u)),
            None if e.at.is_some() || !e.pins.is_empty() => format!(r#"<li><button class="row">{body}</button></li>"#),
            None => format!(r#"<li><div class="row">{body}</div></li>"#),
        }
    }).collect();
    let data = serde_json::to_string(&ev.iter().map(|e| serde_json::json!({ "k": e.kind, "y": esc(&e.when), "t": esc(&e.title), "s": esc(&e.text), "at": e.at, "frm": e.start, "pins": e.pins }))
        .collect::<Vec<_>>())?.replace('<', "\\u003c");
    let key = |k: &str, text: &str| if has(k) { format!(r#"<label><input type="checkbox" checked value="{k}"><span class="dot {k}"></span>{text}</label>"#) } else { String::new() };
    if mapped {
        h += &format!(r#"<div class="vy-bar"><button id="vy-play">Play her story</button><button id="vy-all">Show it all</button>{}{}{}{}</div>"#,
            key("built", "Built"), key("race", "Races"), key("ais", "Seen by AIS"), key("port", "Port on her papers"));
    }
    h += &format!(r#"</article><div class="vy-main{}">{}<ol id="vy-story">{rows}</ol></div><article class="report">"#, if mapped { "" } else { " nomap" }, if mapped { r#"<div id="vy-map"></div>"# } else { "" });
    let unplaced = !mapped || ev.iter().any(|e| e.at.is_none() && e.pins.is_empty() && e.kind != "film");
    if unplaced && !narrowed { h += r#"<p class="muted small">A line without a pin is one whose place we are not sure of.</p>"# }
    if has("race") {
        h += r#"<p class="muted small">Race lines join start and finish; they are not her track. Races come from the published results; her places and divisions are in the dossier.</p>"#;
    }
    if seen {
        let cover = coverage(conn).await?;
        h += &format!(r#"<p class="vy-note"><b>ⓘ Where AIS can see her.</b> These positions come from AIS receivers on the US shore, which hear a boat out to
roughly 20–40 nautical miles. So we see the US coasts, the Great Lakes, Hawaii, Puerto Rico and the Virgin Islands (US and British), the western
Bahamas and the edge of the Maritimes. We cannot yet follow her round the world: further down the islands, Europe and the open
ocean need satellite AIS, which comes later. <span class="muted">{cover}</span></p>
<p class="muted small">AIS source: {SOURCE}; MMSI {}. Positions rounded to about half a nautical mile.</p>"#, esc(&mmsi.join(", ")));
    }
    if has("port") { h += r#"<p class="muted small">The port on her papers is not always where she lies. Town positions from USGS Geographic Names.</p>"# }
    h += &format!(r#"<p>Know more of her story? <a href="/dossier/{hull}/mine">Tell us</a>.</p>{}
<p><a href="/dossier/{hull}{}">← Back to her page</a> · <a href="/voyages">Other boats</a></p></article>"#, search_box("", Some(power)),
        if ask.pass().is_empty() { String::new() } else { format!("?cs={}", esc(&ask.cs)) });
    h += STORY_CSS;
    if mapped {
        let bx = region.map(|r| format!("[[{},{}],[{},{}]]", r.2, r.4, r.3, r.5)).unwrap_or_else(|| "null".into());
        h += &format!(r#"<link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.9.4/leaflet.min.css">
<script src="https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.9.4/leaflet.min.js"></script>
<script>(function(){{const ev={data}, box={bx}, boat='{}';{PLAIN_MAP}{STORY_JS}}})();</script>"#, paths(power));
    }
    Ok(Some(h))
}

const STORY_CSS: &str = r#"<style>
.vy-main{display:grid;grid-template-columns:minmax(0,1fr) 380px;gap:16px;width:min(1500px,calc(100vw - 32px));margin:8px 0 8px 50%;transform:translateX(-50%)}
.vy-main.nomap{grid-template-columns:minmax(0,720px);justify-content:center}
#vy-map{height:76vh;min-height:480px;border:1px solid var(--line);border-radius:6px;z-index:0}
#vy-story{height:76vh;min-height:480px;overflow:auto;margin:0;padding:0;list-style:none;position:relative}.nomap #vy-story{height:auto;min-height:0}
#vy-story li{margin:0}#vy-story li.hide{display:none}
#vy-story .row{display:grid;grid-template-columns:20px 1fr;gap:10px;width:100%;box-sizing:border-box;text-align:left;font:inherit;color:inherit;text-decoration:none;background:none;border:0;border-bottom:1px solid var(--line);border-radius:0;padding:11px 8px}
#vy-story button.row{cursor:pointer}#vy-story a.row:hover,#vy-story button.row:hover,#vy-story li.on .row{background:var(--panel)}#vy-story a.row b{text-decoration:underline}
#vy-story .dot{margin-top:5px}#vy-story small{display:block;color:var(--muted);font-size:13.5px}#vy-story b{font:600 17px/1.3 var(--serif,Georgia,serif)}
.dot{width:12px;height:12px;border-radius:50%;display:inline-block;border:2px solid #fff;box-shadow:0 0 0 1px rgba(0,0,0,.35);box-sizing:content-box}
.dot.built{background:#6b3f1d}.dot.race{background:#a3271f}.dot.ais{background:var(--brass)}.dot.port{background:#b98a2f}.dot.film{background:#555}
.vy-bar{display:flex;flex-wrap:wrap;gap:8px 18px;align-items:center;margin:10px 0}.vy-bar button{padding:5px 14px}.vy-bar label{display:flex;gap:6px;align-items:center;cursor:pointer}
.vy-ask{display:flex;flex-wrap:wrap;gap:10px 16px;align-items:end;margin:10px 0}.vy-ask label{display:flex;flex-direction:column;font-size:13px;color:var(--muted)}.vy-ask a{font-size:14px}
.vy-note{background:var(--panel);border-left:3px solid var(--brass);padding:10px 14px;font-size:15px}
.vy-boat{color:var(--brass);line-height:0;filter:drop-shadow(0 0 1px #fff) drop-shadow(0 1px 1px rgba(0,0,0,.45))}
@media(max-width:900px){.vy-main{grid-template-columns:minmax(0,1fr)}#vy-map{height:52vh;min-height:320px}#vy-story{height:auto;min-height:0}}
</style>"#;

/// BJ Dec 28 2026: "the land maps are too detailed now, don't need to see highways and cities; I like the plainer map of the ocean
/// and just the little bronze icon". No map tiles: plain sea, plain land and the big lakes (Natural Earth, public domain, /map/land.json),
/// drawn under everything else; zoom stops at 11, where that coastline still looks right.
const PLAIN_MAP: &str = r#"
function plain(map){map.getContainer().style.background='#dde6e8';map.setMaxZoom(11);map.attributionControl.addAttribution('Coast: Natural Earth');
const pane=map.createPane('sea');pane.style.zIndex=250;pane.style.pointerEvents='none';const r=L.canvas({pane:'sea',padding:.5});
fetch('/map/land.json').then(x=>x.json()).then(d=>{L.geoJSON(d.land,{renderer:r,interactive:false,style:{color:'#a89770',weight:.8,fillColor:'#f2ead6',fillOpacity:1}}).addTo(map);
L.geoJSON(d.lakes,{renderer:r,interactive:false,style:{color:'#a89770',weight:.6,fillColor:'#dde6e8',fillOpacity:1}}).addTo(map);});}
"#;

/// ev = her story, box = the region asked about or null, boat = the AIS marker's drawing
const STORY_JS: &str = r#"
const map=L.map('vy-map',{worldCopyJump:true}),ol=document.getElementById('vy-story'),calm=matchMedia('(prefers-reduced-motion: reduce)').matches;
plain(map);
if(box)L.rectangle(box,{color:'#8a6d3b',weight:1,fill:false,dashArray:'2 6'}).addTo(map);
const spots=e=>[...(e.at?[e.at]:[]),...(e.frm?[e.frm]:[]),...e.pins.map(p=>[p[0],p[1]])];
const whole=L.latLngBounds(ev.flatMap(spots));if(box)whole.extend(box);
const home=()=>map.fitBounds(whole.pad(.08),{maxZoom:9});home();
const shown={},used={};let timer=0,last=null;
ev.forEach((e,i)=>{shown[e.k]=true;e.li=ol.children[i];e.g=L.layerGroup();
 if(e.at){const key=e.at.join(),n=used[key]=(used[key]||0)+1,a=n*2.4,r=n>1?.16*Math.sqrt(n):0,at=[e.at[0]+r*Math.sin(a),e.at[1]+r*1.25*Math.cos(a)];
  if(e.frm)L.polyline([e.frm,at],{color:'#a3271f',weight:1.5,opacity:.45,dashArray:'5 6'}).addTo(e.g);
  e.m=L.marker(at,{title:(e.y?e.y+': ':'')+e.li.querySelector('b').textContent,zIndexOffset:500,icon:L.divIcon({className:'',html:'<span class="dot '+e.k+'"></span>',iconSize:[16,16]})}).bindPopup('<b>'+e.y+'</b><br>'+e.t+(e.s?'<br>'+e.s:'')).addTo(e.g);}
 if(e.pins.length){L.polyline((last?[last]:[]).concat(e.pins.map(p=>[p[0],p[1]])),{color:'#8a6d3b',weight:1.5,opacity:.5,dashArray:'4 6'}).addTo(e.g);
  e.pins.forEach(p=>{last=[p[0],p[1]];const m=L.marker(last,{icon:L.divIcon({className:'',html:'<div class="vy-boat"><svg viewBox="0 0 32 28" width="26" height="23" aria-hidden="true" fill="currentColor">'+boat+'</svg></div>',iconSize:[26,23],iconAnchor:[13,21]})}).bindPopup(p[2]).addTo(e.g);e.m=e.m||m;});}
 const b=e.li.querySelector('button');if(b)b.onclick=()=>{stop();all();pick(e,true);};});
function pick(e,fly){ev.forEach(x=>x.li.classList.remove('on'));e.li.classList.add('on');if(ol.scrollHeight>ol.clientHeight)ol.scrollTo({top:e.li.offsetTop-90,behavior:calm?'auto':'smooth'});
 if(fly){const p=L.latLngBounds(spots(e));map.fitBounds(p.pad(.3),{maxZoom:9,animate:!calm});if(innerWidth<=900)map.getContainer().scrollIntoView({block:'center'});}
 if(e.m&&!e.pins.length)e.m.openPopup();else map.closePopup();}
function all(){ev.forEach(e=>{const on=shown[e.k];e.li.classList.toggle('hide',!on);on?e.g.addTo(map):e.g.remove();});}
function stop(){clearInterval(timer);timer=0;}
function play(){stop();map.closePopup();home();const q=ev.filter(e=>shown[e.k]&&spots(e).length);ev.forEach(e=>{e.g.remove();e.li.classList.toggle('hide',!shown[e.k]);});
 let n=0;const go=()=>{if(n>=q.length){stop();return;}q[n].g.addTo(map);pick(q[n++],false);};go();timer=setInterval(go,1300);}
document.getElementById('vy-play').onclick=play;document.getElementById('vy-all').onclick=()=>{stop();map.closePopup();home();all();};
document.querySelectorAll('.vy-bar input').forEach(b=>b.onchange=()=>{shown[b.value]=b.checked;stop();map.closePopup();all();});all();
"#;

/// One boat for the public list and the search: her places (0.1 degree squares) with the regions each is in, and the words she is found by
pub struct Boat { id: String, label: String, kind: String, spots: Vec<(f64, f64, i64, i32)>, last: Option<String>, words: Vec<String>,
                  /// told on her map: at least two of built, races, films, home port
                  story: bool, raced: bool, filmed: bool }

impl Boat {
    /// (days seen, distinct places) in one region, or anywhere (None)
    fn seen(&self, region: Option<usize>) -> (i64, usize) {
        let hit = || self.spots.iter().filter(move |s| region.is_none_or(|i| s.3 & (1 << i) != 0));
        (hit().map(|s| s.2).sum(), hit().map(|s| ((s.0 * 10.0).round() as i64, (s.1 * 10.0).round() as i64)).collect::<std::collections::HashSet<_>>().len())
    }
}

/// The words of a name or a question: lower case, apostrophes dropped ("Sou'wester" = "souwester"), everything else splits
fn words(s: &str) -> Vec<String> {
    s.to_lowercase().replace(['\'', '’'], "").split(|c: char| !c.is_alphanumeric()).filter(|w| !w.is_empty()).map(String::from).collect()
}
/// Every word asked must be hers: a word by its start ("hinck"), a number whole ("40" is not USCG 401234)
fn matches(asked: &[String], hers: &[String]) -> bool {
    asked.iter().all(|a| hers.iter().any(|w| if a.len() == 1 || a.bytes().all(|b| b.is_ascii_digit()) { w == a } else { w.starts_with(a.as_str()) }))
}
/// What was typed, without the words people put around a Coast Guard number ("USCG # 541988", "O.N. 541988")
fn asked_words(q: &str) -> Vec<String> {
    let w = words(&q.chars().take(80).collect::<String>());
    let number = w.iter().any(|x| x.len() >= 5 && x.bytes().all(|b| b.is_ascii_digit()));
    if number { w.into_iter().filter(|x| !["uscg", "no", "on", "o", "n", "number", "official", "doc"].contains(&x.as_str())).collect() } else { w }
}

type Kept = Option<(std::time::Instant, std::sync::Arc<Vec<Boat>>)>;
static KEPT: std::sync::LazyLock<std::sync::Mutex<Kept>> = std::sync::LazyLock::new(Default::default);
static BUSY: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
/// One first read at a time (Dec 29 2026): after a deploy nothing is kept yet, and every visit to /voyages started its own read of
/// several minutes on a cold database. Five of them took every connection and the whole site answered "pool timed out" for an hour.
/// Now the first visit reads, and the others wait for it without holding a connection.
static FIRST: std::sync::LazyLock<tokio::sync::Mutex<()>> = std::sync::LazyLock::new(Default::default);

/// Every listed boat, kept in memory: positions arrive a few times a day at most, and reading them took over a second on every visit.
/// Over 15 minutes old: served at once and read again in the background.
pub async fn boats(pool: &sqlx::PgPool) -> Result<std::sync::Arc<Vec<Boat>>> {
    use std::sync::atomic::Ordering::SeqCst;
    let kept = KEPT.lock().expect("kept").clone();
    if let Some((t, v)) = kept {
        if t.elapsed().as_secs() >= 900 && !BUSY.swap(true, SeqCst) {
            let pool = pool.clone();
            tokio::spawn(async move {
                if let Err(e) = read_boats(&pool).await { eprintln!("voyages list: {e:#}") }
                BUSY.store(false, SeqCst);
            });
        }
        return Ok(v);
    }
    let _one = FIRST.lock().await;
    if let Some((_, v)) = KEPT.lock().expect("kept").clone() { return Ok(v) }   // read by the visit we waited for
    read_boats(pool).await
}
async fn read_boats(pool: &sqlx::PgPool) -> Result<std::sync::Arc<Vec<Boat>>> {
    let mut conn = pool.acquire().await?;
    // one bit per region, from the exact position (the place itself is rounded)
    let mask = REGIONS.iter().enumerate().map(|(i, r)| format!(
        "CASE WHEN night_lat BETWEEN {:?} AND {:?} AND night_lon BETWEEN {:?} AND {:?} THEN {} ELSE 0 END", r.2, r.3, r.4, r.5, 1 << i)).collect::<Vec<_>>().join(" + ");
    // fenced steps: our boats' MMSIs first, then only their positions (one join over both took over a minute on live)
    let spots = sqlx::query(sqlx::AssertSqlSafe(format!("WITH c AS MATERIALIZED (
            SELECT DISTINCT entity_id, value_text AS mmsi FROM core.claim WHERE attribute = 'mmsi' AND status = 'accepted' AND recorded_to IS NULL),
          p AS MATERIALIZED (
            SELECT mmsi, round(night_lat, 1) AS la, round(night_lon, 1) AS lo, ({mask})::int AS m, count(*) AS n, max(day) AS last FROM bronze.ais_position
             WHERE mmsi IN (SELECT mmsi FROM c) AND night_lat IS NOT NULL AND night_lon IS NOT NULL GROUP BY 1, 2, 3, 4)
          SELECT c.entity_id::text, p.la::float8, p.lo::float8, p.n, p.m, p.last::text FROM c JOIN p USING (mmsi)"))).fetch_all(&mut *conn).await?;
    let rows = sqlx::query(sqlx::AssertSqlSafe(format!("WITH d AS MATERIALIZED (
            SELECT e.entity_id, concat_ws(' ', e.label, (SELECT string_agg(y.label, ' ') FROM core.relationship b JOIN core.entity y ON y.entity_id = b.to_entity
                                                          WHERE b.from_entity = e.entity_id AND b.rel_type = 'built_by' AND b.status = 'accepted' AND b.recorded_to IS NULL)) AS words,
                   CASE WHEN gold.design_kind(e.entity_id) = 'power' AND EXISTS (SELECT 1 FROM core.claim s WHERE s.entity_id = e.entity_id
                                        AND s.attribute = 'power_style' AND s.value_text = 'trawler' AND s.status = 'accepted' AND s.recorded_to IS NULL) THEN 'trawler'
                        ELSE gold.design_kind(e.entity_id) END AS kind,
                   EXISTS (SELECT 1 FROM core.claim m WHERE m.entity_id = e.entity_id AND m.attribute = 'design_era'
                              AND m.value_text = 'modern' AND m.status = 'accepted' AND m.recorded_to IS NULL) AS modern
              FROM core.entity e WHERE e.entity_type = 'design'),
          r AS MATERIALIZED (
            SELECT r.from_entity, max(d.kind) AS kind, string_agg(d.words, ' ') AS words, bool_or(d.modern) AS modern
              FROM core.relationship r JOIN d ON d.entity_id = r.to_entity
             WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted' GROUP BY 1),
          n AS MATERIALIZED (
            SELECT entity_id, string_agg(value_text, ' ') FILTER (WHERE attribute = 'official_number') AS numbers, bool_or(attribute = 'mmsi') AS mmsi
              FROM core.claim WHERE attribute IN ('official_number', 'mmsi') AND status = 'accepted' AND recorded_to IS NULL GROUP BY 1),
          k AS MATERIALIZED ({kinds})
          SELECT e.entity_id::text, e.label, r.kind, concat_ws(' ', e.label, r.words, n.numbers), coalesce(k.kinds, 0), coalesce(k.raced, false), coalesce(k.filmed, false)
            FROM core.entity e LEFT JOIN r ON r.from_entity = e.entity_id LEFT JOIN n USING (entity_id) LEFT JOIN k ON k.id = e.entity_id
           WHERE e.entity_type = 'hull' AND e.merged_into IS NULL
             -- boats of the set-aside modern classes (2000 on, migration 69) stay off public lists; their own maps still open
             AND r.modern IS DISTINCT FROM true AND (r.from_entity IS NOT NULL OR n.mmsi)", kinds = crate::story::KINDS_SQL))).fetch_all(&mut *conn).await?;
    let mut by: std::collections::HashMap<String, (Vec<(f64, f64, i64, i32)>, Option<String>)> = Default::default();
    for r in &spots {
        let e = by.entry(r.get(0)).or_default();
        e.0.push((r.get(1), r.get(2), r.get(3), r.get(4)));
        let last: Option<String> = r.get(5);
        if last > e.1 { e.1 = last }
    }
    let mut v: Vec<Boat> = rows.iter().map(|r| {
        let id: String = r.get(0);
        let (spots, last) = by.remove(&id).unwrap_or_default();
        Boat { id, label: r.get(1), kind: r.get::<Option<String>, _>(2).unwrap_or_default(), spots, last, words: words(&r.get::<String, _>(3)),
               story: r.get::<i32, _>(4) >= 2, raced: r.get(5), filmed: r.get(6) }
    }).collect();
    v.sort_by(|a, b| crate::order::boat_cmp(&a.label, &b.label).then_with(|| a.id.cmp(&b.id)));   // A to Z, numbers by value (BJ Dec 9)
    let v = std::sync::Arc::new(v);
    *KEPT.lock().expect("kept") = Some((std::time::Instant::now(), v.clone()));
    Ok(v)
}

/// Sail or power, from the address; None = not chosen
fn craft_of(s: &str) -> Option<bool> { match s { "sail" => Some(false), "power" => Some(true), _ => None } }
/// Is a boat of this kind in the chosen fleet? Motor sailors go with sail, trawlers with power; a boat whose class is not settled is in both, so she can always be found
fn in_fleet(kind: &str, power: Option<bool>) -> bool {
    power.is_none_or(|p| match kind { "power" | "trawler" => p, "" => true, _ => !p })
}
fn fleet_word(power: bool) -> &'static str { if power { "power" } else { "sail" } }

/// Find a boat, or every boat of a model (BJ Dec 12 2026): first sail or power, then her name (BJ Dec 13 2026)
fn search_box(q: &str, power: Option<bool>) -> String {
    let pick = |p: bool, text: &str| format!(r#"<label class="vy-craft"><input type="radio" name="craft" value="{}" required{}>{}<span>{text}</span></label>"#,
        fleet_word(p), if power == Some(p) { " checked" } else { "" }, icon(p));
    format!(r#"<form class="vy-find" method="get" action="/voyages" role="search"><fieldset><legend><b>Where has she been? First, is she sail or power?</b></legend>{}{}</fieldset>
<div class="vy-ask2"><label for="vy-q"><b>Now her name, or a whole model</b></label>
<input id="vy-q" name="q" type="search" maxlength="80" required value="{}" placeholder="Boat name, builder and model, or USCG number"> <button>Find</button></div></form>
<style>.vy-find{{margin:18px 0}}.vy-find fieldset{{border:0;padding:0;margin:0;display:flex;flex-wrap:wrap;gap:12px}}.vy-find legend{{padding:0;margin-bottom:8px}}
.vy-craft{{display:flex;align-items:center;justify-content:center;gap:10px;flex:0 1 190px;min-height:54px;padding:8px 18px;border:1px solid var(--brass);border-radius:4px;background:var(--panel);cursor:pointer;font-family:var(--serif);font-size:22px;font-weight:600}}
.vy-craft input{{accent-color:var(--brass);width:18px;height:18px;margin:0}}.vy-craft:hover,.vy-craft:has(:checked){{background:var(--chip)}}.vy-craft:has(:checked){{box-shadow:inset 0 0 0 2px var(--brass)}}.vy-craft:has(:focus-visible){{outline:2px solid var(--accent);outline-offset:2px}}
@media(max-width:560px){{.vy-find fieldset>label{{flex:1 1 0;min-width:0;justify-content:center}}}}.vy-ask2{{display:flex;flex-wrap:wrap;gap:8px;align-items:center;margin-top:16px}}.vy-ask2 label{{flex-basis:100%}}.vy-ask2 input{{flex:1 1 260px;max-width:520px;min-width:0;padding:9px 12px;font-size:16px}}.vy-ask2 button{{padding:9px 18px}}
.vy-find:not(:has(:checked)) .vy-ask2{{display:none}}
body:has(.vy-craft [value=sail]:checked) .of-power,body:has(.vy-craft [value=power]:checked) .of-sail{{display:none}}</style>"#,
        pick(false, "Sail"), pick(true, "Power"), esc(q))
}

pub enum Answer { Page(String), Go(String) }

/// The answer to the search box: one boat with AIS history goes straight to her map; more are shown together on one map, with the list
pub async fn find(pool: &sqlx::PgPool, q: &str, craft: &str) -> Result<Answer> {
    let power = craft_of(craft);
    let all = boats(pool).await?;
    let asked = asked_words(q);
    let mut h = format!(r#"<article class="report"><h1>Where have they been?</h1>{}"#, search_box(q.trim(), power));
    let hits: Vec<&Boat> = if asked.is_empty() { vec![] } else { all.iter().filter(|b| matches(&asked, &b.words)).collect() };
    let (found, others): (Vec<&Boat>, Vec<&Boat>) = hits.into_iter().partition(|b| in_fleet(&b.kind, power));
    // the same words in the other fleet: said, never mixed in
    let other = power.filter(|_| !others.is_empty()).map(|p| {
        let q: String = q.trim().bytes().map(|b| if b.is_ascii_alphanumeric() { (b as char).to_string() } else { format!("%{b:02X}") }).collect();
        format!(r#"<p>{} {} on the {w} side: <a href="/voyages?craft={w}&amp;q={q}">look there</a>.</p>"#, others.len(),
                if others.len() == 1 { "boat matches" } else { "boats match" }, w = fleet_word(!p))
    }).unwrap_or_default();
    let (seen, not): (Vec<&Boat>, Vec<&Boat>) = found.iter().copied().partition(|b| !b.spots.is_empty());
    if let Some(one) = found.first().filter(|b| found.len() == 1 && (!b.spots.is_empty() || b.story)) { return Ok(Answer::Go(format!("/dossier/{}/voyages", one.id))) }
    if found.is_empty() {
        let which = power.map(|p| format!("{} ", fleet_word(p))).unwrap_or_default();
        h += &format!(r#"<p><b>No {which}boat found on our lists by that name, model or number.</b> Try fewer words: her name alone, the builder and length ("Hinckley 40"), or the Coast Guard number by itself.</p>{other}
<p><a href="/voyages">All the boats we can follow</a></p></article>"#);
        return Ok(Answer::Page(h));
    }
    let s = |n: usize| if n == 1 { "" } else { "s" };
    h += &format!("<p><b>{} {}boat{} found</b> for “{}”: {} with AIS history, {} without. ", found.len(), power.map(|p| format!("{} ", fleet_word(p))).unwrap_or_default(), s(found.len()), esc(q.trim()), seen.len(), not.len());
    if !seen.is_empty() {
        const MOST: usize = 4000;   // places drawn; the list below is always whole
        // one dot per boat and place, the days there added up
        let mut pts: Vec<(usize, f64, f64, i64)> = Vec::new();
        for (i, b) in seen.iter().enumerate() {
            let from = pts.len();
            for x in &b.spots {
                match pts[from..].iter_mut().find(|p| p.1 == x.0 && p.2 == x.1) { Some(p) => p.3 += x.2, None => pts.push((i, x.0, x.1, x.2)) }
            }
        }
        let total = pts.len();
        if total > MOST { pts.sort_by_key(|p| std::cmp::Reverse(p.3)); pts.truncate(MOST); }
        h += "Each dot is a place one of them spent the night; click it for the boat. Her own map shows her stops in order.</p>";
        if total > MOST { h += &format!(r#"<p class="muted small">The map shows the {MOST} places with the most nights, of {total}.</p>"#) }
        let names = serde_json::to_string(&seen.iter().map(|b| (b.id.as_str(), b.label.split(" [").next().unwrap_or(&b.label))).collect::<Vec<_>>())?.replace('<', "\\u003c");
        h += &format!(r#"</article><div id="vy-all"></div><article class="report">
<link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.9.4/leaflet.min.css">
<script src="https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.9.4/leaflet.min.js"></script>
<style>#vy-all{{height:60vh;min-height:380px;width:min(1500px,calc(100vw - 32px));margin:8px auto;border:1px solid var(--line);border-radius:6px}}</style>
<script>(function(){{
{PLAIN_MAP}
const boats={names}, pts={}, colors=['#8a6d3b','#1f5f8b','#a23b3b','#3f7d4e','#6b4a8a','#c0712b'];
const map=L.map('vy-all',{{worldCopyJump:true,preferCanvas:true}});
plain(map);
map.fitBounds(L.latLngBounds(pts.map(p=>[p[1],p[2]])).pad(0.1),{{maxZoom:9}});
pts.forEach(p=>{{const b=boats[p[0]];L.circleMarker([p[1],p[2]],{{radius:Math.min(11,4+Math.sqrt(p[3])/2),weight:1,color:'#fff',fillColor:boats.length<=colors.length?colors[p[0]]:colors[0],fillOpacity:.75}})
 .bindPopup(()=>{{const d=document.createElement('div'),a=document.createElement('a');a.href='/dossier/'+b[0]+'/voyages';a.textContent=b[1];d.append(a,document.createElement('br'),p[3]+(p[3]===1?' day':' days')+' seen here');return d;}}).addTo(map);}});
}})();</script>"#, serde_json::to_string(&pts)?);
        h += &format!(r#"<h2>With AIS history ({})</h2><table><tr><th>Boat</th><th>Days seen</th><th>Last seen</th></tr>"#, seen.len());
        for b in &seen { h += &format!(r#"<tr><td><a href="/dossier/{}/voyages">{}</a></td><td>{}</td><td>{}</td></tr>"#, b.id, esc(&b.label), b.seen(None).0, b.last.as_deref().unwrap_or("")) }
        h += "</table>";
    } else { h += "</p>" }
    h += &other;
    if !not.is_empty() {
        const MOST: usize = 200;
        h += &format!(r#"<h2>No AIS history yet ({})</h2><p class="muted">On file, but not picked up by a US receiver on the days we hold: many older boats carry no AIS set, or we do not know her radio identity yet. Her page still tells where she was built, her home port, and her races and films if we have them.</p><ul>"#, not.len());
        for b in not.iter().take(MOST) { h += &format!(r#"<li><a href="/dossier/{}{}">{}</a></li>"#, b.id, if b.story { "/voyages" } else { "" }, esc(&b.label)) }
        h += "</ul>";
        if not.len() > MOST { h += &format!(r#"<p class="muted">The first {MOST} are shown. Add her name to narrow it down.</p>"#) }
    }
    Ok(Answer::Page(h + &format!(r#"<p class="muted small">Source: {SOURCE}, sample days. US waters and nearby only. <a href="/voyages">All the boats we can follow</a></p></article>"#)))
}

/// The boats with races or films on their map, whether AIS has seen them or not
fn told(all: &[Boat]) -> String {
    let rows: String = all.iter().filter(|b| b.raced || b.filmed).map(|b| format!(r#"<li{}><a href="/dossier/{}/voyages">{}</a> <small class="muted">{}</small></li>"#,
        match b.kind.as_str() { "" => "", k if in_fleet(k, Some(true)) => r#" class="of-power""#, _ => r#" class="of-sail""# }, b.id, esc(&b.label),
        match (b.raced, b.filmed) { (true, true) => "races, film", (true, _) => "races", _ => "film" })).collect();
    if rows.is_empty() { return rows }
    format!(r#"<h2>With races or films to tell</h2><ul class="vy-told">{rows}</ul><style>.vy-told{{columns:2 340px;gap:32px}}.vy-told li{{break-inside:avoid}}</style>
<p class="muted">Any other boat: type her name above.</p>"#)
}

/// The boats we hold position history for: Sail and Power, each A to Z (BJ Dec 3 2026), motor sailors and trawlers under their own heading; ?region= lists boats seen there
pub async fn index(pool: &sqlx::PgPool, ask: &Ask) -> Result<String> {
    let at = REGIONS.iter().position(|r| r.0 == ask.region);
    let region = at.map(|i| &REGIONS[i]);
    let all = boats(pool).await?;
    let rows: Vec<(&Boat, i64, usize)> = all.iter().map(|b| { let (d, n) = b.seen(at); (b, d, n) }).filter(|x| x.1 > 0).collect();
    let mut opts = String::from(r#"<option value="">Anywhere</option>"#);
    for r in REGIONS { opts += &format!(r#"<option value="{}"{}>{}</option>"#, r.0, if ask.region == r.0 { " selected" } else { "" }, r.1); }
    let q = region.map(|r| format!("?region={}", r.0)).unwrap_or_default();
    let mut h = format!(r#"<article class="report"><h1>Where has she been?{}</h1>
<p class="lede">Each boat's story on a map: where she was built, her races, her films, the port on her papers, and where AIS has seen her in US waters so far.</p>{}{}
<h2>Seen by AIS</h2><form method="get" action="/voyages"><label>Seen in <select name="region" onchange="this.form.submit()">{opts}</select></label></form>
<p class="muted">{} boats shown, A to Z. Source: {SOURCE}, sample days.</p>"#,
        region.map(|r| format!(": {}", r.1)).unwrap_or_default(), search_box("", craft_of(&ask.craft)), if region.is_none() { told(&all) } else { String::new() }, rows.len());
    // (heading, power icon, the sub-lists: kind, sub-heading)
    let lists: [(&str, bool, &[(&str, &str)]); 2] = [("Sail", false, &[("sail", "Sailboats"), ("motorsailer", "Motor sailors"), ("", "Class not settled yet")]),
                                                      ("Power", true, &[("power", "Power boats"), ("trawler", "Trawlers")])];
    h += r#"<style>.vy-two{display:grid;grid-template-columns:1fr 1fr;gap:0 32px;align-items:start}.vy-two>section{min-width:0}@media(max-width:860px){.vy-two{grid-template-columns:1fr}}</style><div class="vy-two">"#;
    for (head, power, subs) in lists {
        let (mut body, mut n) = (String::new(), 0);
        for (kind, sub) in subs {
            let mut t = String::new();
            let mut k = 0;
            for (b, days, spots) in &rows {
                if b.kind != *kind { continue; }
                let (id, label) = (&b.id, &b.label);
                k += 1;
                t += &format!(r#"<tr><td><a href="/dossier/{id}/voyages{q}">{}</a></td><td>{days}</td><td>{spots}</td></tr>"#, esc(label));
            }
            if k == 0 { continue; }
            n += k;
            body += &format!("<h3>{sub} ({k})</h3><table><tr><th>Boat</th><th>Days seen</th><th>Places (~6 nm apart)</th></tr>{t}</table>");
        }
        h += &format!(r#"<section id="{0}" class="of-{0}"><h2>{1} {head} ({n})</h2>{body}</section>"#, head.to_lowercase(), icon(power));
    }
    Ok(h + "</div></article>")
}

/// "Where is she?" at the top of a boat's page (BJ Dec 12 2026). The flag is the data itself: she has a last position, or she has not,
/// so a boat gets the link by herself on the day her first AIS position is loaded.
pub async fn dossier_link(conn: &mut PgConnection, hull: &str) -> Result<String> {
    if hull.len() != 36 { return Ok(String::new()); }
    let last: Option<(String, String, f64, f64)> = sqlx::query_as(sqlx::AssertSqlSafe(format!(
            "SELECT to_char(day, 'FMMonth FMDD, YYYY'), day::text, night_lat::float8, night_lon::float8 FROM bronze.ais_position WHERE mmsi IN ({MMSI_SQL}) ORDER BY day DESC LIMIT 1")))
        .bind(hull).fetch_optional(&mut *conn).await?;
    let boat = icon(is_power(conn, hull).await?);
    if let Some((day, iso, lat, lon)) = last {
        let place = region_of(lat, lon).map(|r| format!(", {r}")).unwrap_or_default();
        return Ok(format!(r#"<section class="report"><p class="vy-where">{boat} <a href="/dossier/{hull}/voyages"><b>Where is she?</b></a>
Last seen on AIS <time datetime="{iso}">{day}</time>{}. See where she has been, her whole story on the map.</p></section>"#, esc(&place)));
    }
    // She has a radio identity (MMSI) but no AIS set has been seen: say so plainly instead of an empty map (BJ Dec 11, 2026)
    let mmsi: Vec<String> = sqlx::query_scalar(MMSI_SQL).bind(hull).fetch_all(&mut *conn).await?;
    let story = if crate::story::kinds(&crate::story::events(conn, hull).await?) < 2 { String::new() } else {
        format!(r#"<section class="report"><p class="vy-where">{boat} <a href="/dossier/{hull}/voyages"><b>Where has she been?</b></a> Her story on the map.</p></section>"#) };
    Ok(if mmsi.is_empty() { story } else {
        story + &format!(r#"<section class="report"><p>{boat} <b>No AIS on record.</b> She has a radio identity (MMSI {}), but no AIS transponder has picked her up
on the days we hold. Many good older boats carry a VHF radio and no AIS set. If she has one, <a href="/dossier/{hull}/mine">tell us</a>.</p></section>"#,
            esc(&mmsi.join(", ")))
    })
}

/// Her AIS days, grouped by season and region (for the dossier and the teaser)
pub async fn seasons(conn: &mut PgConnection, hull: &str) -> Result<Vec<(String, Vec<(String, i64)>)>> {
    let mmsi: Vec<String> = sqlx::query_scalar(MMSI_SQL).bind(hull).fetch_all(&mut *conn).await?;
    if mmsi.is_empty() { return Ok(vec![]); }
    let have: bool = sqlx::query_scalar("SELECT to_regclass('bronze.ais_position') IS NOT NULL").fetch_one(&mut *conn).await?;
    if !have { return Ok(vec![]); }
    let rows: Vec<(String, f64, f64)> = sqlx::query_as("SELECT day::text, night_lat::float8, night_lon::float8 FROM bronze.ais_position
        WHERE mmsi = ANY($1) AND night_lat IS NOT NULL ORDER BY day").bind(&mmsi).fetch_all(&mut *conn).await?;
    let mut out: Vec<(i32, String, Vec<(String, i64)>)> = Vec::new();
    for (day, lat, lon) in rows {
        let (k, label) = season(&day);
        if out.last().map(|s| s.0) != Some(k) { out.push((k, label, vec![])); }
        let regs = &mut out.last_mut().unwrap().2;
        let name = region_of(lat, lon).unwrap_or("other waters (offshore or outside these regions)").to_string();
        match regs.iter_mut().find(|r| r.0 == name) { Some(r) => r.1 += 1, None => regs.push((name, 1)) }
    }
    Ok(out.into_iter().map(|(_, l, r)| (l, r)).collect())
}

/// Free, on the dossier preview: how much AIS history she has, with the open map
pub async fn teaser(conn: &mut PgConnection, hull: &str) -> Result<String> {
    let s = seasons(conn, hull).await?;
    if s.is_empty() { return Ok(String::new()); }
    let days: i64 = s.iter().flat_map(|x| x.1.iter().map(|r| r.1)).sum();
    let mut regions: Vec<&str> = s.iter().flat_map(|x| x.1.iter().map(|r| r.0.as_str())).collect();
    regions.sort(); regions.dedup();
    let boat = icon(is_power(conn, hull).await?);
    Ok(format!(r#"<p>{boat} <b>Where she has been:</b> AIS saw her on {days} days in {} season{}, in {} region{}. <a href="/dossier/{hull}/voyages">See her stops on the map</a>;
the season-by-season table is in the dossier.</p>"#, s.len(), if s.len() == 1 { "" } else { "s" }, regions.len(), if regions.len() == 1 { "" } else { "s" }))
}

/// In the paid dossier: her seasons and regions, and the map (the link carries the proof of payment)
pub async fn dossier_section(conn: &mut PgConnection, hull: &str, cs: Option<&str>) -> Result<String> {
    let s = seasons(conn, hull).await?;
    let mut h = String::from(r#"<section class="report"><h2>Where she has been</h2>"#);
    if s.is_empty() {
        h += r#"<p class="muted">No AIS history for her yet (we may not know her MMSI, or she has not been near a US receiver on the days we hold).</p></section>"#;
        return Ok(h);
    }
    let ask = Ask { cs: cs.unwrap_or_default().to_string(), ..Default::default() };
    let boat = icon(is_power(conn, hull).await?);
    h += &format!(r#"<p>{boat} <a href="/dossier/{hull}/voyages?x=1{}"><b>Open the map</b></a>: her stops, oldest first; ask where she was in a region or between two dates.</p>
<table><tr><th>Season</th><th>Where AIS saw her (nights)</th></tr>"#, ask.pass());
    for (label, regs) in &s {
        h += &format!("<tr><td>{}</td><td>{}</td></tr>", esc(label),
            regs.iter().map(|(r, n)| format!("{} ({n})", esc(r))).collect::<Vec<_>>().join(", "));
    }
    Ok(h + &format!(r#"</table><p class="muted small">Source: {SOURCE}, sample days. Seen somewhere is a record; not seen proves little (out of
receiver range, AIS off, or days not yet loaded). Winter = November to April.</p></section>"#))
}

/// Charter hubs (BACKLOG "CHARTER SIGNAL"): (name, south, north, west, east)
const HUBS: &[(&str, f64, f64, f64, f64)] = &[
    ("Tortola / Road Town (BVI)", 18.36, 18.50, -64.80, -64.52),
    ("St Thomas (USVI)", 18.28, 18.38, -65.05, -64.82),
    ("St Martin", 17.98, 18.13, -63.20, -62.95),
    ("Marsh Harbour, Abacos", 26.45, 26.62, -77.15, -76.95),
    ("Nassau (Bahamas)", 24.98, 25.10, -77.45, -77.25),
];

/// The charter pattern, per season: many nights based at a charter hub with out-and-back trips of 3 to 10 days.
/// Returns one cited finding per season that shows it (empty = no pattern in the days we hold).
pub async fn charter_findings(conn: &mut PgConnection, hull: &str) -> Result<Vec<String>> {
    let have: bool = sqlx::query_scalar("SELECT to_regclass('bronze.ais_position') IS NOT NULL").fetch_one(&mut *conn).await?;
    if !have { return Ok(vec![]) }
    let (_, st, _) = stops(conn, hull, &Ask::default()).await?;
    let hub = |s: &Stop| HUBS.iter().find(|h| s.lat >= h.1 && s.lat <= h.2 && s.lon >= h.3 && s.lon <= h.4).map(|h| h.0);
    // season -> hub -> (nights, trips)
    let mut by: std::collections::BTreeMap<(i32, String), std::collections::HashMap<&str, (i64, i64)>> = Default::default();
    for (i, s) in st.iter().enumerate() {
        let Some(h) = hub(s) else { continue };
        let e = by.entry(season(&s.from)).or_default().entry(h).or_insert((0, 0));
        e.0 += s.days;
        // an out-and-back: she leaves this hub and is back at the same hub 3 to 10 days later
        if let Some(j) = st[i + 1..].iter().position(|x| hub(x) == Some(h)) {
            let back = &st[i + 1 + j];
            if j >= 1 {
                let gap = day_n(&back.from) - day_n(&s.to);
                if (3..=10).contains(&gap) { e.1 += 1; }
            }
        }
    }
    let mut out = Vec::new();
    for ((_, label), hubs) in by {
        for (h, (nights, trips)) in hubs {
            if nights >= 14 && trips >= 3 {
                out.push(format!("Based at {h}, {label}: {nights} nights there and {trips} out-and-back trips of 3 to 10 days, the pattern of a charter boat."));
            }
        }
    }
    Ok(out)
}

/// days since 1970 for a yyyy-mm-dd string (civil calendar, no time zones)
fn day_n(d: &str) -> i64 {
    let (y, m, dd): (i64, i64, i64) = (d[..4].parse().unwrap_or(1970), d[5..7].parse().unwrap_or(1), d[8..10].parse().unwrap_or(1));
    let (y, m) = if m <= 2 { (y - 1, m + 12) } else { (y, m) };
    365 * y + y / 4 - y / 100 + y / 400 + (153 * (m - 3) + 2) / 5 + dd - 719469
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn the_search_box_finds_by_name_model_and_number() {
        let hers = words("JESSICA (Hinckley Sou'wester 42 1984) [USCG 541988] Hinckley Sou'wester 42 Henry R. Hinckley & Co.");
        for q in ["jessica", "Hinckley 42", "hinck sou'wester", "souwester 42", "USCG # 541988", "541988", "O.N. 541988"] { assert!(matches(&asked_words(q), &hers), "{q}") }
        for q in ["hinckley 40", "54", "5419", "jessica 541989", "sabre"] { assert!(!matches(&asked_words(q), &hers), "{q}") }
        assert!(asked_words(" '# ").is_empty());
    }
    #[test]
    fn sail_or_power_comes_first_and_loses_no_boat() {
        for (kind, sail, power) in [("sail", true, false), ("motorsailer", true, false), ("power", false, true), ("trawler", false, true), ("", true, true)] {
            assert_eq!((in_fleet(kind, Some(false)), in_fleet(kind, Some(true)), in_fleet(kind, None)), (sail, power, true), "{kind}");
        }
        assert_eq!((craft_of("sail"), craft_of("power"), craft_of("x")), (Some(false), Some(true), None));
        let b = search_box("", Some(true));
        assert!(b.contains(r#"value="power" required checked"#) && !b.contains(r#"value="sail" required checked"#));
    }
    #[test]
    fn a_region_counts_only_its_own_days() {
        let b = Boat { id: String::new(), label: String::new(), kind: String::new(), last: None, words: vec![], story: false, raced: false, filmed: false,
                       spots: vec![(18.3, -64.9, 3, 0b11), (18.3, -64.9, 2, 0b01), (41.5, -71.3, 5, 0b1000000)] };
        assert_eq!((b.seen(None), b.seen(Some(0)), b.seen(Some(1)), b.seen(Some(2))), ((10, 2), (5, 1), (3, 1), (0, 0)));
    }
}
