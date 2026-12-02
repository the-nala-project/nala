//! "Where in the world has she been?" (4.0 #1b, BACKLOG "THE LOOK"): a world map of a boat's stops from AIS.
//!
//!   /dossier/<hull>/voyages?from=2024-06-01&to=2025-09-30&region=caribbean   the map for one boat, optionally narrowed
//!   /voyages                  the boats we have position history for (most stops first), to pick one
//! Shown only when NALA_VOYAGES=1 (staging). Live gets it once BJ decides who sees it and what it costs (the paid query:
//! all history, or a time interval and/or a region, BACKLOG "PRODUCT SHAPE").
//! Data: bronze.ais_position (migration 51, one row per boat per day) for her accepted MMSI(s) and an owner-given MMSI.
//! A stop = days in a row whose night spot is within 3 nautical miles of the first; positions rounded to 0.01° (~0.6 nm). BJ: nautical miles only.
//! The owner is never named here (memory ais-mmsi-public).

use anyhow::Result;
use sqlx::{PgConnection, Row};

use crate::esc;

pub fn enabled() -> bool { std::env::var("NALA_VOYAGES").as_deref() == Ok("1") }

const SOURCE: &str = "NOAA / BOEM Marine Cadastre AIS (US receivers)";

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
<button>Show</button> <a href="/dossier/{hull}/voyages">All her history</a>
<a href="/dossier/{hull}/voyages?region=caribbean&amp;from=2024-06-01&amp;to=2025-09-30">Caribbean, Jun 2024 to Sep 2025</a></form>"#,
        esc(&ask.from), esc(&ask.to))
}

/// The map page; None when there is no such boat
pub async fn page(conn: &mut PgConnection, hull: &str, ask: &Ask) -> Result<Option<String>> {
    let Some(label): Option<String> = sqlx::query_scalar(
        "SELECT label FROM core.entity WHERE entity_id::text = $1 AND entity_type = 'hull' AND merged_into IS NULL")
        .bind(hull).fetch_optional(&mut *conn).await? else { return Ok(None) };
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
        format!(r#"<p><b>{} stops{place} {period}</b>, seen on {days} days. One sailboat per stop, oldest first; click one for its dates and place.</p>"#, stops.len())
    };
    let pts: Vec<serde_json::Value> = stops.iter().enumerate().map(|(i, s)| serde_json::json!({
        "n": i + 1, "from": s.from, "to": s.to, "days": s.days,
        "lat": (s.lat * 100.0).round() / 100.0, "lon": (s.lon * 100.0).round() / 100.0, "sog": s.sog })).collect();
    let data = serde_json::to_string(&pts)?.replace("</", "<\\/");
    let bx = region.map(|r| format!("[[{},{}],[{},{}]]", r.2, r.4, r.3, r.5)).unwrap_or_else(|| "null".into());
    h += &format!(r#"<div class="vy-bar"><button id="vy-skip">Skip</button> <button id="vy-replay">Replay</button> <span id="vy-now" class="muted"></span></div>
</article><div id="vy-map"></div><article class="report">
<p class="vy-note"><b>ⓘ Where we can see her.</b> These positions come from AIS receivers on the US shore, which hear a boat out to
roughly 20–40 nautical miles. So we see the US coasts, the Great Lakes, Hawaii, Puerto Rico and the Virgin Islands (US and British), the western
Bahamas and the edge of the Maritimes. We cannot yet follow her round the world: further down the islands, Europe and the open
ocean need satellite AIS, which comes later. <span class="muted">History so far is a sample, one day a week in Jan–Jun 2023 and Jul–Dec 2024;
NOAA has not published 2025 yet.</span></p>
<p class="muted small">Source: {SOURCE}; MMSI {}. Positions rounded to about half a nautical mile.</p>
<p><a href="/dossier/{hull}">← Back to her page</a> · <a href="/voyages">Other boats</a></p></article>
<link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.9.4/leaflet.min.css">
<script src="https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.9.4/leaflet.min.js"></script>
<style>#vy-map{{height:78vh;min-height:520px;width:min(1500px,calc(100vw - 32px));margin:8px auto;border:1px solid var(--line);border-radius:6px}}
.vy-bar button{{padding:4px 12px}} .vy-ask{{display:flex;flex-wrap:wrap;gap:10px 16px;align-items:end;margin:10px 0}}
.vy-ask label{{display:flex;flex-direction:column;font-size:13px;color:var(--muted)}} .vy-ask a{{font-size:14px}} .vy-note{{background:var(--panel);border-left:3px solid var(--brass);padding:10px 14px;font-size:15px}}
.vy-boat{{font-size:22px;line-height:1;filter:drop-shadow(0 1px 1px rgba(0,0,0,.4))}}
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
  L.marker([p.lat,p.lon],{{icon:L.divIcon({{className:'',html:'<div class="vy-boat'+(anim?' drop':'')+'">⛵</div>',iconSize:[24,24],iconAnchor:[12,20]}})}})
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
}})();</script>"#, esc(&mmsi.join(", ")));
    Ok(Some(h))
}

