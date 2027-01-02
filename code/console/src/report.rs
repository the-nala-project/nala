//! Pedigree Report (Claude's file): one boat, everything we know, each fact with its source and status.
//! This is the product demo for decision 44 ("Pedigree Search"). What it adds beyond the broker's page:
//!   - lineage: designer and builder, with their other designs/hulls in the database and known aliases
//!   - sister ships: the same design elsewhere, and how this boat compares (dimensions, ballast, price)
//!   - computed ratios from the facts (ballast ratio, beam ratio); missing inputs are named, never guessed
//!   - market: every listing of this hull (price history, brokers) and the asking range for the design
//!   - corroboration: matches in our research rosters (Bermuda 40 roster, club/association links, archives)
//!   - honesty: "broker-claimed" vs "curator-verified", and "no record on file" where we have nothing
//! Owner names are never shown (they are never stored).

use anyhow::Result;
use sqlx::PgConnection;
use sqlx::Row;
use std::collections::BTreeMap;

use crate::esc;

#[derive(Clone)]
struct Fact {
    text: String,
    num: Option<f64>,
    status: String,
    url: Option<String>,
    note: Option<String>,
    /// from her AIS set: a beam or draft typed in, to the whole metre
    ais: bool,
}

/// Best current value per attribute: accepted beats proposed; rejected and retired values are ignored
async fn facts(conn: &mut PgConnection, entity: &str) -> Result<BTreeMap<String, Fact>> {
    let rows = sqlx::query(
        "SELECT c.attribute, c.value_text, c.value_num::float8, c.status, s.url, c.note, c.asserted_by LIKE 'ais:%'
           FROM core.claim c LEFT JOIN bronze.source s ON s.source_id = c.source_id
          WHERE c.entity_id = $1::uuid AND c.recorded_to IS NULL AND c.status IN ('accepted','proposed','disputed')
          ORDER BY c.attribute, (c.attribute IN ('beam_ft','draft_max_ft') AND c.asserted_by LIKE 'ais:%'), (c.status = 'accepted') DESC, c.recorded_from DESC",
    )
    .bind(entity)
    .fetch_all(&mut *conn)
    .await?;
    let mut out = BTreeMap::new();
    for r in rows {
        let attr: String = r.get(0);
        out.entry(attr).or_insert(Fact {
            text: r.get::<Option<String>, _>(1).unwrap_or_default(),
            num: r.get(2),
            status: r.get(3),
            url: r.get(4),
            note: r.get(5),
            ais: r.get(6),
        });
    }
    Ok(out)
}

/// Entities linked from/to `entity` by `rel` (not rejected): (entity_id, label, status)
pub(crate) async fn linked(conn: &mut PgConnection, entity: &str, rel: &str, outgoing: bool) -> Result<Vec<(String, String, String)>> {
    let sql = if outgoing {
        "SELECT r.to_entity::text, e.label, r.status FROM core.relationship r JOIN core.entity e ON e.entity_id = r.to_entity
          WHERE r.from_entity = $1::uuid AND r.rel_type = $2 AND r.recorded_to IS NULL AND r.status <> 'rejected' ORDER BY e.label"
    } else {
        "SELECT r.from_entity::text, e.label, r.status FROM core.relationship r JOIN core.entity e ON e.entity_id = r.from_entity
          WHERE r.to_entity = $1::uuid AND r.rel_type = $2 AND r.recorded_to IS NULL AND r.status <> 'rejected' ORDER BY e.label"
    };
    let rows = sqlx::query(sql).bind(entity).bind(rel).fetch_all(&mut *conn).await?;
    let mut out: Vec<(String, String, String)> = rows.iter().map(|r| (r.get(0), r.get(1), r.get(2))).collect();
    out.sort_by(|a, b| crate::order::natural_cmp(&a.1, &b.1));   // A to Z, numbers by value (BJ Dec 9)
    Ok(out)
}

pub(crate) fn badge(status: &str) -> &'static str {
    match status {
        "accepted" => r#"<span class="v ok">curator-verified</span>"#,
        "disputed" => r#"<span class="v no">disputed</span>"#,
        _ => r#"<span class="v">broker-claimed</span>"#,
    }
}

fn src(f: &Fact) -> String {
    match &f.url {
        Some(u) => format!(r#" <a href="{}" target="_blank" rel="noopener">source</a>"#, esc(u)),
        None => String::new(),
    }
}

/// "Why two lengths?": a click-to-open note wherever the broker's LOA and the Coast Guard's registered length appear (BJ, Nov 30)
pub fn length_note() -> &'static str {
    r#"<details class="lennote" style="display:inline-block;margin-left:6px"><summary style="cursor:pointer;color:var(--accent);font-size:13px">Why two lengths?</summary>
<div style="max-width:620px;font-size:14px;line-height:1.45;margin:6px 0;padding:8px 10px;border-left:3px solid var(--brass);background:var(--panel)">
<b>USCG documentation and length.</b> A broker lists the <b>length overall (LOA)</b>: tip of the bow to the end of the stern. The Coast
Guard's <b>registered length</b> is a different measurement, made for documentation. To be documented, a boat must measure at least
<b>5 net tons</b>, and net tonnage is not weight: it is a calculation of the hull's enclosed volume from its length, breadth and depth.
The length used for it is taken along the hull itself and leaves out the long overhangs of a classic bow and stern, so for those boats
it falls between the <b>waterline length (LWL)</b> and the LOA. A Hinckley Bermuda 40, about 40 ft 9 in overall, is registered at about
33 ft. Small daysailers often measure under 5 net tons and are not federally documented, so they are not in the registry at all.</div></details>"#
}

const SPECS: [(&str, &str, &str); 10] = [
    ("year_built", "Year built", ""),
    ("loa_ft", "Length overall", "ft"),
    ("lwl_ft", "Waterline length", "ft"),
    ("beam_ft", "Beam", "ft"),
    ("draft_max_ft", "Draft", "ft"),
    ("draft_min_ft", "Draft, board up or shoal", "ft"),
    ("displacement_lb", "Displacement", "lb"),
    ("ballast_lb", "Ballast", "lb"),
    ("sail_area_sqft", "Sail area", "sq ft"),
    ("hull_material", "Hull material", ""),
];

/// The published sailing figures (migration 83, BJ Dec 2): imported when a source gives them. (attribute, title, unit, decimals)
pub(crate) const SAIL_FIGURES: [(&str, &str, &str, usize); 7] = [
    ("sail_area_displacement", "Sail area ÷ displacement", "", 1),
    ("ballast_displacement", "Ballast ÷ displacement", "%", 1),
    ("displacement_length", "Displacement ÷ length", "", 0),
    ("comfort_ratio", "Comfort ratio", "", 1),
    ("capsize_screening", "Capsize screening formula", "", 2),
    ("hull_speed_kn", "Hull speed", " kn", 2),
    ("pounds_per_inch", "Pounds per inch immersion", " lb", 0),
];
/// Ted Brewer's comfort ratio: displacement (lb) ÷ (0.65 × (0.7 LWL + 0.3 LOA) × beam^1.33). BJ Dec 30 2026: shown as "Sea kindliness",
/// the old-school word, with Brewer's name and the figures it came from in small print.
pub(crate) fn sea_kindliness(disp_lb: f64, lwl: f64, loa: f64, beam: f64) -> Option<f64> {
    (disp_lb > 0.0 && lwl > 0.0 && loa > 0.0 && beam > 0.0).then(|| disp_lb / (0.65 * (0.7 * lwl + 0.3 * loa) * beam.powf(4.0 / 3.0)))
}
pub(crate) fn sea_kindliness_words(cr: f64) -> &'static str {
    if cr >= 40.0 { "heavy bluewater: a very easy motion" } else if cr >= 30.0 { "a serious offshore boat: an easy motion" }
    else if cr >= 20.0 { "a coastal cruiser's motion" } else { "lively: a racer's or daysailer's quick motion" }
}
pub(crate) const SEA_KINDLINESS_SCALE: &str = "under 20 lively, 20-30 coastal cruiser, 30-40 serious offshore, over 40 heavy bluewater";

pub(crate) fn sail_figure(v: f64, unit: &str, dec: usize) -> String {
    let t = format!("{v:.dec$}");
    format!("{}{unit}", if dec == 0 { thousands(&t) } else { t })
}

