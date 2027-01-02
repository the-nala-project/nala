//! Class Profile (Claude's file): one model, e.g. the Bermuda 40 (DOSSIER_SPEC v0.2; decision 67).
//! Free for registered users (no sign-in yet in the console). It links to each hull's dossier.
//! Sections: images, lineage, class specifications (what the hulls on file say, as medians with ranges and counts),
//! production by decade (N1), survival of the fleet (N2), asking prices by decade (N5), equipment seen across
//! the fleet (N8), and the hull list. Every figure counts only what Nala holds; nothing is guessed.

use anyhow::Result;
use sqlx::{PgConnection, Row};

use crate::esc;
use crate::report::{badge, linked, money, production};

/// hull attributes summarised across the fleet: (attribute, title, unit)
const CLASS_SPECS: [(&str, &str, &str); 7] = [
    ("loa_ft", "Length overall", "ft"),
    ("lwl_ft", "Waterline length", "ft"),
    ("beam_ft", "Beam", "ft"),
    ("draft_max_ft", "Draft", "ft"),
    ("displacement_lb", "Displacement", "lb"),
    ("ballast_lb", "Ballast", "lb"),
    ("sail_area_sqft", "Sail area", "sq ft"),
];

/// hulls of the design (not rejected, not merged, not marked "not admitted")
const HULLS: &str = "SELECT r.from_entity FROM core.relationship r JOIN core.entity e ON e.entity_id = r.from_entity AND e.merged_into IS NULL
     WHERE r.to_entity = $1::uuid AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
       AND NOT EXISTS (SELECT 1 FROM core.claim a WHERE a.entity_id = r.from_entity AND a.attribute = 'admission_status'
                        AND a.value_text = 'rejected' AND a.status = 'accepted' AND a.recorded_to IS NULL)";

