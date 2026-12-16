//! Consistency checks before a bulk accept (decision 50, BJ Nov 26, 2026):
//! compare each boat with the other boats of the SAME design; a boat with any flag is NOT bulk-accepted
//! (the curator decides it by hand); a boat with no flags is accepted with its listing.
//!
//! Flags:
//!   - no LOA on file
//!   - a dimension whose units are unclear on the page (claim note 'ambiguous units: …')
//!   - a dimension or weight far from the median of its sister ships (same design); NOT draft (see below)
//! Advisories (shown, but do NOT block a bulk accept; BJ Nov 26):
//!   - ballast / displacement unlike every sister's (B-40s: taller-rig years carried more ballast)
//!   - a unitless decimal on the page (Wellington "15.1"): read as decimal feet, shown rounded as ~15′ 1″
//!   - draft unlike every sister's draft. One design can come with shoal and deep keels, and a centerboarder's draft
//!     changes with the board (a Hood 60 is 5 ft board up, 12 ft down). Centerboarders are not compared at all.
//!   - hull material differs from the sisters' (fiberglass = composite = FRP = GRP count as one)
//!   - builder differs from the sisters'
//!   - possible duplicate: same design, same year, and the same boat name (or a name missing) as another candidate hull.
//!     Different names = different boats (renamed boats are found later by HIN / hull number).

use anyhow::Result;
use sqlx::PgConnection;
use sqlx::Row;
use std::collections::{BTreeMap, BTreeSet};

/// How far from the sisters' median a value may be (fraction). Draft and weights vary more (keel options, ballast changes).
const TOLERANCE: [(&str, f64); 5] = [
    ("loa_ft", 0.03),
    ("beam_ft", 0.03),
    ("draft_max_ft", 0.10),
    ("ballast_lb", 0.15),
    ("displacement_lb", 0.15),
];

pub struct Boat {
    pub hull_id: String,
    pub label: String,
    pub design: Option<String>,
    pub year: Option<f64>,
    pub name: Option<String>,
    pub nums: BTreeMap<String, f64>,
    pub material: Option<String>,
    pub builders: BTreeSet<String>,
    pub notes: Vec<String>,
    pub flags: Vec<String>,
    /// Shown to the curator, never blocks a bulk accept
    pub advisories: Vec<String>,
    /// USCG official number, when on file (fleet register boats always have one)
    pub official_number: Option<String>,
    /// number of models (designs) proposed or accepted for this boat; more than one = BJ must pick
    pub designs: usize,
    /// Possible duplicates: (hull id, label) of the other candidate
    pub dups: Vec<(String, String)>,
    /// keel_type says centerboard, or the design/model name does (CB, C/B, centerboard)
    pub centerboard: bool,
}

