//! "Where in the world has she been?" (4.0 #1b, BACKLOG "THE LOOK"): a world map of a boat's stops from AIS.
//!
//!   /dossier/<hull>/voyages   the map for one boat
//!   /voyages                  the boats we have position history for (most stops first), to pick one
//! Shown only when NALA_VOYAGES=1 (staging). Live gets it once BJ decides who sees it and what it costs (the paid query).
//! Data: bronze.ais_position (migration 51, one row per boat per day) for her accepted MMSI(s) and an owner-given MMSI.
//! A stop = days in a row whose night spot is within 5 km of the first; positions rounded to 0.01° (~1 km).
//! The owner is never named here (memory ais-mmsi-public).

use anyhow::Result;
use sqlx::{PgConnection, Row};

use crate::esc;

pub fn enabled() -> bool { std::env::var("NALA_VOYAGES").as_deref() == Ok("1") }

const SOURCE: &str = "NOAA / BOEM Marine Cadastre AIS (US coastal waters)";

struct Stop { from: String, to: String, days: i64, lat: f64, lon: f64, sog: f64 }

fn km(a: (f64, f64), b: (f64, f64)) -> f64 {
    let (la1, la2) = (a.0.to_radians(), b.0.to_radians());
    let (dla, dlo) = (la2 - la1, (b.1 - a.1).to_radians());
    let h = (dla / 2.0).sin().powi(2) + la1.cos() * la2.cos() * (dlo / 2.0).sin().powi(2);
    6371.0 * 2.0 * h.sqrt().asin()
}

const MMSI_SQL: &str = "SELECT value_text FROM core.claim WHERE entity_id::text = $1 AND attribute = 'mmsi' AND status = 'accepted' AND recorded_to IS NULL
                        UNION SELECT mmsi FROM member.owned_boat WHERE hull_id::text = $1 AND ended_at IS NULL AND mmsi IS NOT NULL";

