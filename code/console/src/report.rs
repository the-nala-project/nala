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
}

/// Best current value per attribute: accepted beats proposed; rejected and retired values are ignored
async fn facts(conn: &mut PgConnection, entity: &str) -> Result<BTreeMap<String, Fact>> {
    let rows = sqlx::query(
        "SELECT c.attribute, c.value_text, c.value_num::float8, c.status, s.url, c.note
           FROM core.claim c LEFT JOIN bronze.source s ON s.source_id = c.source_id
          WHERE c.entity_id = $1::uuid AND c.recorded_to IS NULL AND c.status IN ('accepted','proposed','disputed')
          ORDER BY c.attribute, (c.status = 'accepted') DESC, c.recorded_from DESC",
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
        });
    }
    Ok(out)
}

/// Entities linked from/to `entity` by `rel` (not rejected): (entity_id, label, status)
async fn linked(conn: &mut PgConnection, entity: &str, rel: &str, outgoing: bool) -> Result<Vec<(String, String, String)>> {
    let sql = if outgoing {
        "SELECT r.to_entity::text, e.label, r.status FROM core.relationship r JOIN core.entity e ON e.entity_id = r.to_entity
          WHERE r.from_entity = $1::uuid AND r.rel_type = $2 AND r.recorded_to IS NULL AND r.status <> 'rejected' ORDER BY e.label"
    } else {
        "SELECT r.from_entity::text, e.label, r.status FROM core.relationship r JOIN core.entity e ON e.entity_id = r.from_entity
          WHERE r.to_entity = $1::uuid AND r.rel_type = $2 AND r.recorded_to IS NULL AND r.status <> 'rejected' ORDER BY e.label"
    };
    let rows = sqlx::query(sql).bind(entity).bind(rel).fetch_all(&mut *conn).await?;
    Ok(rows.iter().map(|r| (r.get(0), r.get(1), r.get(2))).collect())
}

fn badge(status: &str) -> &'static str {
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

const SPECS: [(&str, &str, &str); 9] = [
    ("year_built", "Year built", ""),
    ("loa_ft", "Length overall", "ft"),
    ("lwl_ft", "Waterline length", "ft"),
    ("beam_ft", "Beam", "ft"),
    ("draft_max_ft", "Draft", "ft"),
    ("displacement_lb", "Displacement", "lb"),
    ("ballast_lb", "Ballast", "lb"),
    ("sail_area_sqft", "Sail area", "sq ft"),
    ("hull_material", "Hull material", ""),
];