/// Every candidate hull with its current (proposed or accepted) facts, checked against its sisters
pub async fn check_all(conn: &mut PgConnection) -> Result<Vec<Boat>> {
    let rows = sqlx::query(
        "SELECT h.entity_id::text, h.label, d.label
           FROM core.entity h
           LEFT JOIN core.relationship r ON r.from_entity = h.entity_id AND r.rel_type = 'instance_of_design'
                                        AND r.recorded_to IS NULL AND r.status <> 'rejected'
           LEFT JOIN core.entity d ON d.entity_id = r.to_entity
          WHERE h.entity_type = 'hull' AND h.merged_into IS NULL
          ORDER BY h.label",
    )
    .fetch_all(&mut *conn)
    .await?;
    let mut boats: BTreeMap<String, Boat> = BTreeMap::new();
    for r in rows {
        let id: String = r.get(0);
        let has_design = r.get::<Option<String>, _>(2).is_some();
        if let Some(b) = boats.get_mut(&id) {
            // a second model for the same boat (fleet "design to choose")
            if has_design {
                b.designs += 1;
            }
            continue;
        }
        boats.insert(id.clone(), Boat {
            hull_id: id,
            label: r.get(1),
            design: r.get(2),
            year: None,
            name: None,
            nums: BTreeMap::new(),
            material: None,
            builders: BTreeSet::new(),
            notes: vec![],
            flags: vec![],
            advisories: vec![],
            dups: vec![],
            official_number: None,
            designs: if has_design { 1 } else { 0 },
            centerboard: false,
        });
    }

    let facts = sqlx::query(
        "SELECT c.entity_id::text, c.attribute, c.value_num::float8, c.value_text, c.note
           FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id AND e.entity_type = 'hull'
          WHERE c.recorded_to IS NULL AND c.status IN ('proposed','accepted','disputed')",
    )
    .fetch_all(&mut *conn)
    .await?;
    for f in facts {
        let id: String = f.get(0);
        let attr: String = f.get(1);
        let value_num: Option<f64> = f.get(2);
        let value_text: Option<String> = f.get(3);
        let Some(b) = boats.get_mut(&id) else { continue };
        let note: Option<String> = f.get(4);
        // "review: ..." = the loader's reasons why the curator must decide on this boat himself (classic.rs)
        if let Some(n) = note.filter(|n| n.starts_with("ambiguous") || n.starts_with("review: ")) {
            b.notes.push(format!("{attr}: {n}"));
        }
        match attr.as_str() {
            "year_built" => b.year = value_num,
            "official_number" => b.official_number = value_text,
            // a Canadian (or other) registration counts as a registered boat too
            "registration" => {
                if b.official_number.is_none() {
                    b.official_number = Some(format!("reg:{}", f.get::<Option<String>, _>(3).unwrap_or_default()));
                }
            }
            "name" => b.name = value_text.map(|n| n.trim().to_lowercase()),
            "hull_material" => b.material = value_text.map(|m| material_family(&m)),
            "keel_type" => b.centerboard |= value_text.map(|k| k.to_lowercase().contains("centerboard")).unwrap_or(false),
            a if TOLERANCE.iter().any(|(t, _)| *t == a) => {
                if let Some(v) = value_num {
                    b.nums.insert(a.to_string(), v);
                }
            }
            _ => {}
        }
    }

    let builders = sqlx::query(
        "SELECT r.from_entity::text, t.label FROM core.relationship r JOIN core.entity t ON t.entity_id = r.to_entity
          WHERE r.rel_type = 'hull_built_by' AND r.recorded_to IS NULL AND r.status <> 'rejected'",
    )
    .fetch_all(&mut *conn)
    .await?;
    for r in builders {
        let id: String = r.get(0);
        if let Some(b) = boats.get_mut(&id) {
            b.builders.insert(r.get(1));
        }
    }

    // Centerboarders: a keel_type claim on the design, or "CB" / "centerboard" in the design or boat label
    let design_cb = sqlx::query(
        "SELECT d.label FROM core.claim c JOIN core.entity d ON d.entity_id = c.entity_id AND d.entity_type = 'design'
          WHERE c.attribute = 'keel_type' AND c.value_text ILIKE '%centerboard%' AND c.status <> 'rejected' AND c.recorded_to IS NULL",
    )
    .fetch_all(&mut *conn)
    .await?;
    let cb_designs: BTreeSet<String> = design_cb.iter().map(|r| r.get(0)).collect();
    for b in boats.values_mut() {
        let names = format!("{} {}", b.label, b.design.as_deref().unwrap_or("")).to_lowercase();
        if b.design.as_ref().map(|d| cb_designs.contains(d)).unwrap_or(false) || is_cb_name(&names) {
            b.centerboard = true;
        }
    }

    // Sisters: boats of the same design
    let mut by_design: BTreeMap<String, Vec<String>> = BTreeMap::new();
    for b in boats.values() {
        if let Some(d) = &b.design {
            by_design.entry(d.clone()).or_default().push(b.hull_id.clone());
        }
    }

    let ids: Vec<String> = boats.keys().cloned().collect();
    for id in &ids {
        let me = &boats[id];
        let mut flags = Vec::new();
        if me.designs > 1 {
            flags.push(format!("{} possible models: pick one (keep ONE design, reject the others)", me.designs));
        }
        // A registered boat (official number) may have no broker LOA: its size comes from the design (decision 55)
        if !me.nums.contains_key("loa_ft") && me.official_number.is_none() {
            flags.push("no LOA on file".to_string());
        }
        let mut advisories = Vec::new();
        let mut dups = Vec::new();
        // Unitless decimals: decimal feet, rounded to the inch, marked "~" (BJ Nov 26). Not a block.
        for n in &me.notes {
            let (attr, said) = n.split_once(": ").unwrap_or((n, ""));
            if let Some(why) = said.strip_prefix("review: ") {
                flags.push(format!("your call: {why}"));
                continue;
            }
            match me.nums.get(attr) {
                Some(v) => advisories.push(format!("{attr} {} (page gave '{v}' with no unit: read as decimal feet)", ft_in(*v, true))),
                None => advisories.push(n.clone()),
            }
        }
        let sisters: Vec<&Boat> = me
            .design
            .as_ref()
            .and_then(|d| by_design.get(d))
            .map(|v| v.iter().filter(|s| *s != id).map(|s| &boats[s]).collect())
            .unwrap_or_default();
        for (attr, tol) in TOLERANCE {
            let Some(v) = me.nums.get(attr) else { continue };
            let vals: Vec<f64> = sisters.iter().filter_map(|s| s.nums.get(attr).copied()).collect();
            if matches!(attr, "ballast_lb" | "displacement_lb") {
                // Ballast changed by model year / rig height: fine if ANY sister is close; else a note, never a block
                let near_one = vals.iter().any(|s| *s > 0.0 && ((v - s).abs() / s) <= tol);
                if !vals.is_empty() && !near_one {
                    advisories.push(format!(
                        "{attr} {v} unlike any sister ({}): model-year or rig variant?",
                        vals.iter().map(|x| x.to_string()).collect::<Vec<_>>().join(", ")));
                }
                continue;
            }
            if attr == "draft_max_ft" {
                // Keel variants: fine if ANY sister has about the same draft. Centerboarders: not compared.
                let near_one = vals.iter().any(|s| *s > 0.0 && ((v - s).abs() / s) <= tol);
                if !me.centerboard && !vals.is_empty() && !near_one {
                    advisories.push(format!(
                        "draft {v} ft unlike any sister ({}): shoal/deep keel or centerboard variant?",
                        vals.iter().map(|x| x.to_string()).collect::<Vec<_>>().join(", ")));
                }
                continue;
            }
            if let Some(m) = median(vals) {
                if m > 0.0 && ((v - m).abs() / m) > tol {
                    flags.push(format!("{attr} {v} vs sisters' {m} (more than {:.0}% apart)", tol * 100.0));
                }
            }
        }
        if let Some(mat) = &me.material {
            let others: BTreeSet<&String> = sisters.iter().filter_map(|s| s.material.as_ref()).collect();
            if !others.is_empty() && !others.contains(mat) {
                flags.push(format!("hull material '{mat}' differs from sisters' {:?}", others));
            }
        }
        if !me.builders.is_empty() {
            let others: BTreeSet<&String> = sisters.iter().flat_map(|s| s.builders.iter()).collect();
            if !others.is_empty() && me.builders.iter().all(|b| !others.contains(b)) {
                flags.push(format!("builder {:?} differs from sisters' {:?}", me.builders, others));
            }
        }
        if let Some(y) = me.year {
            for s in &sisters {
                // Two different official numbers are two different boats
                if let (Some(a), Some(b)) = (&me.official_number, &s.official_number) {
                    if a != b {
                        continue;
                    }
                }
                let same_name = match (&me.name, &s.name) {
                    (Some(a), Some(b)) => a == b,
                    _ => true, // a name is missing: can't tell them apart
                };
                if s.year == Some(y) && same_name {
                    flags.push(format!("possible duplicate: same design, year ({y}) and name as {}", s.label));
                    dups.push((s.hull_id.clone(), s.label.clone()));
                }
            }
        }
        let b = boats.get_mut(id).unwrap();
        b.flags = flags;
        b.advisories = advisories;
        b.dups = dups;
    }
    Ok(boats.into_values().collect())
}