/// A motor sailor's engines, tanks and speeds (migration 74), beside her sail figures; nothing for other kinds
async fn propulsion(conn: &mut PgConnection, design: &str) -> Result<String> {
    let kind: String = sqlx::query_scalar("SELECT gold.design_kind($1::uuid)").bind(design).fetch_one(&mut *conn).await?;
    if kind != "motorsailer" { return Ok(String::new()); }
    let facts: std::collections::HashMap<String, (String, String)> = sqlx::query_as::<_, (String, String, String)>(
        "SELECT c.attribute, c.value #>> '{}', coalesce(s.publisher, s.title, 'curator') FROM core.claim c LEFT JOIN bronze.source s ON s.source_id = c.source_id
          WHERE c.entity_id = $1::uuid AND c.status = 'accepted' AND c.recorded_to IS NULL
            AND c.attribute IN ('motorsailer_basis','rig','engine_count','engine_make','engine_model','engine_hp','engine_fuel','fuel_gal','water_gal','cruise_speed_kn','max_speed_kn','range_nm')")
        .bind(design).fetch_all(&mut *conn).await?.into_iter().map(|(a, v, s)| (a, (v, s))).collect();
    let mut h = String::from(r#"<h2>Sail and power</h2><p class="muted">A motor sailor is judged on both. The design's own figures, each with its source.</p><table>"#);
    for (attr, title, unit) in [("motorsailer_basis", "Why she is here", ""), ("rig", "Rig", ""), ("engine_count", "Engines", ""), ("engine_make", "Engine make", ""),
        ("engine_model", "Engine model", ""), ("engine_hp", "Power, each engine", " hp"), ("engine_fuel", "Fuel", ""), ("fuel_gal", "Fuel capacity", " gal"),
        ("water_gal", "Water capacity", " gal"), ("cruise_speed_kn", "Cruising speed", " kn"), ("max_speed_kn", "Top speed", " kn"), ("range_nm", "Range under power", " nm")] {
        h += &match facts.get(attr) {
            Some((v, s)) => format!(r#"<tr><th>{title}</th><td>{}{unit} <small class="muted">({})</small></td></tr>"#, esc(v), esc(s)),
            None => format!(r#"<tr><th>{title}</th><td class="muted">no record on file</td></tr>"#),
        };
    }
    h += "</table>";
    let (n, twins): (i64, i64) = sqlx::query_as(sqlx::AssertSqlSafe(format!("SELECT count(DISTINCT c.entity_id), count(DISTINCT c.entity_id) FILTER (WHERE c.value_num >= 2)
           FROM core.claim c WHERE c.attribute = 'engine_count' AND c.recorded_to IS NULL AND c.status IN ('accepted','proposed') AND c.entity_id IN ({HULLS})")))
        .bind(design).fetch_one(&mut *conn).await?;
    if n > 0 { h += &format!(r#"<p class="muted">Of {n} hull{} on file that say how many engines, {twins} {} two.</p>"#, if n == 1 { "" } else { "s" }, if twins == 1 { "has" } else { "have" }); }
    Ok(h)
}

pub async fn render(conn: &mut PgConnection, design: &str) -> Result<String> {
    let label: String = sqlx::query_scalar("SELECT label FROM core.entity WHERE entity_id = $1::uuid")
        .bind(design).fetch_one(&mut *conn).await?;
    let mut designers = linked(conn, design, "designed", false).await?;
    // a co-designer comes after the designer, and says so (BJ Dec 15 2026: Walt Schulz first on the Shannon 38)
    let co: Vec<String> = sqlx::query_scalar("SELECT from_entity::text FROM core.relationship WHERE to_entity = $1::uuid AND rel_type = 'designed'
          AND status = 'accepted' AND recorded_to IS NULL AND note LIKE 'co-designer%'").bind(design).fetch_all(&mut *conn).await?;
    designers.sort_by_key(|d| co.contains(&d.0));
    let mut filled: Vec<(&str, bool)> = Vec::new();

    // post-millennial classics (migration 69): say so, and link the classic class and its "(2000 on)" twin both ways
    let has_era: bool = sqlx::query_scalar("SELECT to_regprocedure('gold.is_modern(uuid)') IS NOT NULL").fetch_one(&mut *conn).await?;
    let modern = has_era && sqlx::query_scalar::<_, bool>("SELECT gold.is_modern($1::uuid)").bind(design).fetch_one(&mut *conn).await?;
    let base = label.trim_end_matches(" (2000 on)").to_string();
    let twin_label = if modern { base.clone() } else { format!("{base} (2000 on)") };
    // a modern class with no "(2000 on)" in its name (the M42) has no twin: it must not be linked to itself
    let twin: Option<i64> = if has_era && twin_label != label { sqlx::query_scalar(
        "SELECT count(r.*) FROM core.entity d JOIN core.relationship r ON r.to_entity = d.entity_id AND r.rel_type = 'instance_of_design'
           AND r.recorded_to IS NULL AND r.status <> 'rejected'
          WHERE d.entity_type = 'design' AND d.merged_into IS NULL AND d.label = $1 GROUP BY d.entity_id ORDER BY 1 DESC LIMIT 1")
        .bind(&twin_label).fetch_optional(&mut *conn).await? } else { None };
    let era_note = match (modern, twin) {
        (true, Some(n)) => format!(r#"<p class="muted"><b>{}.</b> {} The classic {} (built through 1999, {n} hulls on file) has <a href="/class/{}">its own Class Profile</a>.</p>"#,
            crate::public::POST_MILLENNIAL, crate::public::POST_MILLENNIAL_LEAD, esc(&base), crate::public::slug(&twin_label)),
        (true, None) => format!(r#"<p class="muted"><b>{}.</b> {}</p>"#, crate::public::POST_MILLENNIAL, crate::public::POST_MILLENNIAL_LEAD),
        (false, Some(n)) if n > 0 => format!(r#"<p class="muted">Built through 1999. The {} built from 2000 on ({n} hull{} on file) is one of our
            <a href="/class/{}">post-millennial classics that carry on the tradition</a>.</p>"#, esc(&base), if n == 1 { "" } else { "s" }, crate::public::slug(&twin_label)),
        _ => String::new(),
    };
    // the Seguin 52s are near one-offs: no one set of figures fits them (BJ Dec 13 2026)
    let era_note = if base == "Lyman-Morse Seguin 52" { format!(r#"{era_note}<p>Four were built: Southerly in 1990, Aoife in 1994, Whizzbang in 1999 and Nala in 2004.
        Each is close to a one-off on a shared hull form, so the length and beam belong to the boat, not the class. Identified by the curator as part of the Seguin series.</p>"#) } else { era_note };
    // the four 51s are known by both names (BJ Dec 13 2026)
    let era_note = if base == "Little Harbor 51" { format!(r#"{era_note}<p>Also known as the Ted Hood 51, or Hood Pilothouse 51.
        Four were built by Ted Hood Yacht Builders, hulls one to four, from 1995 to 1997.</p>"#) } else { era_note };
    let mut h = format!(r#"<article class="report"><p class="kicker">{}</p><h1>The {}</h1>{era_note}@@METER@@@@KPIS@@@@BANNER@@"#,
        if modern { "Nala Class Profile · Future classic" } else { "Nala Class Profile" }, esc(&label));

    // images of the class (sister-ship images) and the designer's work
    // BJ Dec 31 2026: no designer's-work strip on a class page ("the vintage stock photos everywhere just ruin it"); only the boat herself
    let banner = crate::stock::class_banner(conn, &[design.to_string()], design, esc, false).await?;
    filled.push(("Images", banner.contains("<img")));

    // lineage: designer, and builders as recorded on the hulls
    let builders: Vec<(String, i64)> = sqlx::query_as(sqlx::AssertSqlSafe(format!("SELECT e.label, count(*) FROM core.relationship b JOIN core.entity e ON e.entity_id = b.to_entity
          WHERE b.rel_type = 'hull_built_by' AND b.recorded_to IS NULL AND b.status <> 'rejected' AND b.from_entity IN ({HULLS})
          GROUP BY 1 ORDER BY 2 DESC")))
        .bind(design).fetch_all(&mut *conn).await?;
    // no hull says: the builder on file for the class itself
    let class_builders = if builders.is_empty() { linked(conn, design, "built_by", true).await? } else { Vec::new() };
    filled.push(("Lineage", !designers.is_empty() || !builders.is_empty() || !class_builders.is_empty()));
    h += "<h2>Lineage</h2><table>";
    h += &format!("<tr><th>Designer</th><td>{}</td></tr>", if designers.is_empty() { "<em>no record on file</em>".into() }
        else { designers.iter().map(|(id, l, s)| format!(r##"<a href="/designers#d-{id}">{}</a>{} {}"##, esc(l), if co.contains(id) { ", co-designer" } else { "" }, badge(s))).collect::<Vec<_>>().join("<br>") });
    let parents = linked(conn, design, "derived_from", true).await?;
    if !parents.is_empty() {
        h += &format!("<tr><th>Derived from</th><td>{}</td></tr>", parents.iter().map(|(_, l, s)| format!("{} {}", esc(l), badge(s))).collect::<Vec<_>>().join("<br>"));
    }
    h += &format!("<tr><th>Builder</th><td>{}</td></tr>", if builders.is_empty() && class_builders.is_empty() { "<em>no record on file</em>".into() }
        else if builders.is_empty() { class_builders.iter().map(|(_, l, s)| format!("{} {}", esc(l), badge(s))).collect::<Vec<_>>().join("<br>") }
        else { builders.iter().map(|(b, n)| format!("{} <small class=\"muted\">({n} hulls)</small>", esc(b))).collect::<Vec<_>>().join("<br>") });
    let builder_names: Vec<String> = builders.iter().map(|(b, _)| b.clone()).chain(class_builders.iter().map(|(_, l, _)| l.clone())).collect();
    h += &crate::directory::class_rows(conn, design, &builder_names).await?;
    h += "</table>";
    for (slug, title) in crate::editorial::guides_for(&label) {
        h += &format!(r#"<p class="muted">Guide: <a href="/guide/{slug}">{}</a></p>"#, esc(&title));
    }
    let note = crate::editorial::class_note(&label);
    if !note.is_empty() {
        h += &format!(r#"<h2>Curator's notes</h2>{note}<p class="muted"><small>From the curator's research notes; sources to follow.</small></p>"#);
    }
    let yards: Vec<String> = sqlx::query_scalar("SELECT p.label FROM core.relationship r JOIN core.entity p ON p.entity_id = r.to_entity
          WHERE r.from_entity = $1::uuid AND r.rel_type = 'built_by' AND r.status = 'accepted' AND r.recorded_to IS NULL ORDER BY 1")
        .bind(design).fetch_all(&mut *conn).await?;
    let mut read = crate::editorial::reading(&label);
    for y in yards {
        let b = crate::editorial::builder_bio(&y);
        if !b.is_empty() { h += &format!("<h2>About {}</h2>{b}", esc(&y)); }
        read += &crate::editorial::reading(&y);   // links that hold for every class of the yard
    }
    if !read.is_empty() {
        h += &format!(r#"<h2>Further reading</h2><ul>{read}</ul><p class="muted"><small>Articles belong to their publishers; we link rather than copy.</small></p>"#);
    }

    // class specifications from the hulls (median, range, how many hulls report it)
    h += r#"<h2>Specifications across the fleet</h2><p class="muted">What the hulls on file report: the middle value, the range, and how many hulls give it. Rigs, keels and model years vary.
The design's own published figure is shown beside it, with its source.</p><table>"#;
    let mut specs = 0;
    // the figures sea kindliness is worked out from: the design's own figure first, else the middle value of the hulls (BJ Dec 30 2026)
    let mut basis: std::collections::HashMap<&str, (f64, bool)> = Default::default();
    for (attr, title, unit) in CLASS_SPECS {
        // a draft over 20 ft is inches read as feet (no yacht here draws that much)
        let val = if attr == "draft_max_ft" { "(CASE WHEN c.value_num > 20 THEN c.value_num / 12 ELSE c.value_num END)" } else { "c.value_num" };
        let r = sqlx::query(sqlx::AssertSqlSafe(format!("SELECT count(DISTINCT c.entity_id), percentile_cont(.5) WITHIN GROUP (ORDER BY {val})::float8, min({val})::float8, max({val})::float8
               FROM core.claim c WHERE c.attribute = $2 AND c.recorded_to IS NULL AND c.status IN ('accepted','proposed') AND c.value_num IS NOT NULL
                -- AIS beams and drafts are whole metres typed into the set: never in class figures (BJ Dec 2)
                AND c.asserted_by NOT LIKE 'ais:%'
                AND c.entity_id IN ({HULLS})")))
            .bind(design).bind(attr).fetch_one(&mut *conn).await?;
        let n: i64 = r.get(0);
        let show = |v: f64| if unit == "ft" { crate::checks::ft_in(v, false) } else { format!("{:.0} {unit}", v) };
        // the class's own figure (e.g. from the designer or Wikipedia), with its source
        let own: Option<(f64, String)> = sqlx::query_as("SELECT c.value_num::float8,
                    CASE WHEN c.basis = 'class_proxy' THEN 'from the boats on file: ' || coalesce(c.note, c.locator, 'median') ELSE 'design figure, ' || coalesce(s.publisher, s.title, 'curator') END
               FROM core.claim c LEFT JOIN bronze.source s ON s.source_id = c.source_id
              WHERE c.entity_id = $1::uuid AND c.attribute = $2 AND c.recorded_to IS NULL AND c.status = 'accepted' AND c.value_num IS NOT NULL
              ORDER BY c.recorded_from DESC LIMIT 1")
            .bind(design).bind(attr).fetch_optional(&mut *conn).await?;
        if let Some((v, _)) = &own { basis.insert(attr, (*v, true)); }
        let own_txt = own.as_ref().map(|(v, src)| format!(r#" <small class="muted">· {} ({})</small>"#, show(*v), esc(src))).unwrap_or_default();
        // two drafts: the centerboard (or shoal) figure beside the deep one
        if attr == "draft_max_ft" {
            let up: Option<f64> = sqlx::query_scalar("SELECT c.value_num::float8 FROM core.claim c WHERE c.entity_id = $1::uuid AND c.attribute = 'draft_min_ft'
                  AND c.recorded_to IS NULL AND c.status = 'accepted' AND c.value_num IS NOT NULL ORDER BY c.recorded_from DESC LIMIT 1")
                .bind(design).fetch_optional(&mut *conn).await?;
            if let (Some(up), Some((down, src))) = (up, &own) {
                specs += 1;
                h += &format!(r#"<tr><th>Draft</th><td>{} board up or shoal, {} at most <small class="muted">({}) {}</small></td></tr>"#, show(up), show(if n == 0 { *down } else { down.max(r.get::<f64, _>(3)) }), esc(src),
                    if n == 0 { String::new() } else { format!(" · {n} hull{} on file report {} to {}", if n == 1 { "" } else { "s" }, show(r.get(2)), show(r.get(3))) });
                continue;
            }
        }
        if n == 0 {
            match &own {
                Some((v, src)) => { specs += 1; h += &format!(r#"<tr><th>{title}</th><td>{} <small class="muted">({}); no hull's own record gives it</small></td></tr>"#, show(*v), esc(src)); }
                None => h += &format!(r#"<tr><th>{title}</th><td class="muted">no record on file</td></tr>"#),
            }
            continue;
        }
        specs += 1;
        let (mid, lo, hi): (f64, f64, f64) = (r.get(1), r.get(2), r.get(3));
        basis.entry(attr).or_insert((mid, false));
        let range = if (hi - lo).abs() < 0.01 { String::new() } else { format!(" <small class=\"muted\">range {} to {}</small>", show(lo), show(hi)) };
        // BJ Dec 13: no board-up draft on file = plan on the deepest, never the middle value
        if attr == "draft_max_ft" {
            let deep = own.as_ref().map(|(v, _)| v.max(hi)).unwrap_or(hi);
            // a power boat has no board: just her deepest
            let kind: String = sqlx::query_scalar("SELECT gold.design_kind($1::uuid)").bind(design).fetch_one(&mut *conn).await?;
            let (most, why) = if kind == "power" { (if range.is_empty() { "" } else { " at most" }, "") } else { (" at most", " · no board-up draft on file: plan on the deepest") };
            h += &format!("<tr><th>{title}</th><td>{}{most}{range} <small class=\"muted\">· {n} hull{}{why}</small>{own_txt}</td></tr>",
                show(deep), if n == 1 { "" } else { "s" });
            continue;
        }
        h += &format!("<tr><th>{title}</th><td>{}{range} <small class=\"muted\">· {n} hull{}</small>{}{own_txt}</td></tr>", show(mid), if n == 1 { "" } else { "s" },
            if attr == "loa_ft" { crate::report::length_note() } else { "" });
    }
    h += "</table>";
    filled.push(("Specifications", specs >= 3));

    // sea kindliness: Ted Brewer's comfort ratio from the figures above, sailboats only (BJ Dec 30 2026: "the old school term")
    let kind: String = sqlx::query_scalar("SELECT gold.design_kind($1::uuid)").bind(design).fetch_one(&mut *conn).await?;
    if kind != "power" {
        if let (Some(d), Some(w), Some(l), Some(b)) = (basis.get("displacement_lb"), basis.get("lwl_ft"), basis.get("loa_ft"), basis.get("beam_ft")) {
            if let Some(cr) = crate::report::sea_kindliness(d.0, w.0, l.0, b.0) {
                let ft = |v: f64| crate::checks::ft_in(v, false);
                let from = if [d, w, l, b].iter().all(|x| x.1) { "the design's published figures" }
                    else if [d, w, l, b].iter().any(|x| x.1) { "the design's published figures, and the hulls' middle values where it has none" }
                    else { "the middle values the hulls on file report" };
                h += &format!(r#"<h2>Sea kindliness</h2><p><b>{cr:.1}</b>: {}<br><small class="muted">Ted Brewer's comfort ratio, worked out from displacement {} lb, waterline {}, length {} and beam {} ({from}).
Scale: {}. It leaves out hull shape and where the weight sits, so compare boats of a kind.</small></p>"#,
                    crate::report::sea_kindliness_words(cr), crate::report::thousands(&format!("{:.0}", d.0)), ft(w.0), ft(l.0), ft(b.0), crate::report::SEA_KINDLINESS_SCALE);
            }
        }
    }

    // the design's published sailing figures (migration 83), only those on file
    let figs: std::collections::HashMap<String, (f64, String)> = sqlx::query_as::<_, (String, f64, String)>("SELECT c.attribute, c.value_num::float8, coalesce(s.publisher, s.title, c.locator, 'curator')
            FROM core.claim c LEFT JOIN bronze.source s ON s.source_id = c.source_id
           WHERE c.entity_id = $1::uuid AND c.recorded_to IS NULL AND c.status = 'accepted' AND c.value_num IS NOT NULL")
        .bind(design).fetch_all(&mut *conn).await?.into_iter().map(|(a, v, s)| (a, (v, s))).collect();
    let rows: String = crate::report::SAIL_FIGURES.iter().filter_map(|(a, title, unit, dec)| figs.get(*a).map(|(v, s)| format!(
        r#"<tr><th>{title}</th><td>{} <small class="muted">({})</small></td></tr>"#, crate::report::sail_figure(*v, unit, *dec),
        esc(if s.starts_with("http") { s.split('/').nth(2).unwrap_or(s).trim_start_matches("www.") } else { s })))).collect();
    if !rows.is_empty() { h += &format!("<h2>Sailing figures, as published</h2><table>{rows}</table>"); }
    h += &phrf(&crate::public::slug(&label));

    h += &propulsion(conn, design).await?;

    // N1 production
    h += "<h2>Production</h2>";
    let prod = production(conn, design, None).await?;
    filled.push(("Production", !prod.is_empty()));
    h += if prod.is_empty() { r#"<p class="muted">No hulls on file.</p>"# } else { &prod };

    // N2 survival of the fleet
    let surv: Vec<(String, i64)> = sqlx::query_as(sqlx::AssertSqlSafe(format!("SELECT survival, count(*) FROM gold.hull_survival WHERE hull_id IN ({HULLS}) GROUP BY 1 ORDER BY 2 DESC")))
        .bind(design).fetch_all(&mut *conn).await?;
    filled.push(("Known survivors", surv.iter().any(|(s, _)| s != "Unknown")));
    let known_n: i64 = surv.iter().filter(|(s, _)| matches!(s.as_str(), "Active" | "Dormant" | "Stored")).map(|(_, n)| n).sum();
    let known: i64 = surv.iter().filter(|(s, _)| matches!(s.as_str(), "Active" | "Dormant" | "Stored")).map(|(_, n)| n).sum();
    h += &format!("<h2>Known survivors <small class=\"muted\">({})</small></h2><p><b>{known} known survivors</b>: ", crate::report::SURVIVOR_SCOPE);
    h += &surv.iter().map(|(s, n)| format!("<b>{n}</b> {}", esc(s))).collect::<Vec<_>>().join(" · ");
    h += r#"<br><small class="muted">Active = a record within 10 years (registry, listing). A boat is never counted lost without a documented loss. Our records come from US and Canadian registries and East Coast brokers, so boats elsewhere may survive without a record here.</small></p>"#;

    // N5 prices by decade
    let t = sqlx::query("SELECT decade, price_points, median_ask_nominal::float8, median_ask_today_usd::float8
                           FROM gold.design_price_trend WHERE design_id = $1::uuid AND decade IS NOT NULL ORDER BY decade")
        .bind(design).fetch_all(&mut *conn).await?;
    filled.push(("Price trend", !t.is_empty()));
    h += "<h2>Asking prices by decade</h2>";
    if t.is_empty() {
        h += r#"<p class="muted">No prices on file yet.</p>"#;
    } else {
        h += "<table><tr><th>Decade</th><th>Prices</th><th>Median ask</th><th>In today's dollars</th></tr>";
        for r in &t {
            let today: Option<f64> = r.get(3);
            h += &format!("<tr><td>{}s</td><td>{}</td><td>{}</td><td>{}</td></tr>", r.get::<i32, _>(0), r.get::<i64, _>(1), money(r.get(2)),
                today.map(money).unwrap_or_else(|| r#"<span class="muted">CPI not loaded yet</span>"#.into()));
        }
        h += "</table>";
    }

    // N8 equipment seen across the fleet
    let gear: Vec<(String, String, i64)> = sqlx::query_as(sqlx::AssertSqlSafe(format!("SELECT value->>'category', value->>'maker', count(DISTINCT entity_id) FROM core.claim
          WHERE attribute = 'gear' AND recorded_to IS NULL AND status <> 'rejected' AND entity_id IN ({HULLS})
          GROUP BY 1, 2 ORDER BY 1, 3 DESC, 2")))
        .bind(design).fetch_all(&mut *conn).await?;
    filled.push(("Equipment", !gear.is_empty()));
    h += "<h2>Equipment seen across the fleet</h2>";
    if gear.is_empty() {
        h += r#"<p class="muted">No equipment named in listings yet.</p>"#;
    } else {
        h += r#"<p class="muted">Makers named in listings of these hulls; the number is how many hulls. Broker-claimed until verified.</p><table>"#;
        let mut cats: Vec<(String, Vec<String>)> = Vec::new();
        for (c, m, n) in gear {
            let item = format!("{} ({n})", esc(&m));
            match cats.last_mut() { Some((lc, v)) if *lc == c => v.push(item), _ => cats.push((c, vec![item])) }
        }
        for (c, v) in cats { h += &format!("<tr><th>{}</th><td>{}</td></tr>", esc(&c), v.join(" · ")); }
        h += "</table>";
    }

    // What owners have fitted (migration 39): features named in the listings of this class's hulls, as "x of N listed hulls"
    let has_features: bool = sqlx::query_scalar("SELECT to_regclass('ref.equipment_feature') IS NOT NULL").fetch_one(&mut *conn).await?;
    if has_features {
        let listed: i64 = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
            "SELECT count(DISTINCT r.to_entity) FROM core.relationship r WHERE r.rel_type = 'listing_of' AND r.recorded_to IS NULL
               AND r.status <> 'rejected' AND r.to_entity IN ({HULLS})")))
            .bind(design).fetch_one(&mut *conn).await?;
        let rows = sqlx::query(sqlx::AssertSqlSafe(format!(
            "SELECT f.grp, f.label, count(DISTINCT c.entity_id), min(c.value->>'mention')
               FROM ref.equipment_feature f JOIN core.claim c ON c.attribute = 'feature' AND c.value->>'feature' = f.feature
                AND c.recorded_to IS NULL AND c.status <> 'rejected' AND c.entity_id IN ({HULLS})
              GROUP BY f.grp, f.label, f.sort ORDER BY f.grp, count(DISTINCT c.entity_id) DESC, f.sort")))
            .bind(design).fetch_all(&mut *conn).await?;
        filled.push(("What owners have fitted", !rows.is_empty()));
        h += "<h2>What owners have fitted</h2>";
        if rows.is_empty() || listed == 0 {
            h += r#"<p class="muted">No listings of this class have been read for fitted equipment yet.</p>"#;
        } else {
            h += &format!(r#"<p class="muted">From the {listed} hull{} of this class with a listing on file: what the listings say has been fitted.
                Broker-claimed; each figure is a share of listed hulls, not of the whole fleet.</p><table><tr><th>Feature</th><th>Hulls</th><th>Share</th><th>For example</th></tr>"#,
                if listed == 1 { "" } else { "s" });
            for r in &rows {
                let (_grp, label, n, eg): (String, String, i64, Option<String>) = (r.get(0), r.get(1), r.get(2), r.get(3));
                let pct = (100 * n) / listed.max(1);
                h += &format!(r#"<tr><td><b>{}</b></td><td>{n} of {listed}</td><td><div class="share"><span style="width:{pct}%"></span></div> {pct}%</td><td><small class="muted">{}</small></td></tr>"#,
                    esc(&label), esc(&eg.unwrap_or_default()));
            }
            h += "</table>";
        }
    }

    // Systems and block upgrades (migration 67, "the B-52 idea"): for each system, when the hulls' latest dated refit falls
    let has_blocks: bool = sqlx::query_scalar("SELECT to_regprocedure('gold.class_system_blocks(uuid)') IS NOT NULL").fetch_one(&mut *conn).await?;
    if has_blocks {
        let listed: i64 = sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
            "SELECT count(DISTINCT r.to_entity) FROM core.relationship r WHERE r.rel_type = 'listing_of' AND r.recorded_to IS NULL
               AND r.status <> 'rejected' AND r.to_entity IN ({HULLS})")))
            .bind(design).fetch_one(&mut *conn).await?;
        let rows = sqlx::query("SELECT label, block, hulls FROM gold.class_system_blocks($1::uuid)").bind(design).fetch_all(&mut *conn).await?;
        filled.push(("Systems and refits", !rows.is_empty()));
        h += &format!(r#"<h2>Systems and refits across the class</h2><p class="muted">{}</p>"#, crate::report::B52);
        if rows.is_empty() || listed == 0 {
            h += r#"<p class="muted">No refits of this class's systems are dated yet.</p>"#;
        } else {
            const BLOCKS: [&str; 4] = ["before 2000", "2000s", "2010s", "2020s"];
            h += &format!(r#"<p class="muted">From the {listed} hull{} of this class with a listing on file: the decade of each system's latest dated refit.
                Broker-claimed; hulls with nothing dated are not counted.</p><table><tr><th>System</th>{}</tr>"#,
                if listed == 1 { "" } else { "s" }, BLOCKS.iter().map(|b| format!("<th>{b}</th>")).collect::<String>());
            let mut labels: Vec<String> = Vec::new();
            for r in &rows { let l: String = r.get(0); if !labels.contains(&l) { labels.push(l); } }
            for l in &labels {
                h += &format!("<tr><td><b>{}</b></td>", esc(l));
                for b in BLOCKS {
                    let n: i32 = rows.iter().find(|r| r.get::<String, _>(0) == *l && r.get::<String, _>(1) == b).map(|r| r.get(2)).unwrap_or(0);
                    let pct = (100 * n as i64) / listed.max(1);
                    h += &if n == 0 { "<td class=\"muted\">—</td>".to_string() }
                         else { format!(r#"<td>{n} <div class="share"><span style="width:{pct}%"></span></div></td>"#) };
                }
                h += "</tr>";
            }
            h += "</table>";
        }
    }

    // the hulls, each linking to its dossier
    let hulls = sqlx::query(sqlx::AssertSqlSafe(format!("SELECT e.entity_id::text, coalesce((SELECT c.value_text FROM core.claim c WHERE c.entity_id = e.entity_id AND c.attribute = 'name'
                  AND c.recorded_to IS NULL AND c.status <> 'rejected' ORDER BY c.status = 'accepted' DESC LIMIT 1), '(name not on file)'),
                (SELECT c.value_num::int FROM core.claim c WHERE c.entity_id = e.entity_id AND c.attribute = 'year_built'
                  AND c.recorded_to IS NULL AND c.status <> 'rejected' ORDER BY c.status = 'accepted' DESC LIMIT 1),
                coalesce(s.survival, 'Unknown'),
                (SELECT max(p.amount)::float8 FROM gold.price_point p WHERE p.hull_id = e.entity_id AND p.seen_on = (
                   SELECT max(seen_on) FROM gold.price_point q WHERE q.hull_id = e.entity_id))
           FROM core.entity e LEFT JOIN gold.hull_survival s ON s.hull_id = e.entity_id
          WHERE e.entity_id IN ({HULLS}) ORDER BY 3 NULLS LAST, 2")))
        .bind(design).fetch_all(&mut *conn).await?;
    let mut hulls = hulls;   // A to Z by boat name, numbers by value, unnamed last (BJ Dec 9)
    hulls.sort_by(|a, b| crate::order::boat_cmp(&a.get::<String, _>(1), &b.get::<String, _>(1)));
    h += &format!("<h2>Hulls on file ({})</h2><table><tr><th>Boat</th><th>Year</th><th>Known survivor status</th><th>Asking</th></tr>", hulls.len());
    for r in &hulls {
        let (id, name, year, surv, ask): (String, String, Option<i32>, String, Option<f64>) = (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4));
        h += &format!(r#"<tr><td><a href="/report/{id}">{}</a></td><td>{}</td><td>{}</td><td>{}</td></tr>"#, esc(&name),
            year.map(|y| y.to_string()).unwrap_or("—".into()), esc(&surv), ask.map(money).unwrap_or("—".into()));
    }
    h += "</table>";

    filled.push(("Race history", crate::races::class_has(conn, design).await?));
    // BJ Jan 2 2027 ("put the 10 criteria on everything"): Design brief and Naval architect profile are never collected, so they
    // stay in "Not on file yet" as research gaps but no longer count toward the %, as on the hull dossiers (migration 100).
    let mut missing: Vec<&str> = filled.iter().filter(|(_, ok)| !ok).map(|(n, _)| *n).collect();
    missing.extend(["Design brief", "Naval architect profile"]);
    h += &format!(r#"<h2>Not on file yet</h2><p class="muted">{}. Nala shows these only when a source documents them.</p>"#, esc(&missing.join(" · ")));

    let sources: i64 = sqlx::query_scalar(sqlx::AssertSqlSafe(format!("SELECT count(DISTINCT c.source_id) FROM core.claim c WHERE c.recorded_to IS NULL AND c.status <> 'rejected' AND c.source_id IS NOT NULL
            AND (c.entity_id IN ({HULLS}) OR c.entity_id = $1::uuid)")))
        .bind(design).fetch_one(&mut *conn).await?;
    let done = filled.iter().filter(|(_, ok)| *ok).count();
    let pct = (100 * done).checked_div(filled.len()).unwrap_or(0);
    h = h.replacen("@@METER@@", &format!(r#"<div class="meter"><div class="bar"><span style="width:{pct}%"></span></div>
        <p><b>{pct}% complete</b> · {done} of {} sections · {sources} sources · {} hulls</p></div>"#, filled.len(), hulls.len()), 1);
    let years = crate::report::build_years(conn, design).await?;
    let latest_ask: Option<(i32, f64, i64)> = sqlx::query_as(
        "SELECT decade, median_ask_nominal::float8, price_points FROM gold.design_price_trend WHERE design_id = $1::uuid AND decade IS NOT NULL ORDER BY decade DESC LIMIT 1")
        .bind(design).fetch_optional(&mut *conn).await?;
    let strip = crate::report::kpis(&[
        ("Hulls on file", hulls.len().to_string(), "records Nala holds".into()),
        ("Known survivors", known_n.to_string(), esc(crate::report::SURVIVOR_SCOPE)),
        ("Built", match years { (Some(a), Some(b)) => format!("{a}–{b}"), _ => "—".into() }, "years on file".into()),
        ("Median ask", latest_ask.map(|(_, m, _)| money(m)).unwrap_or("—".into()),
            latest_ask.map(|(d, _, n)| format!("{d}s · {n} prices")).unwrap_or_default()),
        ("Sources", sources.to_string(), "behind these figures".into()),
    ]);
    h = h.replacen("@@KPIS@@", &strip, 1);
    h = h.replacen("@@BANNER@@", &banner, 1);
    h += r#"<p class="foot">Class Profile built from the Nala database. Free for registered members.</p></article>"#;
    Ok(h)
}

/// PHRF base handicaps for the class (BJ, Jan 1 2027), from US Sailing's "PHRF Fleets by Class" (2017 edition): each fleet's reported
/// base number gathered per listed model (editorial/phrf.json, built by tools/phrf_parse.py and tools/phrf_mapping.py). Classes the
/// report does not list show nothing. Not counted in the class meter.
static PHRF: std::sync::LazyLock<serde_json::Value> =
    std::sync::LazyLock::new(|| serde_json::from_str(include_str!("../editorial/phrf.json")).unwrap_or_default());

pub(crate) fn phrf(slug: &str) -> String {
    let Some(rows) = PHRF.get(slug).and_then(|v| v.as_array()).filter(|r| !r.is_empty()) else { return String::new() };
    let n = |r: &serde_json::Value, k: &str| r.get(k).and_then(|v| v.as_i64());
    let body: String = rows.iter().map(|r| {
        let (lo, hi) = (n(r, "low").unwrap_or(0), n(r, "high").unwrap_or(0));
        let range = if lo == hi { lo.to_string() } else { format!("{lo} to {hi}") };
        let fleets = n(r, "fleets").unwrap_or(0);
        format!("<tr><td>{}</td><td><b>{}</b></td><td>{range}</td><td>{}</td><td>{fleets}</td></tr>",
            esc(r.get("listed").and_then(|v| v.as_str()).unwrap_or("")), n(r, "median").unwrap_or(0),
            n(r, "new_england").map(|v| v.to_string()).unwrap_or("—".into()))
    }).collect();
    format!(r#"<h2>PHRF handicap</h2><p>Base handicaps in seconds per mile, as the PHRF fleets reported them to US Sailing. Lower is faster:
        a boat rating 150 gives a boat rating 180 thirty seconds a mile. Each fleet sets its own number for its own waters, so the range
        matters as much as the middle.</p>
        <table><tr><th>As the report lists her</th><th>Middle</th><th>Range</th><th>New England</th><th>Fleets</th></tr>{body}</table>
        <p class="muted"><small>Source: US Sailing, <i>PHRF Fleets by Class</i>, 2017 edition. A base handicap assumes a boat in racing trim:
        a 150 to 155% genoa, a standard spinnaker, and a folding or feathering prop (or a two-blade solid prop in an aperture).
        Your own certificate starts from your fleet's base and is then adjusted for your boat.</small></p>
        <details><summary>What moves your number</summary><p>PHRF New England's adjustments, in seconds per mile (a plus is a credit,
        a slower rating):</p><ul>
        <li>Solid prop on an exposed shaft: two blades +6, three blades +9, four blades +12.</li>
        <li>In an aperture: three-blade solid +3, four-blade solid +6; two-blade folding or feathering −3, three-blade 0.</li>
        <li>Genoa over 155%: −3, and −3 more for each further 10%. A headsail of 135% or less: +3.</li>
        <li>Self-tacking jib that did not come with the boat: +3.</li>
        <li>Furling mainsail that did not come with the boat: +6 without battens, +3 with.</li>
        <li>Standard roller furling taken off: −3. Rod rigging for wire: −1. Carbon mast for aluminum: −3 at 40 feet and under, −6 over.</li>
        <li>Sailing without a spinnaker (cruising canvas only): a separate non-spinnaker rating, set by each fleet.</li></ul>
        <p class="muted"><small>Source: PHRF New England, <i>Handicap Adjustments</i>, revised May 2020. Other fleets use their own
        figures.</small></p></details>"#)
}

#[cfg(test)]
mod phrf_tests {
    #[test]
    fn tartan_34c_has_her_phrf_and_unknown_classes_nothing() {
        let t = super::phrf("tartan-34c");
        assert!(t.contains("<h2>PHRF handicap</h2>") && t.contains("TARTAN 34") && t.contains("<b>177</b>") && t.contains("168 to 186"), "{t}");
        assert!(t.contains("two blades +6"));
        assert_eq!(super::phrf("no-such-class"), "");
        assert!(super::PHRF.as_object().map(|o| o.len()).unwrap_or(0) > 150);
    }
}