/// The boats we hold position history for, most stops first (staging picker); ?region= lists boats seen there
pub async fn index(conn: &mut PgConnection, ask: &Ask) -> Result<String> {
    let region = REGIONS.iter().find(|r| r.0 == ask.region);
    let bx = region.map(|r| (r.2, r.3, r.4, r.5)).unwrap_or((-90.0, 90.0, -180.0, 180.0));
    let rows = sqlx::query("SELECT e.entity_id::text, e.label, count(*) AS days,
              count(DISTINCT (round(p.night_lat, 1), round(p.night_lon, 1))) AS spots
         FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id AND e.merged_into IS NULL
         JOIN bronze.ais_position p ON p.mmsi = c.value_text
        WHERE c.attribute = 'mmsi' AND c.status = 'accepted' AND c.recorded_to IS NULL
          AND p.night_lat BETWEEN $1 AND $2 AND p.night_lon BETWEEN $3 AND $4
        GROUP BY 1, 2 ORDER BY spots DESC, days DESC LIMIT 200")
        .bind(bx.0).bind(bx.1).bind(bx.2).bind(bx.3).fetch_all(&mut *conn).await?;
    let mut opts = String::from(r#"<option value="">Anywhere</option>"#);
    for r in REGIONS { opts += &format!(r#"<option value="{}"{}>{}</option>"#, r.0, if ask.region == r.0 { " selected" } else { "" }, r.1); }
    let q = region.map(|r| format!("?region={}", r.0)).unwrap_or_default();
    let mut h = format!(r#"<article class="report"><p class="kicker">Where in the world has she been?</p><h1>Boats with AIS history{}</h1>
<form method="get" action="/voyages"><label>Seen in <select name="region" onchange="this.form.submit()">{opts}</select></label></form>
<p class="muted">{} boats shown (most places first). Source: {SOURCE}, sample days.</p><table><tr><th>Boat</th><th>Days seen</th><th>Places (~6 nm apart)</th></tr>"#,
        region.map(|r| format!(": {}", r.1)).unwrap_or_default(), rows.len());
    for r in rows {
        let (id, label, days, spots): (String, String, i64, i64) = (r.get(0), r.get(1), r.get(2), r.get(3));
        h += &format!(r#"<tr><td><a href="/dossier/{id}/voyages{q}">{}</a></td><td>{days}</td><td>{spots}</td></tr>"#, esc(&label));
    }
    Ok(h + "</table></article>")
}

/// Link under a boat's dossier when she has history (only when enabled)
pub async fn dossier_link(conn: &mut PgConnection, hull: &str) -> Result<String> {
    if !enabled() || hull.len() != 36 { return Ok(String::new()); }
    let has: bool = sqlx::query_scalar(sqlx::AssertSqlSafe(format!("SELECT EXISTS (SELECT 1 FROM bronze.ais_position WHERE mmsi IN ({MMSI_SQL}))")))
        .bind(hull).fetch_one(&mut *conn).await?;
    Ok(if has { format!(r#"<section class="report"><p>⛵ <a href="/dossier/{hull}/voyages"><b>Where in the world has she been?</b></a> Her stops on a map, from AIS.</p></section>"#) }
       else { String::new() })
}