pub async fn render(conn: &mut PgConnection, hull: &str) -> Result<String> {
    let label: String = sqlx::query("SELECT label FROM core.entity WHERE entity_id = $1::uuid AND entity_type = 'hull'")
        .bind(hull).fetch_one(&mut *conn).await?.get(0);
    let mut f = facts(conn, hull).await?;
    let name = f.get("name").map(|x| x.text.clone()).unwrap_or_else(|| "(name not on file)".into());

    // lineage
    let designs = linked(conn, hull, "instance_of_design", true).await?;
    let builders = linked(conn, hull, "hull_built_by", true).await?;
    let mut designers = Vec::new();
    for (d, _, _) in &designs {
        designers.extend(linked(conn, d, "designed", false).await?);
    }
    let design_label = designs.first().map(|d| d.1.clone()).unwrap_or_else(|| "design not on file".into());

    let mut h = format!(
        r#"<article class="report"><p class="kicker">Nala Hull Dossier · Pedigree Report</p><h1>{}</h1>
        <p class="sub">{} · {}</p>@@METER@@@@KPIS@@@@BANNER@@<!--buy-->"#,
        esc(&name), designs.first().map(|d| format!(r#"<a href="/class/{}">{}</a>"#, d.0, esc(&d.1))).unwrap_or_else(|| esc(&design_label)),
        f.get("year_built").map(|y| y.text.clone()).unwrap_or_else(|| "year not on file".into()));

    // 0. images: approved sister-ship images of the model, then the designers' work (migration 26)
    let design_ids: Vec<String> = designs.iter().map(|d| d.0.clone()).collect();
    let designer_ids: Vec<String> = designers.iter().map(|d| d.0.clone()).collect();
    let have_images: bool = sqlx::query_scalar("SELECT to_regclass('bronze.image') IS NOT NULL").fetch_one(&mut *conn).await?;
    let mut filled: Vec<(&str, bool)> = Vec::new();
    if have_images {
        let imgs = crate::images::for_report(conn, &design_ids, &designer_ids, esc).await?;
        filled.push(("Images", imgs.contains("<img")));
        h += &imgs;
    }
    filled.push(("Lineage", !designers.is_empty() || !builders.is_empty()));

    // 1. lineage
    h += "<h2>Lineage</h2><table>";
    let people = |v: &Vec<(String, String, String)>| -> String {
        if v.is_empty() { "<em>no record on file</em>".to_string() }
        else { v.iter().map(|(_, l, s)| format!("{} {}", esc(l), badge(s))).collect::<Vec<_>>().join("<br>") }
    };
    h += &format!("<tr><th>Designer</th><td>{}</td></tr>", people(&designers));
    // hull molded at one yard, decks and interior finished at another (BJ Dec 2: "arcane, but we might run into it")
    let finishers = linked(conn, hull, "hull_completed_by", true).await?;
    if finishers.is_empty() {
        h += &format!("<tr><th>Builder</th><td>{}</td></tr>", people(&builders));
    } else {
        h += &format!(r#"<tr><th>Hull molded by</th><td>{}</td></tr><tr><th>Finished by</th><td>{} <small class="muted">deck, interior and fit-out</small></td></tr>"#,
            people(&builders), people(&finishers));
    }
    for (pid, plabel, _) in designers.iter().chain(builders.iter()) {
        let aliases: Vec<String> = sqlx::query_scalar(
            "SELECT alias::text FROM ref.name_alias WHERE $1 = ANY (canonical) AND alias::text <> $1 AND status = 'confirmed' ORDER BY 1")
            .bind(plabel).fetch_all(&mut *conn).await?;
        let other: Vec<String> = sqlx::query_scalar(
            "SELECT DISTINCT e.label FROM core.relationship r JOIN core.entity e ON e.entity_id = r.to_entity
              WHERE r.from_entity = $1::uuid AND r.rel_type = 'designed' AND r.status <> 'rejected' AND r.recorded_to IS NULL ORDER BY 1")
            .bind(pid).fetch_all(&mut *conn).await?;
        let mut other = other;
        crate::order::sort_by_name(&mut other, |s| s.as_str());
        let mut line = String::new();
        if !aliases.is_empty() { line += &format!("also written as: {}. ", esc(&aliases.join("; "))); }
        if other.len() > 1 { line += &format!("Designs on file: {}.", esc(&other.join(", "))); }
        if !line.is_empty() { h += &format!("<tr><th>{}</th><td class=\"muted\">{line}</td></tr>", esc(plabel)); }
    }
    // the builder today and where its molds went (Builders directory, accepted facts only)
    if let Some((d, _, _)) = designs.first() {
        let names: Vec<String> = builders.iter().map(|b| b.1.clone()).collect();
        h += &crate::directory::class_rows(conn, d, &names).await?;
    }
    h += "</table>";

    // 2. specifications
    h += "<h2>Specifications</h2><table>";
    // the class's published figures (data/curation/design_specs.csv): shown, marked, when she has no record of her own (BJ Dec 2:
    // beam and draft are what marinas ask)
    let class_spec: std::collections::HashMap<String, (Option<f64>, String, String)> = match designs.first() {
        Some((d, _, _)) => sqlx::query_as::<_, (String, Option<f64>, String, String)>("SELECT attribute, value_num::float8, value_text, coalesce(locator, '')
              FROM core.claim WHERE entity_id = $1::uuid AND status = 'accepted' AND recorded_to IS NULL")
            .bind(d).fetch_all(&mut *conn).await?.into_iter().map(|(a, n, t, l)| (a, (n, t, l))).collect(),
        None => Default::default(),
    };
    // AIS beam and draft are whole metres: the class figure is better, and without one they are marked (BJ Dec 2)
    for a in ["beam_ft", "draft_max_ft"] {
        if f.get(a).is_some_and(|x| x.ais) {
            if class_spec.contains_key(a) { f.remove(a); }
            else if let Some(x) = f.get_mut(a) { x.note = Some("from her AIS set, rounded to whole metres".into()); }
        }
    }
    let mut from_class = 0;
    for (attr, title, unit) in SPECS {
        // BJ Dec 13: no board-up draft on her own record = her deepest. Always over-estimate the water she needs; the class's
        // board-up figure is only mentioned, because she may be the deep-keel version.
        if attr == "draft_min_ft" && !f.contains_key(attr) {
            let deepest = f.get("draft_max_ft").and_then(|x| x.num).or_else(|| class_spec.get("draft_max_ft").and_then(|x| x.0));
            let power = class_spec.get("vessel_type").map(|v| v.1 == "power").unwrap_or(false);
            if let Some(d) = deepest.filter(|_| !power) {
                let class_up = class_spec.get(attr).and_then(|x| x.0).filter(|u| *u < d)
                    .map(|u| format!("; her class lists {}", crate::checks::ft_in(u, false))).unwrap_or_default();
                h += &format!(r#"<tr><th>{title}</th><td>{} <small class="muted">no board-up draft on file for her{class_up}: plan on her deepest</small></td></tr>"#,
                    crate::checks::ft_in(d, false));
                continue;
            }
            if !class_spec.contains_key(attr) { continue; }
        }
        // a power boat has no ballast or sail plan
        if matches!(attr, "ballast_lb" | "sail_area_sqft") && !f.contains_key(attr)
            && class_spec.get("vessel_type").map(|v| v.1 == "power").unwrap_or(false) { continue; }
        if !f.contains_key(attr) {
            if let Some((n, t, l)) = class_spec.get(attr) {
                let shown = match (unit, n) { ("ft", Some(v)) => crate::checks::ft_in(*v, false), (_, Some(v)) => format!("{} {unit}", thousands(&format!("{:.0}", v.round()))), _ => esc(t) };
                let host = l.split('/').nth(2).unwrap_or(l).trim_start_matches("www.");
                h += &format!(r#"<tr><th>{title}</th><td>{shown} <small class="muted">class figure{}</small></td></tr>"#,
                    if l.is_empty() { String::new() }
                    else if l.starts_with("http") { format!(r#", <a href="{}" target="_blank" rel="noopener">{}</a>"#, esc(l), esc(host)) }
                    else { format!(": {}", esc(l)) });   // computed from our own records (infra/envs/live/class_figures.sh)
                from_class += 1;
                continue;
            }
        }
        match f.get(attr) {
            Some(x) => {
                let approx = x.note.as_deref().map(|n| n.starts_with("ambiguous")).unwrap_or(false);
                let shown = match (unit, x.num) {
                    // feet as feet and inches; "~" when the page gave a bare decimal (BJ Nov 26)
                    ("ft", Some(v)) => crate::checks::ft_in(v, approx),
                    _ => format!("{} {unit}", esc(&x.text)),
                };
                let warn = if approx {
                    format!(r#"<br><small class="muted">page gave '{}' with no unit: read as decimal feet, rounded to the inch</small>"#, esc(&x.text))
                } else {
                    x.note.as_ref().map(|n| format!(r#"<br><small class="warn">{}</small>"#, esc(n))).unwrap_or_default()
                };
                h += &format!("<tr><th>{title}</th><td>{shown} {}{}{warn}</td></tr>", badge(&x.status), src(x));
            }
            None => h += &format!(r#"<tr><th>{title}</th><td class="muted">no record on file</td></tr>"#),
        }
        if attr == "loa_ft" {
            // the Coast Guard's registered length, from the latest registry file, next to the broker's LOA
            if let Some(on) = f.get("official_number") {
                let reg: Option<f64> = sqlx::query_scalar("SELECT length_ft::float8 FROM bronze.uscg_vessel WHERE official_number = $1
                        AND length_ft > 0 ORDER BY snapshot DESC LIMIT 1").bind(&on.text).fetch_optional(&mut *conn).await?.flatten();
                if let Some(l) = reg {
                    h += &format!(r#"<tr><th>Registered length</th><td>{} <small class="muted">U.S. Coast Guard documentation</small> {}</td></tr>"#,
                        crate::checks::ft_in(l, false), length_note());
                }
            }
        }
    }
    h += "</table>";
    if from_class > 0 { h += r#"<p class="muted"><small>A class figure is the published figure for every boat of her class; hers may differ after a refit.</small></p>"#; }
    filled.push(("Specifications", SPECS.iter().filter(|(a, _, _)| f.contains_key(*a)).count() + from_class >= 5));

    // 2a. published sailing figures (migration 83): hers, else her class's; only those on file
    let mut rows = String::new();
    for (attr, title, unit, dec) in SAIL_FIGURES {
        if let Some((x, v)) = f.get(attr).and_then(|x| x.num.map(|v| (x, v))) {
            rows += &format!("<tr><th>{title}</th><td>{} {}{}</td></tr>", sail_figure(v, unit, dec), badge(&x.status), src(x));
        } else if let Some((Some(v), _, l)) = class_spec.get(attr) {
            rows += &format!(r#"<tr><th>{title}</th><td>{} <small class="muted">class figure{}</small></td></tr>"#, sail_figure(*v, unit, dec),
                if l.starts_with("http") { format!(r#", <a href="{}" target="_blank" rel="noopener">{}</a>"#, esc(l), esc(l.split('/').nth(2).unwrap_or(l).trim_start_matches("www."))) }
                else if l.is_empty() { String::new() } else { format!(": {}", esc(l)) });
        }
    }
    if !rows.is_empty() { h += &format!("<h2>Sailing figures, as published</h2><table>{rows}</table>"); }

    // 2b. status (N2) and registry
    h += &status(conn, hull, &f, &mut filled).await?;

    // 2c. engines and their hours (migration 43; BJ: hours are a big factor in a power boat's value)
    h += &engines(conn, hull, f.contains_key("rig")).await?;   // a sailboat's single engine is its auxiliary
    h += &hours_flags(conn, hull).await?;
    // 2d. systems and block upgrades (migration 67, "the B-52 idea")
    h += &systems(conn, hull, f.get("year_built").map(|y| y.text.clone()), &mut filled).await?;

    // 3. computed
    // her own figure, else the class figure (BJ Dec 2: the same for the whole class; curated exceptions are rare)
    {
    let class_used = std::cell::Cell::new(false);
    let n = |a: &str| f.get(a).and_then(|x| x.num).or_else(|| { let v = class_spec.get(a).and_then(|c| c.0); if v.is_some() { class_used.set(true) } v });
    h += "<h2>Computed from these facts</h2><table>";
    match (n("ballast_lb"), n("displacement_lb")) {
        (Some(b), Some(d)) if d > 0.0 => h += &format!(
            "<tr><th>Ballast ratio</th><td>{:.0}% <small class=\"muted\">ballast ÷ displacement; higher = stiffer in a breeze</small></td></tr>", 100.0 * b / d),
        _ => h += r#"<tr><th>Ballast ratio</th><td class="muted">needs ballast and displacement</td></tr>"#,
    }
    match (n("loa_ft"), n("beam_ft")) {
        (Some(l), Some(b)) if b > 0.0 => h += &format!(
            "<tr><th>Length ÷ beam</th><td>{:.2} <small class=\"muted\">higher = narrower, classic proportions</small></td></tr>", l / b),
        _ => h += r#"<tr><th>Length ÷ beam</th><td class="muted">needs LOA and beam</td></tr>"#,
    }
    match (n("lwl_ft"), n("displacement_lb"), n("sail_area_sqft"), n("loa_ft"), n("beam_ft")) {
        (Some(lwl), disp, sa, loa, beam) if lwl > 0.0 => {
            h += &format!(r#"<tr><th>Hull speed</th><td>{:.1} kn <small class="muted">1.34 × √waterline: her practical top speed under sail or power</small></td></tr>"#, 1.34 * lwl.sqrt());
            if let Some(d) = disp.filter(|d| *d > 0.0) {
                let dl = (d / 2240.0) / (0.01 * lwl).powi(3);
                h += &format!(r#"<tr><th>Displacement ÷ length</th><td>{dl:.0} <small class="muted">{}</small></td></tr>"#,
                    if dl >= 300.0 { "heavy displacement: a steady, sea-kindly motion" } else if dl >= 200.0 { "moderate displacement" } else { "light displacement: quick, livelier motion" });
                if let Some(a) = sa.filter(|a| *a > 0.0) {
                    let sad = a / (d / 64.0).powf(2.0 / 3.0);
                    h += &format!(r#"<tr><th>Sail area ÷ displacement</th><td>{sad:.1} <small class="muted">{}</small></td></tr>"#,
                        if sad >= 18.0 { "powerful: lively in light air" } else if sad >= 15.0 { "moderate sail plan" } else { "modest sail plan: wants a breeze" });
                }
                if let (Some(l), Some(b)) = (loa, beam.filter(|b| *b > 0.0)) {
                    if let Some(cr) = sea_kindliness(d, lwl, l, b) {
                        h += &format!(r#"<tr><th>Sea kindliness</th><td>{cr:.1}: {} <small class="muted">Ted Brewer's comfort ratio ({SEA_KINDLINESS_SCALE})</small></td></tr>"#, sea_kindliness_words(cr));
                    }
                }
            }
        }
        _ => h += r#"<tr><th>Hull speed, D/L, SA/D, sea kindliness</th><td class="muted">need waterline length, displacement and sail area: not on file for her or her class yet</td></tr>"#,
    }
    h += "</table>";
    if class_used.get() { h += r#"<p class="muted"><small>Worked out from her class's published figures where she has no record of her own.</small></p>"#; }
    }

    // 4. sister ships
    if let Some((design_id, _, _)) = designs.first() {
        let sisters = linked(conn, design_id, "instance_of_design", false).await?;
        filled.push(("Sister ships", sisters.len() > 1));
        h += &production(conn, design_id, f.get("year_built").and_then(|y| y.num)).await?;
        h += &format!("<h2>Sister ships on file ({})</h2>", sisters.len().saturating_sub(1));
        if sisters.len() > 1 {
            h += "<table><tr><th>Boat</th><th>Year</th><th>LOA</th><th>Draft</th><th>Ballast</th><th>Asking</th></tr>";
            for (sid, slabel, _) in &sisters {
                let sf = facts(conn, sid).await?;
                let ask = asking(conn, sid).await?;
                let me = if sid == hull { " class=\"me\"" } else { "" };
                let g = |a: &str| sf.get(a).map(|x| match (a.ends_with("_ft"), x.num) {
                    (true, Some(v)) => crate::checks::ft_in(v, x.note.as_deref().map(|n| n.starts_with("ambiguous")).unwrap_or(false)),
                    (false, Some(v)) if a.ends_with("_lb") => thousands(&format!("{:.0}", v)),
                    _ => esc(&x.text),
                }).unwrap_or_else(|| match class_spec.get(a).filter(|_| slabel.contains(design_label.as_str())) {   // the class figure, in grey, on boats of her class
                    Some((Some(v), _, _)) if a.ends_with("_ft") => format!(r#"<span class="muted">{}</span>"#, crate::checks::ft_in(*v, false)),
                    Some((Some(v), _, _)) => format!(r#"<span class="muted">{}</span>"#, thousands(&format!("{:.0}", v))),
                    _ => "—".into(),
                });
                h += &format!("<tr{me}><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td></tr>",
                    esc(slabel), g("year_built"), g("loa_ft"), g("draft_max_ft"), g("ballast_lb"), esc(&ask.unwrap_or("—".into())));
            }
            h += "</table>";
            if !class_spec.is_empty() { h += r#"<p class="muted"><small>Grey = the class figure, where that boat has no record of her own.</small></p>"#; }
        } else {
            h += r#"<p class="muted">No other hull of this design on file yet.</p>"#;
        }
    }

    // 5. market
    h += "<h2>On the market</h2><table><tr><th>Listing</th><th>Broker</th><th>Asking</th><th>Location</th></tr>";
    let listings = linked(conn, hull, "listing_of", false).await?;
    for (lid, llabel, _) in &listings {
        let lf = facts(conn, lid).await?;
        let broker = linked(conn, lid, "listed_by", true).await?.first().map(|b| b.1.clone()).unwrap_or("—".into());
        let ask = asking(conn, lid).await?.unwrap_or("—".into());
        let link = lf.get("listing_url").map(|u| format!(r#" <a href="{}" target="_blank" rel="noopener">page</a>"#, esc(&u.text))).unwrap_or_default();
        h += &format!("<tr><td>{}{link}</td><td>{}</td><td>{}</td><td>{}</td></tr>", esc(llabel), esc(&broker), esc(&ask),
            esc(&lf.get("location").map(|x| x.text.clone()).unwrap_or("—".into())));
    }
    h += "</table>";
    h += &prices(conn, hull, designs.first().map(|d| d.0.as_str()), &mut filled).await?;
    h += &gear(conn, hull, &mut filled).await?;

    h += &accidents(conn, hull, &mut filled).await?;

    // 6. corroboration from our research rosters
    h += "<h2>Corroboration</h2>";
    let hits = rosters(&name, &design_label, &designers.iter().map(|d| d.1.clone()).collect::<Vec<_>>());
    filled.push(("Corroboration", !hits.is_empty()));
    if hits.is_empty() {
        h += r#"<p class="muted">No match in our research rosters yet.</p>"#;
    } else {
        h += "<ul>";
        for hit in hits { h += &format!("<li>{}</li>", esc(&hit)); }
        h += "</ul>";
    }

    // 7. what we don't have yet
    filled.push(("Hull number / HIN", f.contains_key("hull_no") || f.contains_key("hin")));
    let raced: bool = sqlx::query_scalar("SELECT to_regclass('gold.hull_race') IS NOT NULL").fetch_one(&mut *conn).await?
        && sqlx::query_scalar::<_, bool>("SELECT EXISTS (SELECT 1 FROM gold.hull_race WHERE hull_id = $1::uuid AND status = 'accepted')")
            .bind(hull).fetch_one(&mut *conn).await?;
    filled.push(("Races and regattas", raced));
    // articles about this very boat (editorial/reading.csv, "USCG <official number>"); links only
    if let Some(on) = f.get("official_number") {
        let read = crate::editorial::reading(&format!("USCG {}", on.text));
        if !read.is_empty() { h += &format!(r#"<h2>Further reading</h2><ul>{read}</ul><p class="muted"><small>Articles belong to their publishers; we link rather than copy.</small></p>"#); }
    }
    for later in ["Ownership turnover", "Refit and yard history"] { filled.push((later, false)); }
    let missing: Vec<&str> = filled.iter().filter(|(_, ok)| !ok).map(|(n, _)| *n).collect();
    h += &format!(r#"<h2>Not on file yet</h2><p class="muted">{} · previous names · survey. Nala shows these only when a source documents them.</p>"#,
        esc(&missing.join(" · ")));
    h = h.replacen("@@METER@@", &meter(conn, hull, &filled).await?, 1);
    let surv: Option<String> = sqlx::query_scalar("SELECT survival FROM gold.hull_survival WHERE hull_id = $1::uuid")
        .bind(hull).fetch_optional(&mut *conn).await?;
    let known = match surv.as_deref() { Some("Active" | "Dormant" | "Stored") => "Yes", Some("Lost") => "No", _ => "Not known" };
    let sisters = match designs.first() { Some(d) => linked(conn, &d.0, "instance_of_design", false).await?.len().saturating_sub(1), None => 0 };
    let loa = f.get("loa_ft").and_then(|x| x.num).or_else(|| class_spec.get("loa_ft").and_then(|c| c.0)).map(|v| crate::checks::ft_in(v, false)).unwrap_or("—".into());
    let ask = asking(conn, hull).await?.map(|a| a.trim_end_matches(" USD").to_string()).unwrap_or("—".into());
    let strip = kpis(&[
        ("Built", f.get("year_built").map(|y| esc(&y.text)).unwrap_or("—".into()), "year".into()),
        ("Length", loa, "overall".into()),
        ("Asking", ask, "latest listing".into()),
        ("Known survivor", known.into(), format!("{}", esc(SURVIVOR_SCOPE))),
        ("Sister ships", sisters.to_string(), "on file".into()),
    ]);
    h = h.replacen("@@KPIS@@", &strip, 1);
    let banner = crate::stock::class_banner(conn, &design_ids, hull, esc, true).await?;
    h = h.replacen("@@BANNER@@", &banner, 1);
    h += &format!(r#"<p class="foot">Report built from the Nala database. Facts marked broker-claimed are what a listing says and are not yet verified. Internal id: {}</p></article>"#, esc(&label));
    Ok(h)
}

/// Where our survival evidence comes from (BJ, Nov 27): every "survivor" figure carries this qualifier
pub(crate) const SURVIVOR_SCOPE: &str = "East Coast, Caribbean, North America";

/// Headline figures across the top of a dossier or class profile: (label, value, small print)
pub(crate) fn kpis(items: &[(&str, String, String)]) -> String {
    let mut h = String::from(r#"<div class="kpis">"#);
    for (k, v, sub) in items {
        h += &format!(r#"<div class="kpi"><div class="kk">{}</div><div class="kv">{}</div><div class="ks">{}</div></div>"#, esc(k), v, sub);
    }
    h + "</div>"
}

/// Hulls on file by decade as a bar chart (inline SVG); the highlighted decade is this hull's
pub(crate) fn decade_chart(by: &BTreeMap<String, i64>, mine: Option<&str>) -> String {
    let rows: Vec<(&String, &i64)> = by.iter().filter(|(d, _)| d.as_str() != "unknown").collect();
    if rows.is_empty() { return String::new(); }
    let max = rows.iter().map(|(_, n)| **n).max().unwrap_or(1).max(1) as f64;
    let (w, bh, gap, top) = (78.0, 150.0, 14.0, 22.0);
    let width = rows.len() as f64 * (w + gap) + gap;
    let mut s = format!(r#"<svg class="chart" viewBox="0 0 {width} {}" width="100%" style="max-width:{width}px" role="img" aria-label="Hulls on file by decade">"#, bh + top + 26.0);
    s += &format!(r#"<line x1="0" x2="{width}" y1="{}" y2="{}"/>"#, top + bh, top + bh);
    for (i, (d, n)) in rows.iter().enumerate() {
        let x = gap + i as f64 * (w + gap);
        let hgt = (**n as f64 / max * bh).max(2.0);
        let me = if Some(d.as_str()) == mine { " me" } else { "" };
        s += &format!(r#"<rect class="bar{me}" x="{x}" y="{}" width="{w}" height="{hgt}" rx="2"><title>{d}: {n} hulls</title></rect>"#, top + bh - hgt);
        s += &format!(r#"<text class="val" x="{}" y="{}" text-anchor="middle">{n}</text>"#, x + w / 2.0, top + bh - hgt - 6.0);
        s += &format!(r#"<text x="{}" y="{}" text-anchor="middle">{d}</text>"#, x + w / 2.0, top + bh + 18.0);
    }
    s + "</svg>"
}

/// N11 completeness meter: share of dossier sections with something on file, and how many sources stand behind it
async fn meter(conn: &mut PgConnection, hull: &str, filled: &[(&str, bool)]) -> Result<String> {
    let sources: i64 = sqlx::query_scalar(
        "SELECT count(DISTINCT c.source_id) FROM core.claim c
          WHERE c.recorded_to IS NULL AND c.status <> 'rejected' AND c.source_id IS NOT NULL
            AND (c.entity_id = $1::uuid OR c.entity_id IN (SELECT r.from_entity FROM core.relationship r
                  WHERE r.to_entity = $1::uuid AND r.rel_type = 'listing_of' AND r.recorded_to IS NULL AND r.status <> 'rejected'))")
        .bind(hull).fetch_one(&mut *conn).await?;
    // the database's own count (migration 34) is what buying is checked against, so the meter shows the same number
    let has_fn: bool = sqlx::query_scalar("SELECT to_regprocedure('gold.dossier_sections(uuid)') IS NOT NULL").fetch_one(&mut *conn).await?;
    let (done, total) = if has_fn {
        let (d, t): (i64, i64) = sqlx::query_as("SELECT count(*) FILTER (WHERE filled), count(*) FROM gold.dossier_sections($1::uuid)")
            .bind(hull).fetch_one(&mut *conn).await?;
        (d as usize, t as usize)
    } else { (filled.iter().filter(|(_, ok)| *ok).count(), filled.len()) };
    let pct = (100 * done).checked_div(total).unwrap_or(0);
    let names: Vec<(String, bool)> = if has_fn {
        sqlx::query_as("SELECT section, filled FROM gold.dossier_sections($1::uuid)").bind(hull).fetch_all(&mut *conn).await?
    } else { filled.iter().map(|(n, ok)| (n.to_string(), *ok)).collect() };
    let min: Option<f64> = sqlx::query_scalar("SELECT value::float8 FROM member.setting WHERE name = 'min_dossier_pct'")
        .fetch_optional(&mut *conn).await.ok().flatten();
    let why = meter_why(&names, min);
    Ok(format!(r#"<div class="meter"><div class="bar"><span style="width:{pct}%"></span></div>
        <p><b>{pct}% complete</b> · {done} of {total} sections · {sources} source{}</p>{why}</div>"#,
        if sources == 1 { "" } else { "s" }))
}

/// Sections no boat has yet, because we have not started collecting them for any boat: in gold.dossier_sections (migration 67)
/// both are fixed at false. Keep this list in step with that function.
const NOT_COLLECTED_YET: &[&str] = &["Races and regattas", "Ownership turnover"];

/// Under the meter, folded: what the % counts, which sections this boat has, and the buying floor (SKIMMER sample, Jan 1 2027:
/// a buyer seeing "66%" should not wonder if he is paying for an unfinished report)
pub(crate) fn meter_why(sections: &[(String, bool)], min: Option<f64>) -> String {
    if sections.is_empty() { return String::new() }
    let has: Vec<&str> = sections.iter().filter(|(_, ok)| *ok).map(|(n, _)| n.as_str()).collect();
    let not: Vec<&str> = sections.iter().filter(|(n, ok)| !ok && !NOT_COLLECTED_YET.contains(&n.as_str())).map(|(n, _)| n.as_str()).collect();
    let later: Vec<&str> = sections.iter().filter(|(n, ok)| !ok && NOT_COLLECTED_YET.contains(&n.as_str())).map(|(n, _)| n.as_str()).collect();
    let total = sections.len();
    let best = (100 * (total - later.len())).checked_div(total).unwrap_or(100);
    let mut p = format!("A Hull Dossier has {total} sections. A section counts once a source documents it for this boat; nothing is filled in by guesswork.");
    if !has.is_empty() { p += &format!(" <b>On file for her:</b> {}.", crate::esc(&has.join(", "))); }
    if !not.is_empty() { p += &format!(" <b>Not found yet:</b> {}.", crate::esc(&not.join(", "))); }
    if !later.is_empty() {
        let words = ["", "One section", "Two sections", "Three sections", "Four sections"];
        let count = words.get(later.len()).map(|w| w.to_string()).unwrap_or_else(|| format!("{} sections", later.len()));
        let verb = if later.len() == 1 { "isn't" } else { "aren't" };
        p += &format!(" {count} ({}) {verb} collected for any boat yet, so today no dossier goes past {best}%.",
            crate::esc(&later.join(", ").to_lowercase()));
    }
    if let Some(m) = min { p += &format!(" A dossier under {m:.0}% is never sold."); }
    format!(r#"<details class="why"><summary>What the % means</summary><p class="muted"><small>{p}</small></p></details>"#)
}

/// N2 survival and registry status
async fn status(conn: &mut PgConnection, hull: &str, f: &BTreeMap<String, Fact>, filled: &mut Vec<(&str, bool)>) -> Result<String> {
    let row = sqlx::query("SELECT survival, last_seen::text, note FROM gold.hull_survival WHERE hull_id = $1::uuid")
        .bind(hull).fetch_optional(&mut *conn).await?;
    let mut h = "<h2>Status</h2><table>".to_string();
    match row {
        Some(r) => {
            let (surv, seen, note): (String, Option<String>, Option<String>) = (r.get(0), r.get(1), r.get(2));
            filled.push(("Survival status", surv != "Unknown"));
            let why = match surv.as_str() {
                "Active" => "evidence within the last 10 years",
                "Dormant" => "no evidence in 10 years; never counted as lost without a documented loss",
                "Stored" => "latest record is a storage record",
                "Lost" => "documented total loss",
                _ => "no dated evidence on file yet",
            };
            let known = matches!(surv.as_str(), "Active" | "Dormant" | "Stored");
            h += &format!(r#"<tr><th>Known survivor<br><small>{SURVIVOR_SCOPE}</small></th><td>{} · <b>{}</b> <small class="muted">{why}{}</small></td></tr>"#,
                if known { "Yes" } else if surv == "Lost" { "No" } else { "Not known" }, esc(&surv),
                note.or(seen.map(|d| format!("last record {d}"))).map(|n| format!(" · {}", esc(&n))).unwrap_or_default());
        }
        None => filled.push(("Survival status", false)),
    }
    let mut reg = false;
    for (attr, title) in [("uscg_status", "US Coast Guard"), ("registration", "Registry"), ("hailing_port", "Hailing port")] {
        if let Some(x) = f.get(attr) {
            reg = true;
            h += &format!("<tr><th>{title}</th><td>{} {}</td></tr>", esc(&x.text), badge(&x.status));
        }
    }
    filled.push(("Registry record", reg));
    // give-to-get reward 4 (migration 34): yes/no only, the owner is never named
    let has_fn: bool = sqlx::query_scalar("SELECT to_regprocedure('member.owner_verified_history(uuid)') IS NOT NULL").fetch_one(&mut *conn).await?;
    if has_fn && sqlx::query_scalar::<_, bool>("SELECT member.owner_verified_history($1::uuid)").bind(hull).fetch_one(&mut *conn).await? {
        h += r#"<tr><th>Owner-verified history</th><td><span class="v ok">owner-verified</span> <small class="muted">the owner's records for this boat are checked against invoices and shared here by their choice</small></td></tr>"#;
    }
    Ok(h + "</table>")
}

/// N1 production: hulls of this design on file, by decade, and where this one sits
/// The build year of each accepted hull of a class (None = not on file)
async fn hull_years(conn: &mut PgConnection, design: &str) -> Result<Vec<Option<i32>>> {
    Ok(sqlx::query_scalar("SELECT (SELECT c.value_num::int FROM core.claim c WHERE c.entity_id = r.from_entity AND c.attribute = 'year_built' AND c.status = 'accepted' AND c.recorded_to IS NULL LIMIT 1)
          FROM core.relationship r JOIN core.entity e ON e.entity_id = r.from_entity AND e.merged_into IS NULL
         WHERE r.to_entity = $1::uuid AND r.rel_type = 'instance_of_design' AND r.status = 'accepted' AND r.recorded_to IS NULL
           AND NOT EXISTS (SELECT 1 FROM core.claim a WHERE a.entity_id = r.from_entity AND a.attribute = 'admission_status' AND a.value_text = 'rejected'
                            AND a.status = 'accepted' AND a.recorded_to IS NULL)").bind(design).fetch_all(&mut *conn).await?)
}
pub(crate) async fn build_years(conn: &mut PgConnection, design: &str) -> Result<(Option<i32>, Option<i32>)> {
    let y = hull_years(conn, design).await?;
    Ok((y.iter().flatten().min().copied(), y.iter().flatten().max().copied()))
}

pub(crate) async fn production(conn: &mut PgConnection, design: &str, year: Option<f64>) -> Result<String> {
    // counted from the hulls themselves: gold.design_production leaves out the classes built 2000 on
    let years = hull_years(conn, design).await?;
    if years.is_empty() { return Ok(String::new()) }
    let n = years.len() as i64;
    let (first, last) = (years.iter().flatten().min().copied(), years.iter().flatten().max().copied());
    let mut by: BTreeMap<String, i64> = BTreeMap::new();
    for y in &years { *by.entry(y.map(|y| format!("{}s", y / 10 * 10)).unwrap_or("unknown".into())).or_default() += 1; }
    let mine = year.map(|y| format!("{}s", (y as i32) / 10 * 10));
    let unknown = by.get("unknown").map(|u| format!(" · {u} with no year on file")).unwrap_or_default();
    Ok(format!(r#"<p><b>Hulls on file by decade:</b> {n} hulls, {}–{}{unknown} <small class="muted">(hulls Nala holds records for, not the builder's total{})</small></p>{}"#,
        first.map(|y| y.to_string()).unwrap_or("?".into()), last.map(|y| y.to_string()).unwrap_or("?".into()),
        if mine.is_some() { "; this boat's decade in brass" } else { "" }, decade_chart(&by, mine.as_deref())))
}

/// N5 price history for this hull, and the design's trend by decade
async fn prices(conn: &mut PgConnection, hull: &str, design: Option<&str>, filled: &mut Vec<(&str, bool)>) -> Result<String> {
    let rows = sqlx::query("SELECT seen_on::text, amount::float8, currency, price_kind FROM gold.price_point WHERE hull_id = $1::uuid ORDER BY seen_on")
        .bind(hull).fetch_all(&mut *conn).await?;
    filled.push(("Price history", !rows.is_empty()));
    let mut h = "<h2>Price history</h2>".to_string();
    if rows.is_empty() {
        h += r#"<p class="muted">No price on file for this hull yet.</p>"#;
    } else {
        h += "<table><tr><th>Date</th><th>Price</th><th>Kind</th></tr>";
        for r in &rows {
            h += &format!("<tr><td>{}</td><td>{} {}</td><td>{}</td></tr>", r.get::<Option<String>, _>(0).map(|d| esc(&d)).unwrap_or_else(|| r#"<span class="muted">date not given</span>"#.into()), money(r.get(1)),   // BJ Jan 2 2027: an undated ask (Chris-Craft 38) crashed the page
                esc(&r.get::<String, _>(2)), esc(&r.get::<String, _>(3)));
        }
        h += "</table>";
    }
    if let Some(d) = design {
        let t = sqlx::query("SELECT decade, price_points, median_ask_nominal::float8, median_ask_today_usd::float8
                               FROM gold.design_price_trend WHERE design_id = $1::uuid AND decade IS NOT NULL ORDER BY decade")
            .bind(d).fetch_all(&mut *conn).await?;
        if !t.is_empty() {
            h += "<p><b>This design's asking prices by decade</b></p><table><tr><th>Decade</th><th>Prices</th><th>Median ask</th><th>In today's dollars</th></tr>";
            for r in &t {
                let today: Option<f64> = r.get(3);
                h += &format!("<tr><td>{}s</td><td>{}</td><td>{}</td><td>{}</td></tr>", r.get::<i32, _>(0), r.get::<i64, _>(1), money(r.get(2)),
                    today.map(money).unwrap_or_else(|| r#"<span class="muted">CPI not loaded yet</span>"#.into()));
            }
            h += "</table>";
        }
    }
    Ok(h)
}

/// N8 equipment named in listings, by category, each with the words it came from
async fn gear(conn: &mut PgConnection, hull: &str, filled: &mut Vec<(&str, bool)>) -> Result<String> {
    let rows = sqlx::query(
        "SELECT c.value->>'category', c.value->>'maker', c.value->>'mention', c.status, s.url, s.fetched_at::date::text
           FROM core.claim c LEFT JOIN bronze.source s ON s.source_id = c.source_id
          WHERE c.entity_id = $1::uuid AND c.attribute = 'gear' AND c.recorded_to IS NULL AND c.status <> 'rejected'
          ORDER BY 1, 2, s.fetched_at DESC")
        .bind(hull).fetch_all(&mut *conn).await?;
    filled.push(("Equipment", !rows.is_empty()));
    let mut h = "<h2>Equipment named in listings</h2>".to_string();
    if rows.is_empty() { return Ok(h + r#"<p class="muted">No equipment named in any listing on file.</p>"#); }
    h += "<table>";
    let mut seen = std::collections::BTreeSet::new();
    for r in &rows {
        let (cat, maker, mention, st): (String, String, String, String) = (r.get(0), r.get(1), r.get(2), r.get(3));
        if !seen.insert(maker.clone()) { continue; }
        let link = r.get::<Option<String>, _>(4).map(|u| format!(r#" <a href="{}" target="_blank" rel="noopener">source</a>"#, esc(&u))).unwrap_or_default();
        h += &format!(r#"<tr><th>{}</th><td><b>{}</b> {}{link}<br><small class="muted">{} · listing seen {}</small></td></tr>"#,
            esc(&cat), esc(&maker), badge(&st), esc(&mention), esc(&r.get::<Option<String>, _>(5).unwrap_or_default()));
    }
    Ok(h + "</table>")
}

pub(crate) fn money(v: f64) -> String {
    let whole = format!("{:.0}", v);
    let mut s = String::new();
    for (i, ch) in whole.chars().rev().enumerate() {
        if i > 0 && i % 3 == 0 { s.push(','); }
        s.push(ch);
    }
    format!("${}", s.chars().rev().collect::<String>())
}

/// "$189,384.50 USD" from the hull's or listing's current ask_price
async fn asking(conn: &mut PgConnection, entity: &str) -> Result<Option<String>> {
    // a hull has no price: use its listings
    let row = sqlx::query(
        "SELECT c.value ->> 'amount', c.value ->> 'currency' FROM core.claim c
          WHERE c.attribute = 'ask_price' AND c.recorded_to IS NULL AND c.status IN ('accepted','proposed')
            AND (c.entity_id = $1::uuid OR c.entity_id IN (SELECT r.from_entity FROM core.relationship r
                  WHERE r.to_entity = $1::uuid AND r.rel_type = 'listing_of' AND r.recorded_to IS NULL AND r.status <> 'rejected'))
          ORDER BY c.recorded_from DESC LIMIT 1")
        .bind(entity).fetch_optional(&mut *conn).await?;
    Ok(row.map(|r| {
        let amount: String = r.get(0);
        let cur: String = r.get(1);
        let whole = amount.split('.').next().unwrap_or(&amount);
        let mut s = String::new();
        for (i, ch) in whole.chars().rev().enumerate() {
            if i > 0 && i % 3 == 0 { s.push(','); }
            s.push(ch);
        }
        format!("${} {cur}", s.chars().rev().collect::<String>())
    }))
}

/// The research rosters, built into the program (Jan 2 2027: the live image never had data/rosters, so no boat matched on live).
/// Copies of data/rosters; the test below fails if they drift apart.
fn roster_file(f: &str) -> &'static str {
    match f {
        "bermuda_40_roster.csv" => include_str!("../rosters/bermuda_40_roster.csv"),
        "boat_org_links.csv" => include_str!("../rosters/boat_org_links.csv"),
        "archives.csv" => include_str!("../rosters/archives.csv"),
        "organizations.csv" => include_str!("../rosters/organizations.csv"),
        _ => "",
    }
}

/// Matches in data/rosters (boat name in the Bermuda 40 roster / org links; designer in archives and orgs)
fn rosters(name: &str, design: &str, designers: &[String]) -> Vec<String> {
    let mut out = Vec::new();
    let up = name.to_uppercase();
    let read = |f: &str| roster_file(f).to_string();
    let rows = |f: &str| -> Vec<Vec<String>> {
        let text = read(f);
        let mut rdr = csv::ReaderBuilder::new().from_reader(text.as_bytes());
        rdr.records().filter_map(|r| r.ok()).map(|r| r.iter().map(|s| s.to_string()).collect()).collect()
    };
    if !up.is_empty() && up != "(NAME NOT ON FILE)" {
        for r in rows("bermuda_40_roster.csv") {
            if r.get(1).map(|n| n.to_uppercase() == up).unwrap_or(false) {
                out.push(format!("Bermuda 40 roster: {} built {} {} (source: {})",
                    r[1], r.get(3).cloned().unwrap_or_default(), r.get(4).cloned().unwrap_or_default(), r.get(16).cloned().unwrap_or_default()));
            }
        }
        for r in rows("boat_org_links.csv") {
            let boats = r.first().map(|b| b.to_uppercase()).unwrap_or_default();
            if boats.split(|c: char| c == ',' || c == '(' || c == ')').any(|b| b.trim() == up) {
                out.push(format!("{}: {} ({})", r.get(2).cloned().unwrap_or_default(),
                    r.get(3).cloned().unwrap_or_default().replace('_', " "), r.get(4).cloned().unwrap_or_default()));
            }
        }
    }
    for d in designers {
        let key = d.to_lowercase();
        for r in rows("archives.csv") {
            if r.get(5).map(|h| h.to_lowercase().contains(&key)).unwrap_or(false) {
                out.push(format!("Archive: {} holds material on {} ({})", r[0], d, r.get(4).cloned().unwrap_or_default()));
            }
        }
    }
    if design.contains("Bermuda 40") {
        for r in rows("organizations.csv") {
            if r.first().map(|o| o.contains("Bermuda 40") || o.contains("Hinckley")).unwrap_or(false) {
                out.push(format!("Owners' association: {} ({})", r[0], r.get(3).cloned().unwrap_or_default()));
            }
        }
    }
    out
}

pub const REPORT_CSS: &str = r#"
body { background:var(--bg); } section, nav { background:transparent; } .report { max-width:1200px; margin:0 auto; }
.report h1 { font-size:52px; line-height:1.05; margin:6px 0 4px; } .report h1 a, .report .sub a { color:inherit; text-decoration:none; border-bottom:1px solid var(--brass); }
.kicker { text-transform:uppercase; letter-spacing:.22em; color:var(--brass-ink); font-size:12px; font-weight:600; margin:34px 0 0; }
.report .sub { color:var(--muted); margin-top:0; font-size:20px; font-family:var(--serif); font-style:italic; }
.report h2 { font-size:30px; margin-top:40px; border-bottom:1px solid var(--brass); padding-bottom:6px; }
.report th { width:34%; } .report table th { text-transform:none; letter-spacing:.02em; font-size:14px; color:var(--muted); border-bottom:0; font-weight:600; }
.report table tr:first-child th { border-bottom:1px solid var(--brass); }
.report table.note th { width:auto; } .report table.note td:last-child { min-width:14em; }
.v { font-size:11px; padding:1px 8px; border-radius:3px; background:var(--chip); margin-left:6px; letter-spacing:.06em; text-transform:uppercase; }
.v.ok { color:var(--ok); } .v.no { color:var(--no); } .muted { color:var(--muted); } .warn { color:var(--no); } tr.me td { font-weight:700; background:var(--chip); }
.meter { margin:14px 0 4px; } .meter .bar { height:6px; background:var(--line); overflow:hidden; max-width:520px; }
.meter .bar span { display:block; height:100%; background:var(--brass); } .meter p { margin:8px 0 0; font-size:14px; color:var(--muted); letter-spacing:.02em; }
.meter p b { color:var(--fg); }
.foot { margin-top:40px; padding-top:12px; border-top:1px solid var(--line); font-size:13px; color:var(--muted); }
"#;

/// The B-52 line (BJ Dec 2 2026), used wherever system blocks are shown
pub(crate) const B52: &str = "Like a B-52, a well-kept classic keeps flying: the airframe stays, the engines and avionics get refit in blocks. We date every block.";

/// Systems and block upgrades (migration 67): per system the latest dated block and the evidence behind it
async fn systems(conn: &mut PgConnection, hull: &str, built: Option<String>, filled: &mut Vec<(&str, bool)>) -> Result<String> {
    let has: bool = sqlx::query_scalar("SELECT to_regprocedure('gold.hull_system_evidence(uuid)') IS NOT NULL").fetch_one(&mut *conn).await?;
    if !has { return Ok(String::new()); }
    // a power boat (her class is vessel_type power, as in the Buyer's Guide) has no rig to date
    let power: bool = sqlx::query_scalar(
        "SELECT EXISTS (SELECT 1 FROM core.relationship r JOIN core.claim v ON v.entity_id = r.to_entity AND v.attribute = 'vessel_type'
                          AND v.value_text = 'power' AND v.status = 'accepted' AND v.recorded_to IS NULL
                         WHERE r.from_entity = $1::uuid AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected')")
        .bind(hull).fetch_one(&mut *conn).await?;
    let systems: Vec<(String, String)> = sqlx::query_as("SELECT system, label FROM ref.hull_system ORDER BY sort").fetch_all(&mut *conn).await?;
    let rows = sqlx::query(
        "SELECT system, year, basis, kind, detail, mention, status, url, to_char(seen_on, 'Mon YYYY'), first_sold FROM gold.hull_system_evidence($1::uuid)")
        .bind(hull).fetch_all(&mut *conn).await?;
    filled.push(("Systems", rows.iter().any(|r| r.get::<String, _>(3) != "original")));
    let airframe = built.map(|y| format!(" The airframe: her hull, built {}.", esc(&y))).unwrap_or_default();
    let mut h = format!(r#"<h2>Systems and refits</h2><p class="muted">{B52}{airframe} Each system shows the latest year a source dates it,
        and how we know.</p><table><tr><th>System</th><th>Last dated</th><th>How we know</th></tr>"#);
    for (sys, label) in &systems {
        let ev: Vec<_> = rows.iter().filter(|r| r.get::<String, _>(0) == *sys).collect();
        let Some(top) = ev.first() else {
            if sys == "rig" && power { continue; }   // a power boat has no rig to date
            h += &format!(r#"<tr><th>{}</th><td>—</td><td class="muted">Nothing dated on file.</td></tr>"#, esc(label));
            continue;
        };
        let (y, kind): (i32, String) = (top.get(1), top.get(3));
        let when = match kind.as_str() {
            "or_later" => format!("<b>{y}</b> or later"),
            "original" => format!("<b>{y}</b> <small class=\"muted\">may be as built</small>"),
            _ => format!("<b>{y}</b>"),
        };
        let mut how = Vec::new();
        for r in ev.iter().take(3) {
            let (yy, basis, detail, mention, st): (i32, String, Option<String>, Option<String>, String) = (r.get(1), r.get(2), r.get(4), r.get(5), r.get(6));
            let detail = boat_word(&detail.unwrap_or_default());
            let what = match basis.as_str() {
                "era" => format!("{} named in a listing: sold from {}", esc(&detail), r.get::<Option<i32>, _>(9).unwrap_or(yy)),
                "engine" => format!("Engine records: {} {yy}", esc(&detail)),
                _ => format!("The listing says {yy} ({})", esc(&detail)),
            };
            let link = r.get::<Option<String>, _>(7).map(|u| format!(r#" <a href="{}" target="_blank" rel="noopener">source</a>"#, esc(&u))).unwrap_or_default();
            let seen = r.get::<Option<String>, _>(8).map(|d| format!(" · seen {}", esc(&d))).unwrap_or_default();
            how.push(format!(r#"{what} {}{link}<br><small class="muted">{}{seen}</small>"#, badge(&st), esc(&mention.unwrap_or_default())));
        }
        if ev.len() > 3 { how.push(format!(r#"<small class="muted">and {} more</small>"#, ev.len() - 3)); }
        h += &format!("<tr><th>{}</th><td>{when}</td><td>{}</td></tr>", esc(label), how.join("<br>"));
    }
    h += "</table>";
    if rows.iter().any(|r| r.get::<String, _>(2) == "era") {
        h += r#"<p class="muted"><small>"Or later": the gear named was first sold that year, so it was fitted then or after. Listing claims stand until a surveyor or owner confirms them.</small></p>"#;
    }
    Ok(h)
}

/// Engine hours honesty check (migration 68, BJ Dec 2 2026): what the listings say about the hour meter, and readings that went down
async fn hours_flags(conn: &mut PgConnection, hull: &str) -> Result<String> {
    let has: bool = sqlx::query_scalar("SELECT to_regprocedure('gold.hull_hours_flags(uuid)') IS NOT NULL").fetch_one(&mut *conn).await?;
    if !has { return Ok(String::new()); }
    let rows = sqlx::query("SELECT kind, year, hours, mention, status, url, to_char(seen_on, 'Mon YYYY') FROM gold.hull_hours_flags($1::uuid)
                             ORDER BY kind = 'hours_down' DESC, seen_on DESC")
        .bind(hull).fetch_all(&mut *conn).await?;
    if rows.is_empty() { return Ok(String::new()); }
    let mut h = r#"<div class="buy"><p><b>Engine hours: read with care.</b> An hour meter is a boat's odometer, and like a car's it can be
        swapped, reset or stop counting. Here is what the listings say about hers:</p><ul>"#.to_string();
    let mut seen = std::collections::BTreeSet::new();
    for r in &rows {
        let (kind, year, hours, mention, st): (String, Option<i32>, Option<i32>, Option<String>, String) = (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4));
        if !seen.insert(kind.clone()) { continue; }
        let what = match kind.as_str() {
            "hours_down" => format!("<b>Hours went down</b> between listings: {}. Ask why (a new meter, or a different engine).", esc(&mention.clone().unwrap_or_default())),
            "no_meter" => "<b>No hour meter</b>: her engine's hours are not known.".to_string(),
            "meter_mismatch" => "<b>The hour meter is not the engine's own</b>: it was not replaced with the engine.".to_string(),
            "per_tach" => "<b>Hours as read on the tachometer</b>: ask when the meter was last replaced.".to_string(),
            "meter_replaced" => format!("<b>The hour meter or tachometer was replaced</b>{}: the hours shown count from then, not over the engine's life.",
                year.map(|y| format!(" in {y}")).unwrap_or_default()),
            "since_rebuild" => format!("<b>{} hours since a rebuild</b>: the engine's total hours are not given.", hours.map(|n| n.to_string()).unwrap_or_else(|| "Hours".into())),
            _ => continue,
        };
        let link = r.get::<Option<String>, _>(5).map(|u| format!(r#" <a href="{}" target="_blank" rel="noopener">source</a>"#, esc(&u))).unwrap_or_default();
        let quote = if kind == "hours_down" { String::new() } else {
            format!(r#"<br><small class="muted">{}{}</small>"#, esc(&mention.unwrap_or_default()),
                r.get::<Option<String>, _>(6).map(|d| format!(" · seen {}", esc(&d))).unwrap_or_default())
        };
        h += &format!("<li>{what} {}{link}{quote}</li>", badge(&st));
    }
    h += r#"</ul><p class="muted"><small>Older mechanical diesels often ran many thousands of hours before an overhaul; today's common-rail,
        electronically controlled engines are less forgiving. Have a surveyor check the engine whatever the meter says.</small></p></div>"#;
    Ok(h)
}

/// Engines fitted to the boat now: maker, model, power, fuel, year and the latest hours reading with its date
async fn engines(conn: &mut PgConnection, hull: &str, sail: bool) -> Result<String> {
    let rows = sqlx::query(
        "WITH e AS (
           SELECT r.from_entity id, x.label FROM core.relationship r JOIN core.entity x ON x.entity_id = r.from_entity AND x.merged_into IS NULL
            WHERE r.to_entity = $1::uuid AND r.rel_type = 'engine_of' AND r.recorded_to IS NULL AND r.status <> 'rejected'
              AND (r.valid_period IS NULL OR upper_inf(r.valid_period))),
         v AS (
           SELECT DISTINCT ON (c.entity_id, c.attribute) c.entity_id, c.attribute, c.value #>> '{}' AS val, c.status,
                  to_char(lower(c.valid_period), 'Mon YYYY') AS asof
             FROM core.claim c JOIN e ON e.id = c.entity_id
            WHERE c.recorded_to IS NULL AND c.status <> 'rejected'
            ORDER BY c.entity_id, c.attribute, (c.status = 'accepted') DESC, lower(c.valid_period) DESC NULLS LAST)
         SELECT e.label,
                max(val) FILTER (WHERE attribute = 'engine_position'), max(val) FILTER (WHERE attribute = 'engine_make'),
                max(val) FILTER (WHERE attribute = 'engine_model'), max(val) FILTER (WHERE attribute = 'engine_hp'),
                max(val) FILTER (WHERE attribute = 'engine_fuel'), max(val) FILTER (WHERE attribute = 'engine_year'),
                max(val) FILTER (WHERE attribute = 'engine_hours'), max(asof) FILTER (WHERE attribute = 'engine_hours'),
                bool_or(status <> 'accepted')
           FROM e LEFT JOIN v ON v.entity_id = e.id GROUP BY e.label ORDER BY e.label")
        .bind(hull).fetch_all(&mut *conn).await?;
    if rows.is_empty() { return Ok(String::new()); }
    let mut h = "<h2>Engines</h2><table><tr><th>Engine</th><th>Make and model</th><th>Power</th><th>Fuel</th><th>Year</th><th>Hours</th></tr>".to_string();
    let mut unverified = false;
    for r in &rows {
        let g = |i: usize| r.get::<Option<String>, _>(i).unwrap_or_default();
        let hours = match (g(7).as_str(), g(8)) {
            ("", _) => "—".to_string(),
            (n, d) => format!("<b>{}</b>{}", esc(&thousands(n)), if d.is_empty() { String::new() } else { format!(" <small class=\"muted\">as of {}</small>", esc(&d)) }),
        };
        unverified |= r.get::<Option<bool>, _>(9).unwrap_or(false);
        h += &format!("<tr><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{hours}</td></tr>",
            esc(&if sail && g(1) == "single" { "Auxiliary".to_string() } else { cap(&g(1)) }), esc(format!("{} {}", g(2), g(3)).trim()), if g(4).is_empty() { "—".into() } else { format!("{} hp", esc(&g(4))) },
            esc(&g(5)), esc(&g(6)));
    }
    h += "</table>";
    if unverified { h += r#"<p class="muted">Engine details are as broker listings state them, until verified.</p>"#; }
    Ok(h)
}
pub(crate) fn thousands(n: &str) -> String {
    let d: String = n.split('.').next().unwrap_or(n).to_string();
    d.as_bytes().rchunks(3).rev().map(|c| std::str::from_utf8(c).unwrap_or("")).collect::<Vec<_>>().join(",")
}
fn cap(s: &str) -> String { let mut c = s.chars(); c.next().map(|f| f.to_uppercase().collect::<String>() + c.as_str()).unwrap_or_default() }

/// Reported accidents from the USCG Boating Accident Report Database (migration 48), matched on the boat's
/// Coast Guard number or HIN. Only reportable accidents 2009-2023 are in it, so "none on record" is not "never happened".
async fn accidents(conn: &mut PgConnection, hull: &str, filled: &mut Vec<(&str, bool)>) -> Result<String> {
    let have: bool = sqlx::query_scalar("SELECT to_regclass('bronze.accident') IS NOT NULL").fetch_one(&mut *conn).await?;
    if !have { return Ok(String::new()); }
    let rows = sqlx::query("SELECT coalesce(to_char(accident_date, 'Mon YYYY'), year::text), coalesce(state, ''), coalesce(water, ''),
              coalesce(events, ''), coalesce(causes, ''), coalesce(damage, ''), vessel_lost,
              coalesce(to_char(total_damage, 'FM$999,999,990'), '')
         FROM gold.hull_accidents($1::uuid)").bind(hull).fetch_all(&mut *conn).await?;
    filled.push(("Reported accidents", !rows.is_empty()));
    let note = r#"<p class="muted"><small>Source: U.S. Coast Guard Boating Accident Report Database, public release 2009-2023 (obtained under FOIA by the
Data Liberation Project), matched on this boat's Coast Guard number or hull identification number. Only reportable accidents are in it
(injury, damage over $2,000, or loss), and some states withhold their records: no record here does not mean no accident. Have the surveyor look.</small></p>"#;
    if rows.is_empty() {
        return Ok(format!("<h2>Reported accidents</h2><p>None on record for this boat, 2009-2023.</p>{note}"));
    }
    let mut h = format!("<h2>Reported accidents ({})</h2><table><tr><th>When</th><th>Where</th><th>What happened</th><th>Damage reported</th></tr>", rows.len());
    for r in &rows {
        let (when, state, water, events, causes, damage, lost, dollars): (String, String, String, String, String, String, bool, String) =
            (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4), r.get(5), r.get(6), r.get(7));
        // USCG writes "None; not at fault" for a boat that did nothing wrong
        let causes = if causes.to_lowercase().starts_with("none") { "this boat not at fault".to_string() } else { causes };
        let place = [water.as_str(), state.as_str()].iter().filter(|s| !s.is_empty()).cloned().collect::<Vec<_>>().join(", ");
        let what = if causes.is_empty() { esc(&events) }
                   else { format!(r#"{} <small class="muted">({})</small>"#, esc(&events), esc(&causes)) };
        let mut dmg = if damage.is_empty() || damage.eq_ignore_ascii_case("none") { String::from("—") } else { esc(&damage) };
        if !dollars.is_empty() && dollars != "$0" {
            dmg += &format!(r#"<br><small class="muted">{} reported for the whole accident</small>"#, esc(&dollars));
        }
        h += &format!("<tr><td>{}</td><td>{}</td><td>{what}</td><td>{dmg}{}</td></tr>", esc(&when), esc(&place),
            if lost { " <b>(boat lost)</b>" } else { "" });
    }
    Ok(h + "</table>" + note)
}

/// Our own labels use boat words (BJ, Dec 14 2026): galley, head, berth, sole. "Ceiling" is a boat word (hull-side slats), never swapped.
/// Quoted listing text is left as the broker wrote it.
fn boat_word(w: &str) -> String {
    match w.to_lowercase().as_str() {
        "toilet" | "toilets" | "bathroom" | "bathrooms" | "restroom" => "head".into(),
        "kitchen" => "galley".into(),
        "bed" | "beds" | "bedroom" => "berth".into(),
        "floor" | "floors" | "cabin floor" => "cabin sole".into(),
        "stairs" | "staircase" => "companionway".into(),
        _ => w.to_string(),
    }
}

#[cfg(test)]
mod boat_word_tests {
    #[test]
    fn sea_kindliness_is_brewers_ratio() {
        let cr = super::sea_kindliness(27000.0, 34.5, 48.0, 12.9).unwrap();
        assert!((cr - 35.6).abs() < 0.1, "{cr}");
        assert_eq!(super::sea_kindliness_words(cr), "a serious offshore boat: an easy motion");
        assert_eq!(super::sea_kindliness_words(45.0), "heavy bluewater: a very easy motion");
        assert_eq!(super::sea_kindliness_words(18.0), "lively: a racer's or daysailer's quick motion");
        assert!(super::sea_kindliness(0.0, 34.5, 48.0, 12.9).is_none());
    }

    #[test]
    fn swaps() { assert_eq!(super::boat_word("toilet"), "head"); assert_eq!(super::boat_word("Kitchen"), "galley"); assert_eq!(super::boat_word("dodger"), "dodger"); }
}

#[cfg(test)]
mod meter_tests {
    #[test]
    fn the_percent_is_explained() {
        let s: Vec<(String, bool)> = [("Images", true), ("Lineage", true), ("Equipment", false), ("Races and regattas", false), ("Ownership turnover", false)]
            .iter().map(|(n, ok)| (n.to_string(), *ok)).collect();
        let w = super::meter_why(&s, Some(40.0));
        assert!(w.contains("5 sections") && w.contains("On file for her:</b> Images, Lineage.") && w.contains("Not found yet:</b> Equipment."), "{w}");
        assert!(w.contains("Two sections (races and regattas, ownership turnover) aren't collected") && w.contains("past 60%"), "{w}");
        assert!(w.contains("under 40% is never sold"));
    }
}

#[cfg(test)]
mod roster_tests {
    #[test]
    fn built_in_rosters_match_data_rosters() {
        for f in ["bermuda_40_roster.csv", "boat_org_links.csv", "archives.csv", "organizations.csv"] {
            let disk = std::fs::read_to_string(format!("{}/../../data/rosters/{f}", env!("CARGO_MANIFEST_DIR"))).expect(f);
            assert_eq!(super::roster_file(f), disk, "code/console/rosters/{f} differs from data/rosters/{f}: copy it over");
        }
    }
}