async fn stops(conn: &mut PgConnection, hull: &str) -> Result<(Vec<String>, Vec<Stop>)> {
    let mmsi: Vec<String> = sqlx::query_scalar(MMSI_SQL).bind(hull).fetch_all(&mut *conn).await?;
    let rows = sqlx::query("SELECT day::text, night_lat::float8, night_lon::float8, coalesce(max_sog, 0)::float8 FROM bronze.ais_position
                             WHERE mmsi = ANY($1) AND night_lat IS NOT NULL ORDER BY day")
        .bind(&mmsi).fetch_all(&mut *conn).await?;
    let mut out: Vec<Stop> = Vec::new();
    for r in rows {
        let (day, lat, lon, sog): (String, f64, f64, f64) = (r.get(0), r.get(1), r.get(2), r.get(3));
        match out.last_mut() {
            Some(s) if km((s.lat, s.lon), (lat, lon)) < 5.0 => { s.to = day; s.days += 1; s.sog = s.sog.max(sog); }
            _ => out.push(Stop { from: day.clone(), to: day, days: 1, lat, lon, sog }),
        }
    }
    Ok((mmsi, out))
}

/// The map page; None when there is no such boat
pub async fn page(conn: &mut PgConnection, hull: &str) -> Result<Option<String>> {
    let Some(label): Option<String> = sqlx::query_scalar(
        "SELECT label FROM core.entity WHERE entity_id::text = $1 AND entity_type = 'hull' AND merged_into IS NULL")
        .bind(hull).fetch_optional(&mut *conn).await? else { return Ok(None) };
    let (mmsi, stops) = stops(conn, hull).await?;
    let name = esc(label.split(" [").next().unwrap_or(&label));
    let mut h = format!(r#"<article class="report"><p class="kicker">Where in the world has she been?</p><h1>{name}</h1>"#);
    if stops.is_empty() {
        h += if mmsi.is_empty() { "<p>We do not know her MMSI yet, so we cannot follow her AIS.</p>" }
             else { "<p>No AIS positions for her in the history we hold so far.</p>" };
        h += &format!(r#"<p><a href="/dossier/{hull}">← Back to her page</a></p></article>"#);
        return Ok(Some(h));
    }
    let span = format!("{} to {}", stops[0].from, stops[stops.len() - 1].to);
    let pts: Vec<serde_json::Value> = stops.iter().enumerate().map(|(i, s)| serde_json::json!({
        "n": i + 1, "from": s.from, "to": s.to, "days": s.days,
        "lat": (s.lat * 100.0).round() / 100.0, "lon": (s.lon * 100.0).round() / 100.0, "sog": s.sog })).collect();
    let data = serde_json::to_string(&pts)?.replace("</", "<\\/");
    h += &format!(r#"<p class="muted">{} stops between {span}, one sailboat per stop, oldest first. Click one for its dates and place.
Source: {SOURCE}; MMSI {}. Positions rounded to about 1 km.</p>
<div class="vy-bar"><button id="vy-skip">Skip</button> <button id="vy-replay">Replay</button> <span id="vy-now" class="muted"></span></div>
<div id="vy-map"></div>
<p class="muted small">Sample history only: one day a week in Jan–Jun 2023 and Jul–Dec 2024, US waters. Full daily history comes with the backfill.</p>
<p><a href="/dossier/{hull}">← Back to her page</a> · <a href="/voyages">Other boats</a></p></article>
<link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.9.4/leaflet.min.css">
<script src="https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.9.4/leaflet.min.js"></script>
<style>#vy-map{{height:560px;border:1px solid var(--line);border-radius:6px;margin:8px 0}} .vy-bar button{{padding:4px 12px}}
.vy-boat{{font-size:22px;line-height:1;filter:drop-shadow(0 1px 1px rgba(0,0,0,.4))}}
.vy-boat.drop{{animation:vydrop .6s ease-out}} @keyframes vydrop{{from{{transform:translateY(-40px);opacity:0}}to{{transform:none;opacity:1}}}}
@media (prefers-reduced-motion: reduce){{.vy-boat.drop{{animation:none}}}}</style>
<script>(function(){{
const pts={data};
const map=L.map('vy-map',{{worldCopyJump:true}});
L.tileLayer('https://{{s}}.tile.openstreetmap.org/{{z}}/{{x}}/{{y}}.png',{{maxZoom:17,attribution:'&copy; OpenStreetMap contributors'}}).addTo(map);
map.fitBounds(L.latLngBounds(pts.map(p=>[p.lat,p.lon])).pad(0.15));
const layer=L.layerGroup().addTo(map); let line, timer, i=0;
const step=Math.max(80,Math.min(1000,20000/pts.length));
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
}})();</script>"#, stops.len(), esc(&mmsi.join(", ")));
    Ok(Some(h))
}

/// The boats we hold position history for, most stops first (staging picker)
pub async fn index(conn: &mut PgConnection) -> Result<String> {
    let rows = sqlx::query("SELECT e.entity_id::text, e.label, count(*) AS days,
              count(DISTINCT (round(p.night_lat, 1), round(p.night_lon, 1))) AS spots
         FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id AND e.merged_into IS NULL
         JOIN bronze.ais_position p ON p.mmsi = c.value_text
        WHERE c.attribute = 'mmsi' AND c.status = 'accepted' AND c.recorded_to IS NULL
        GROUP BY 1, 2 ORDER BY spots DESC, days DESC LIMIT 200").fetch_all(&mut *conn).await?;
    let mut h = format!(r#"<article class="report"><p class="kicker">Where in the world has she been?</p><h1>Boats with AIS history</h1>
<p class="muted">{} boats shown (most places first). Source: {SOURCE}, sample days.</p><table><tr><th>Boat</th><th>Days seen</th><th>Places (~10 km)</th></tr>"#, rows.len());
    for r in rows {
        let (id, label, days, spots): (String, String, i64, i64) = (r.get(0), r.get(1), r.get(2), r.get(3));
        h += &format!(r#"<tr><td><a href="/dossier/{id}/voyages">{}</a></td><td>{days}</td><td>{spots}</td></tr>"#, esc(&label));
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
