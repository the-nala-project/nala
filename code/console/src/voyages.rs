//! "Where in the world has she been?" (4.0 #1b, BACKLOG "THE LOOK"): a world map of a boat's stops from AIS.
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

/// The map page; None when there is no such boat
pub async fn page(conn: &mut PgConnection, hull: &str, ask: &Ask) -> Result<Option<String>> {
    let Some(label): Option<String> = sqlx::query_scalar(
        "SELECT label FROM core.entity WHERE entity_id::text = $1 AND entity_type = 'hull' AND merged_into IS NULL")
        .bind(hull).fetch_optional(&mut *conn).await? else { return Ok(None) };
    let power = is_power(conn, hull).await?;
    let (mmsi, stops, held) = stops(conn, hull, ask).await?;
    let name = esc(label.split(" [").next().unwrap_or(&label));
    let region = REGIONS.iter().find(|r| r.0 == ask.region);
    let question = match region { Some(r) => format!("Where in {} has she been?", r.1.trim_start_matches("The ")
                                                     .split(':').next().unwrap_or(r.1)).replace("in Caribbean", "in the Caribbean")
                                                     .replace("in Bahamas", "in the Bahamas"),
                                  None => "Where in the world has she been?".into() };
    let mut h = format!(r#"<article class="report"><p class="kicker">{}</p><h1>{name}</h1>"#, esc(&question));
    if mmsi.is_empty() || held.is_none() {
        h += if mmsi.is_empty() { "<p>We do not know her MMSI yet, so we cannot follow her AIS.</p>" }
             else { "<p>No AIS positions for her in the history we hold so far.</p>" };
        h += &format!(r#"<p><a href="/dossier/{hull}">← Back to her page</a></p></article>"#);
        return Ok(Some(h));
    }
    h += &form(hull, ask, &held);
    let (lo, hi) = held.clone().unwrap_or_default();
    let period = match (date_ok(&ask.from), date_ok(&ask.to)) {
        (true, true) => format!("between {} and {}", ask.from, ask.to),
        (true, false) => format!("since {}", ask.from), (false, true) => format!("up to {}", ask.to),
        _ => format!("in the history we hold ({lo} to {hi})"),
    };
    let place = region.map(|r| format!(" in {}", r.1.replacen("The ", "the ", 1))).unwrap_or_default();
    let days: i64 = stops.iter().map(|s| s.days).sum();
    h += &if stops.is_empty() {
        format!(r#"<p><b>Not seen{place} {period}.</b> <span class="muted">That means no US-receiver AIS night position there on the days we hold;
she may have been out of receiver range, her AIS off, or the days not yet loaded.</span></p>"#)
    } else {
        format!(r#"<p><b>{} stops{place} {period}</b>, seen on {days} days. One {} per stop, oldest first; click one for its dates and place.</p>"#, stops.len(), if power { "motorboat" } else { "sailboat" })
    };
    let pts: Vec<serde_json::Value> = stops.iter().enumerate().map(|(i, s)| serde_json::json!({
        "n": i + 1, "from": s.from, "to": s.to, "days": s.days,
        "lat": (s.lat * 100.0).round() / 100.0, "lon": (s.lon * 100.0).round() / 100.0, "sog": s.sog })).collect();
    let data = serde_json::to_string(&pts)?.replace("</", "<\\/");
    let bx = region.map(|r| format!("[[{},{}],[{},{}]]", r.2, r.4, r.3, r.5)).unwrap_or_else(|| "null".into());
    let cover = coverage(conn).await?;
    h += &format!(r#"<div class="vy-bar"><button id="vy-skip">Skip</button> <button id="vy-replay">Replay</button> <span id="vy-now" class="muted"></span></div>
</article><div id="vy-map"></div><article class="report">
<p class="vy-note"><b>ⓘ Where we can see her.</b> These positions come from AIS receivers on the US shore, which hear a boat out to
roughly 20–40 nautical miles. So we see the US coasts, the Great Lakes, Hawaii, Puerto Rico and the Virgin Islands (US and British), the western
Bahamas and the edge of the Maritimes. We cannot yet follow her round the world: further down the islands, Europe and the open
ocean need satellite AIS, which comes later. <span class="muted">{cover}</span></p>
<p class="muted small">Source: {SOURCE}; MMSI {}. Positions rounded to about half a nautical mile.</p>
<p><a href="/dossier/{hull}{back}">← Back to her dossier</a>{others}</p></article>
<link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.9.4/leaflet.min.css">
<script src="https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.9.4/leaflet.min.js"></script>
<style>#vy-map{{height:78vh;min-height:520px;width:min(1500px,calc(100vw - 32px));margin:8px auto;border:1px solid var(--line);border-radius:6px}}
.vy-bar button{{padding:4px 12px}} .vy-ask{{display:flex;flex-wrap:wrap;gap:10px 16px;align-items:end;margin:10px 0}}
.vy-ask label{{display:flex;flex-direction:column;font-size:13px;color:var(--muted)}} .vy-ask a{{font-size:14px}} .vy-note{{background:var(--panel);border-left:3px solid var(--brass);padding:10px 14px;font-size:15px}}
.vy-boat{{color:var(--brass);line-height:0;filter:drop-shadow(0 0 1px #fff) drop-shadow(0 1px 1px rgba(0,0,0,.45))}}
.vy-boat.drop{{animation:vydrop .6s ease-out}} @keyframes vydrop{{from{{transform:translateY(-40px);opacity:0}}to{{transform:none;opacity:1}}}}
@media (prefers-reduced-motion: reduce){{.vy-boat.drop{{animation:none}}}}</style>
<script>(function(){{
const pts={data}, box={bx};
const map=L.map('vy-map',{{worldCopyJump:true}});
L.tileLayer('https://{{s}}.tile.openstreetmap.org/{{z}}/{{x}}/{{y}}.png',{{maxZoom:17,attribution:'&copy; OpenStreetMap contributors'}}).addTo(map);
if(box) L.rectangle(box,{{color:'#8a6d3b',weight:1,fill:false,dashArray:'2 6'}}).addTo(map);
// default view: the US East Coast from the Maritimes down through the Caribbean, widened to take in all her stops
let b=L.latLngBounds(box||[[10,-88],[48,-59]]); pts.forEach(p=>b.extend([p.lat,p.lon])); if(box&&pts.length) b=L.latLngBounds(pts.map(p=>[p.lat,p.lon])).extend(box);
map.fitBounds(b.pad(0.05));
const layer=L.layerGroup().addTo(map); let line, timer, i=0;
const step=Math.max(80,Math.min(1000,20000/Math.max(pts.length,1)));
const now=document.getElementById('vy-now');
function txt(p){{return '<b>Stop '+p.n+'</b><br>'+(p.from===p.to?p.from:p.from+' to '+p.to)+
  (p.days>1?' ('+p.days+' days seen)':'')+'<br>'+p.lat.toFixed(2)+', '+p.lon.toFixed(2)+
  '<br><small>{SOURCE}</small>';}}
function add(p,anim){{
  L.marker([p.lat,p.lon],{{icon:L.divIcon({{className:'',html:'<div class="vy-boat'+(anim?' drop':'')+'"><svg viewBox="0 0 32 28" width="26" height="23" aria-hidden="true" fill="currentColor">{boat}</svg></div>',iconSize:[26,23],iconAnchor:[13,21]}})}})
   .bindPopup(txt(p)).addTo(layer);
  line.addLatLng([p.lat,p.lon]); now.textContent=p.from;
}}
function start(){{
  clearInterval(timer); layer.clearLayers(); i=0;
  line=L.polyline([],{{color:'#8a6d3b',weight:1.5,opacity:.5,dashArray:'4 6'}}).addTo(layer);
  if(matchMedia('(prefers-reduced-motion: reduce)').matches){{skip();return;}}
  timer=setInterval(()=>{{ if(i>=pts.length){{clearInterval(timer);now.textContent='';return;}} add(pts[i++],true); }},step);
}}
function skip(){{ clearInterval(timer); while(i<pts.length) add(pts[i++],false); now.textContent=''; }}
document.getElementById('vy-skip').onclick=skip; document.getElementById('vy-replay').onclick=start;
start();
}})();</script>"#, esc(&mmsi.join(", ")),
        back = if ask.pass().is_empty() { String::new() } else { format!("?cs={}", esc(&ask.cs)) },
        boat = paths(power),
        others = r#" · <a href="/voyages">Other boats</a>"#);
    Ok(Some(h))
}

/// The boats we hold position history for: Sail and Power, each A to Z (BJ Dec 3 2026), motor sailors and trawlers under their own heading; ?region= lists boats seen there
pub async fn index(conn: &mut PgConnection, ask: &Ask) -> Result<String> {
    let region = REGIONS.iter().find(|r| r.0 == ask.region);
    let bx = region.map(|r| (r.2, r.3, r.4, r.5)).unwrap_or((-90.0, 90.0, -180.0, 180.0));
    // two fenced steps: our boats' MMSIs first, then only their positions (one join over both took over a minute on live)
    let rows = sqlx::query("WITH c AS MATERIALIZED (
            SELECT DISTINCT e.entity_id, e.label, c.value_text AS mmsi
              FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id AND e.entity_type = 'hull' AND e.merged_into IS NULL
             WHERE c.attribute = 'mmsi' AND c.status = 'accepted' AND c.recorded_to IS NULL
               -- boats of the set-aside modern classes (2000 on, migration 69) stay off public lists; their own maps still open
               AND NOT EXISTS (SELECT 1 FROM core.relationship r JOIN core.claim m ON m.entity_id = r.to_entity AND m.attribute = 'design_era'
                                AND m.value_text = 'modern' AND m.status = 'accepted' AND m.recorded_to IS NULL
                               WHERE r.from_entity = e.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status = 'accepted')),
          p AS MATERIALIZED (
            SELECT mmsi, round(night_lat, 1) AS la, round(night_lon, 1) AS lo, count(*) AS n FROM bronze.ais_position
             WHERE mmsi IN (SELECT mmsi FROM c) AND night_lat BETWEEN $1 AND $2 AND night_lon BETWEEN $3 AND $4 GROUP BY 1, 2, 3)
          SELECT c.entity_id::text, c.label, sum(p.n)::bigint AS days, count(DISTINCT (p.la, p.lo)) AS spots,
                 (SELECT max(CASE WHEN gold.design_kind(r.to_entity) = 'power' AND EXISTS (SELECT 1 FROM core.claim s WHERE s.entity_id = r.to_entity
                                        AND s.attribute = 'power_style' AND s.value_text = 'trawler' AND s.status = 'accepted' AND s.recorded_to IS NULL) THEN 'trawler'
                                  ELSE gold.design_kind(r.to_entity) END)
                    FROM core.relationship r WHERE r.from_entity = c.entity_id AND r.rel_type = 'instance_of_design'
                     AND r.recorded_to IS NULL AND r.status = 'accepted') AS kind
            FROM c JOIN p USING (mmsi) GROUP BY c.entity_id, c.label ORDER BY upper(regexp_replace(c.label, '^[^A-Za-z0-9]+', '')), c.entity_id LIMIT 3000")
        .bind(bx.0).bind(bx.1).bind(bx.2).bind(bx.3).fetch_all(&mut *conn).await?;
    let mut rows = rows;   // A to Z, numbers by value (BJ Dec 9)
    rows.sort_by(|a, b| crate::order::boat_cmp(&a.get::<String, _>(1), &b.get::<String, _>(1)));
    let mut opts = String::from(r#"<option value="">Anywhere</option>"#);
    for r in REGIONS { opts += &format!(r#"<option value="{}"{}>{}</option>"#, r.0, if ask.region == r.0 { " selected" } else { "" }, r.1); }
    let q = region.map(|r| format!("?region={}", r.0)).unwrap_or_default();
    let mut h = format!(r#"<article class="report"><h1>Where has she been? (AIS tracking history){}</h1>
<form method="get" action="/voyages"><label>Seen in <select name="region" onchange="this.form.submit()">{opts}</select></label></form>
<p class="muted">{} boats shown, A to Z. Source: {SOURCE}, sample days.</p>"#,
        region.map(|r| format!(": {}", r.1)).unwrap_or_default(), rows.len());
    // (heading, power icon, the sub-lists: kind, sub-heading)
    let lists: [(&str, bool, &[(&str, &str)]); 2] = [("Sail", false, &[("sail", "Sailboats"), ("motorsailer", "Motor sailors"), ("", "Class not settled yet")]),
                                                      ("Power", true, &[("power", "Power boats"), ("trawler", "Trawlers")])];
    h += r#"<style>.vy-two{display:grid;grid-template-columns:1fr 1fr;gap:0 32px;align-items:start}.vy-two>section{min-width:0}@media(max-width:860px){.vy-two{grid-template-columns:1fr}}</style><div class="vy-two">"#;
    for (head, power, subs) in lists {
        let (mut body, mut n) = (String::new(), 0);
        for (kind, sub) in subs {
            let mut t = String::new();
            let mut k = 0;
            for r in &rows {
                if r.get::<Option<String>, _>("kind").unwrap_or_default() != *kind { continue; }
                let (id, label, days, spots): (String, String, i64, i64) = (r.get(0), r.get(1), r.get(2), r.get(3));
                k += 1;
                t += &format!(r#"<tr><td><a href="/dossier/{id}/voyages{q}">{}</a></td><td>{days}</td><td>{spots}</td></tr>"#, esc(&label));
            }
            if k == 0 { continue; }
            n += k;
            body += &format!("<h3>{sub} ({k})</h3><table><tr><th>Boat</th><th>Days seen</th><th>Places (~6 nm apart)</th></tr>{t}</table>");
        }
        h += &format!(r#"<section id="{}"><h2>{} {head} ({n})</h2>{body}</section>"#, head.to_lowercase(), icon(power));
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
Last seen on AIS <time datetime="{iso}">{day}</time>{}. See her voyages on the map.</p></section>"#, esc(&place)));
    }
    // She has a radio identity (MMSI) but no AIS set has been seen: say so plainly instead of an empty map (BJ Dec 11, 2026)
    let mmsi: Vec<String> = sqlx::query_scalar(MMSI_SQL).bind(hull).fetch_all(&mut *conn).await?;
    Ok(if mmsi.is_empty() { String::new() } else {
        format!(r#"<section class="report"><p>{boat} <b>No AIS on record.</b> She has a radio identity (MMSI {}), but no AIS transponder has picked her up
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