/// 15.1 -> "15′ 1″"; with `approx` -> "~15′ 1″". Rounded to the nearest inch.
pub fn ft_in(v: f64, approx: bool) -> String {
    let total = (v * 12.0).round() as i64;
    let (ft, inch) = (total / 12, total % 12);
    format!("{}{ft}′ {inch}″", if approx { "~" } else { "" })
}

/// "Little Harbor 54 CB", "Keel/Centerboard", "C/B", "KCB" -> centerboarder
pub(crate) fn is_cb_name(s: &str) -> bool {
    let l = s.to_lowercase();
    l.contains("centerboard") || l.contains("centreboard") || l.contains("c/b")
        || l.split(|c: char| !c.is_ascii_alphanumeric()).any(|w| w == "cb" || w == "kcb")
}

/// fiberglass, composite, FRP and GRP are one family; anything else stays as written
fn material_family(m: &str) -> String {
    let l = m.to_lowercase();
    if ["fiberglass", "fibreglass", "composite", "frp", "grp", "glass"].iter().any(|k| l.contains(k)) {
        "fiberglass/composite".to_string()
    } else {
        l
    }
}

fn median(mut v: Vec<f64>) -> Option<f64> {
    if v.is_empty() {
        return None;
    }
    v.sort_by(|a, b| a.partial_cmp(b).unwrap());
    let n = v.len();
    Some(if n % 2 == 1 { v[n / 2] } else { (v[n / 2 - 1] + v[n / 2]) / 2.0 })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn median_and_materials() {
        assert_eq!(median(vec![40.0, 40.75, 40.0]), Some(40.0));
        assert_eq!(median(vec![]), None);
        assert_eq!(material_family("Composite"), material_family("Fiberglass"));
        assert_ne!(material_family("Aluminum"), material_family("Fiberglass"));
        assert!(is_cb_name("Little Harbor 54 CB"));
        assert_eq!(ft_in(15.1, true), "~15′ 1″");
        assert_eq!(ft_in(5.92, false), "5′ 11″");
        assert_eq!(ft_in(11.99, false), "12′ 0″");
        assert!(is_cb_name("Hinckley Bermuda 40 keel/centerboard"));
        assert!(!is_cb_name("Morris M36 (Cobalt)"));
    }
}