pub async fn render(conn: &mut PgConnection, hull: &str) -> Result<String> {
    let label: String = sqlx::query("SELECT label FROM core.entity WHERE entity_id = $1::uuid AND entity_type = 'hull'")
        .bind(hull).fetch_one(&mut *conn).await?.get(0);
    let f = facts(conn, hull).await?;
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
        r#"<article class="report"><p class="kicker">Nala Pedigree Report</p><h1>{}</h1>
        <p class="sub">{} · {}</p>"#,
        esc(&name), esc(&design_label),
        f.get("year_built").map(|y| y.text.clone()).unwrap_or_else(|| "year not on file".into()));

    // 0. images: approved sister-ship images of the model, then the designers' work (migration 26)
    let design_ids: Vec<String> = designs.iter().map(|d| d.0.clone()).collect();
    let designer_ids: Vec<String> = designers.iter().map(|d| d.0.clone()).collect();
    let have_images: bool = sqlx::query_scalar("SELECT to_regclass('bronze.image') IS NOT NULL").fetch_one(&mut *conn).await?;
    if have_images {
        h += &crate::images::for_report(conn, &design_ids, &designer_ids, esc).await?;
    }

    // 1. lineage
    h += "<h2>Lineage</h2><table>";
    let people = |v: &Vec<(String, String, String)>| -> String {
        if v.is_empty() { "<em>no record on file</em>".to_string() }
        else { v.iter().map(|(_, l, s)| format!("{} {}", esc(l), badge(s))).collect::<Vec<_>>().join("<br>") }
    };
    h += &format!("<tr><th>Designer</th><td>{}</td></tr>", people(&designers));
    h += &format!("<tr><th>Builder</th><td>{}</td></tr>", people(&builders));
    for (pid, plabel, _) in designers.iter().chain(builders.iter()) {
        let aliases: Vec<String> = sqlx::query_scalar(
            "SELECT alias::text FROM ref.name_alias WHERE $1 = ANY (canonical) AND alias::text <> $1 AND status = 'confirmed' ORDER BY 1")
            .bind(plabel).fetch_all(&mut *conn).await?;
        let other: Vec<String> = sqlx::query_scalar(
            "SELECT DISTINCT e.label FROM core.relationship r JOIN core.entity e ON e.entity_id = r.to_entity
              WHERE r.from_entity = $1::uuid AND r.rel_type = 'designed' AND r.status <> 'rejected' AND r.recorded_to IS NULL ORDER BY 1")
            .bind(pid).fetch_all(&mut *conn).await?;
        let mut line = String::new();
        if !aliases.is_empty() { line += &format!("also written as: {}. ", esc(&aliases.join("; "))); }
        if other.len() > 1 { line += &format!("Designs on file: {}.", esc(&other.join(", "))); }
        if !line.is_empty() { h += &format!("<tr><th>{}</th><td class=\"muted\">{line}</td></tr>", esc(plabel)); }
    }
    h += "</table>";

    // 2. specifications
    h += "<h2>Specifications</h2><table>";
    for (attr, title, unit) in SPECS {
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
    }
    h += "</table>";

    // 3. computed
    let n = |a: &str| f.get(a).and_then(|x| x.num);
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
    h += r#"<tr><th>Hull speed, D/L, SA/D, comfort ratio</th><td class="muted">need waterline length and sail area: not on any listing yet (designer or class data)</td></tr></table>"#;

    // 4. sister ships
    if let Some((design_id, _, _)) = designs.first() {
        let sisters = linked(conn, design_id, "instance_of_design", false).await?;
        h += &format!("<h2>Sister ships on file ({})</h2>", sisters.len().saturating_sub(1));
        if sisters.len() > 1 {
            h += "<table><tr><th>Boat</th><th>Year</th><th>LOA</th><th>Draft</th><th>Ballast</th><th>Asking</th></tr>";
            for (sid, slabel, _) in &sisters {
                let sf = facts(conn, sid).await?;
                let ask = asking(conn, sid).await?;
                let me = if sid == hull { " class=\"me\"" } else { "" };
                let g = |a: &str| sf.get(a).map(|x| match (a.ends_with("_ft"), x.num) {
                    (true, Some(v)) => crate::checks::ft_in(v, x.note.as_deref().map(|n| n.starts_with("ambiguous")).unwrap_or(false)),
                    _ => esc(&x.text),
                }).unwrap_or_else(|| "—".into());
                h += &format!("<tr{me}><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td><td>{}</td></tr>",
                    esc(slabel), g("year_built"), g("loa_ft"), g("draft_max_ft"), g("ballast_lb"), esc(&ask.unwrap_or("—".into())));
            }
            h += "</table>";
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

    // 6. corroboration from our research rosters
    h += "<h2>Corroboration</h2>";
    let hits = rosters(&name, &design_label, &designers.iter().map(|d| d.1.clone()).collect::<Vec<_>>());
    if hits.is_empty() {
        h += r#"<p class="muted">No match in our research rosters yet.</p>"#;
    } else {
        h += "<ul>";
        for hit in hits { h += &format!("<li>{}</li>", esc(&hit)); }
        h += "</ul>";
    }

    // 7. what we don't have yet
    h += r#"<h2>Not on file yet</h2><p class="muted">Hull number / HIN · previous names · race history · storage and refit history ·
           survey. Nala shows these only when a source documents them.</p>"#;
    h += &format!(r#"<p class="foot">Report built from the Nala database. Facts marked broker-claimed are what a listing says and are not yet verified. Internal id: {}</p></article>"#, esc(&label));
    Ok(h)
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

/// Matches in data/rosters (boat name in the Bermuda 40 roster / org links; designer in archives and orgs)
fn rosters(name: &str, design: &str, designers: &[String]) -> Vec<String> {
    let mut out = Vec::new();
    let up = name.to_uppercase();
    let read = |f: &str| std::fs::read_to_string(format!("data/rosters/{f}")).unwrap_or_default();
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
.report { max-width: 860px; } .report h1 { font-size: 34px; margin: 4px 0; } .kicker { text-transform: uppercase; letter-spacing: .12em; color: var(--muted); font-size: 13px; margin: 18px 0 0; }
.report .sub { color: var(--muted); margin-top: 0; font-size: 18px; } .report h2 { margin-top: 28px; border-bottom: 2px solid var(--line); padding-bottom: 4px; }
.report th { width: 34%; color: var(--muted); font-weight: 600; } .v { font-size: 12px; padding: 1px 7px; border-radius: 9px; background: var(--chip); margin-left: 6px; }
.v.ok { color: var(--ok); } .v.no { color: var(--no); } .muted { color: var(--muted); } .warn { color: var(--no); } tr.me td { font-weight: 700; }
.foot { margin-top: 28px; font-size: 13px; color: var(--muted); }
"#;
