//! Her story on the map (life map release 1, BJ Dec 12 2026): where she was built, her races, her films and her home port, beside the AIS
//! stops of voyages.rs. Nothing is guessed: a yard, port or race we cannot place is told in the list and gets no pin.
//! Free page: races by event and year only; places and divisions stay in the dossier (BJ Dec 12 2026: "Show races, not places").
//! The owner is never named here. Plan: business/LIFE_MAP_PLAN.md.

use anyhow::Result;
use sqlx::{PgConnection, Row};
use std::collections::HashMap;
use std::sync::LazyLock;

/// One line of her story. `at` = where, None when we do not know; `pins` = AIS stops (lat, lon, popup), all told on one line per season
#[derive(Default)]
pub struct Event { pub kind: &'static str, pub sort: String, pub when: String, pub title: String, pub text: String,
                   pub at: Option<(f64, f64)>, pub start: Option<(f64, f64)>, pub url: Option<String>, pub pins: Vec<(f64, f64, String)> }

/// Home ports: "NEWPORT, RI" tab lat tab lon. Town positions from the USGS Geographic Names list (public domain), made by tools/port_places.py;
/// a name with more than one town in its state is left out unless the boating one is plain.
static PORTS: LazyLock<HashMap<&'static str, (f64, f64)>> = LazyLock::new(|| include_str!("places.tsv").lines().filter_map(|l| {
    let mut p = l.split('\t');
    Some((p.next()?, (p.next()?.parse().ok()?, p.next()?.parse().ok()?)))
}).collect());

/// Where each yard built, by the boat's year: (builder starts with, from, to, town as told, position). Checked Dec 12 2026 against the yards' own
/// histories and the trade press; where the town for those years is not sure, the region alone, with no pin. A builder not here: no town.
const YARDS: &[(&str, i32, i32, &str, Option<(f64, f64)>)] = &[
    ("Hinckley", 0, 1990, "Southwest Harbor, Maine", Some((44.28, -68.33))),
    ("Hinckley", 1991, 9999, "Southwest Harbor or nearby Trenton, Maine", Some((44.28, -68.33))),   // the move to Trenton has no year we could find
    ("Morris", 0, 9999, "in or near Southwest Harbor, Maine", Some((44.28, -68.33))),               // Southwest Harbor, Bass Harbor, later Trenton
    ("Sabre", 0, 9999, "Raymond, Maine", Some((43.90, -70.47))),
    ("Cape Dory", 0, 9999, "Bridgewater or East Taunton, Massachusetts", Some((41.88, -71.01))),    // moved between the two; year not found
    ("Bertram", 1962, 2011, "Miami, Florida", Some((25.80, -80.25))),
    ("Bertram", 2013, 2015, "Merritt Island, Florida", Some((28.40, -80.70))),
    ("Pacific Seacraft", 0, 2006, "Southern California", None),
    ("Pacific Seacraft", 2008, 9999, "Washington, North Carolina", Some((35.55, -77.05))),
    ("Valiant", 0, 1983, "Bellingham, Washington", Some((48.75, -122.49))),
    ("Valiant", 1985, 9999, "Gordonville, Texas", Some((33.80, -96.85))),
    ("Hatteras", 0, 2008, "North Carolina", None),                                                  // several plants until 2008
    ("Hatteras", 2009, 9999, "New Bern, North Carolina", Some((35.11, -77.04))),
    ("Viking", 0, 1986, "New Gretna, New Jersey", Some((39.59, -74.45))),
    ("Viking", 1996, 9999, "New Gretna, New Jersey", Some((39.59, -74.45))),                        // 1987-95: a second plant, not settled which boats
    ("Egg Harbor", 0, 9999, "Egg Harbor City, New Jersey", Some((39.53, -74.65))),
    ("Ta Shing", 0, 9999, "Tainan, Taiwan", Some((23.00, 120.20))),
    ("Shannon", 0, 9999, "Bristol, Rhode Island", Some((41.68, -71.27))),
    ("Burger", 0, 9999, "Manitowoc, Wisconsin", Some((44.09, -87.66))),
    ("Lyman-Morse", 0, 9999, "Thomaston, Maine", Some((44.08, -69.18))),
    ("Robinhood", 0, 9999, "Georgetown, Maine", Some((43.81, -69.75))),
    ("Palmer Johnson", 0, 2000, "Sturgeon Bay, Wisconsin", Some((44.83, -87.38))),
    ("Gozzard", 0, 9999, "Goderich, Ontario", Some((43.74, -81.71))),
];

const NEWPORT: (f64, f64) = (41.47, -71.33);
const BERMUDA: (f64, f64) = (32.38, -64.68);
/// Race courses: name, start, finish. The same start and finish = raced around one harbor, no line
const COURSES: &[(&str, (f64, f64), (f64, f64))] = &[
    ("Newport Bermuda Race", NEWPORT, BERMUDA),
    ("Marion to Bermuda Race", (41.69, -70.74), BERMUDA),
    ("Marblehead to Halifax Ocean Race", (42.50, -70.84), (44.63, -63.57)),
    ("NYYC Annual Regatta", NEWPORT, NEWPORT),
];

fn yard(builder: &str, year: Option<i32>) -> Option<(&'static str, Option<(f64, f64)>)> {
    let mut rows = YARDS.iter().filter(|y| builder.starts_with(y.0));
    match year {
        Some(n) => rows.find(|y| n >= y.1 && n <= y.2),
        None => rows.find(|y| y.1 == 0 && y.2 == 9999),   // year not known: only a yard that never moved
    }.map(|y| (y.3, y.4))
}

/// "NEW BERN, NC" -> "New Bern, NC"
fn port_name(s: &str) -> String {
    s.split(' ').map(|w| if w.len() == 2 && s.ends_with(w) { w.to_string() } else {
        let mut c = w.chars();
        c.next().map(|f| f.to_string() + &c.as_str().to_lowercase()).unwrap_or_default()
    }).collect::<Vec<_>>().join(" ")
}

/// What we know of her besides AIS, oldest first: built, races, home port, films
pub async fn events(conn: &mut PgConnection, hull: &str) -> Result<Vec<Event>> {
    let mut out = Vec::new();
    let b = sqlx::query("SELECT (SELECT value_text FROM core.claim WHERE entity_id = $1::uuid AND attribute = 'year_built' AND status = 'accepted' AND recorded_to IS NULL LIMIT 1),
              (SELECT p.label FROM core.relationship r JOIN core.entity p ON p.entity_id = r.to_entity WHERE r.from_entity = $1::uuid AND r.rel_type = 'hull_built_by'
                  AND r.status = 'accepted' AND r.recorded_to IS NULL ORDER BY p.label LIMIT 1),
              (SELECT d.label FROM core.relationship r JOIN core.entity d ON d.entity_id = r.to_entity WHERE r.from_entity = $1::uuid AND r.rel_type = 'instance_of_design'
                  AND r.status = 'accepted' AND r.recorded_to IS NULL ORDER BY d.label LIMIT 1)").bind(hull).fetch_one(&mut *conn).await?;
    let (year, builder, design): (Option<String>, Option<String>, Option<String>) = (b.get(0), b.get(1), b.get(2));
    if year.is_some() || builder.is_some() {
        let place = builder.as_deref().and_then(|x| yard(x, year.as_deref().and_then(|y| y.parse().ok())));
        let class = design.map(|d| format!("A {d}.")).unwrap_or_default();
        out.push(Event { kind: "built", sort: "0".into(), when: year.unwrap_or_default(),
            title: builder.map(|b| format!("Built by {b}")).unwrap_or_else(|| "Built".into()),
            text: match place { Some((t, _)) => { let mut t = t.to_string(); if t.starts_with("in ") { t.replace_range(..1, "I") } format!("{t}. {class}").trim().into() }, None => class },
            at: place.and_then(|p| p.1), ..Default::default() });
    }
    let have: bool = sqlx::query_scalar("SELECT to_regclass('gold.hull_race') IS NOT NULL AND to_regclass('gold.hull_video') IS NOT NULL").fetch_one(&mut *conn).await?;
    if have {
        let races: Vec<(String, i32)> = sqlx::query_as("SELECT DISTINCT r.race, r.year FROM gold.hull_race h JOIN bronze.race_result r USING (result_id)
                                                         WHERE h.hull_id = $1::uuid AND h.status = 'accepted' ORDER BY 2, 1").bind(hull).fetch_all(&mut *conn).await?;
        for (race, y) in races {
            let c = COURSES.iter().find(|c| c.0 == race);
            out.push(Event { kind: "race", sort: format!("{y}-06-15"), when: y.to_string(), text: match c {
                    Some(c) if c.1 == c.2 => "Raced off Newport, Rhode Island.".into(), _ => String::new() },
                at: c.map(|c| c.2), start: c.filter(|c| c.1 != c.2).map(|c| c.1), title: race, ..Default::default() });
        }
    }
    let port: Option<(String, Option<String>, Option<String>)> = sqlx::query_as("SELECT value_text, to_char(lower(valid_period), 'YYYY-MM-DD'), to_char(lower(valid_period), 'FMMonth YYYY')
              FROM core.claim WHERE entity_id = $1::uuid AND attribute = 'home_port' AND status = 'accepted' AND recorded_to IS NULL ORDER BY lower(valid_period) DESC NULLS LAST LIMIT 1")
        .bind(hull).fetch_optional(&mut *conn).await?;
    if let Some((p, sort, when)) = port {
        out.push(Event { kind: "port", sort: sort.unwrap_or_else(|| "8".into()), text: if when.is_some() { "On the U.S. Coast Guard register.".into() } else { String::new() },
            when: when.unwrap_or_default(), title: format!("Port on her papers: {}", port_name(&p)), at: PORTS.get(p.trim().to_uppercase().as_str()).copied(), ..Default::default() });
    }
    if have {
        let films: Vec<(String, String, String, Option<String>)> = sqlx::query_as("SELECT url, channel, title, to_char(published, 'FMMonth YYYY') FROM gold.hull_video
                  WHERE hull_id = $1::uuid AND status = 'accepted' ORDER BY published NULLS LAST, title").bind(hull).fetch_all(&mut *conn).await?;
        for (url, channel, title, when) in films {
            out.push(Event { kind: "film", sort: "9".into(), when: when.unwrap_or_else(|| "On film".into()), title, text: format!("{channel}, on YouTube."), url: Some(url), ..Default::default() });
        }
    }
    Ok(out)
}

/// How many kinds of thing we can tell (built, races, films, home port)
pub fn kinds(ev: &[Event]) -> usize { ev.iter().map(|e| e.kind).collect::<std::collections::HashSet<_>>().len() }

/// Boats on the public list with a story: at least two kinds, or one kind and AIS. Same counting as `kinds`
pub const KINDS_SQL: &str = "SELECT x.id, count(DISTINCT x.k)::int AS kinds, bool_or(x.k = 'race') AS raced, bool_or(x.k = 'film') AS filmed FROM (
      SELECT entity_id AS id, CASE attribute WHEN 'home_port' THEN 'port' ELSE 'built' END AS k FROM core.claim
       WHERE attribute IN ('home_port', 'year_built') AND status = 'accepted' AND recorded_to IS NULL
      UNION ALL SELECT from_entity, 'built' FROM core.relationship WHERE rel_type = 'hull_built_by' AND status = 'accepted' AND recorded_to IS NULL
      UNION ALL SELECT hull_id, 'race' FROM gold.hull_race WHERE status = 'accepted'
      UNION ALL SELECT hull_id, 'film' FROM gold.hull_video WHERE status = 'accepted') x GROUP BY 1";

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn yards_by_year_and_no_guessing() {
        assert_eq!(yard("Valiant Yachts", Some(1978)).unwrap().0, "Bellingham, Washington");
        assert!(yard("Valiant Yachts", Some(1984)).is_none() && yard("Valiant Yachts", None).is_none());
        assert_eq!(yard("Pacific Seacraft", Some(1990)), Some(("Southern California", None)));
        assert!(yard("Viking Yachts", Some(1990)).is_none() && yard("Nobody", Some(1990)).is_none());
        assert_eq!(yard("Sabre Yachts", None).unwrap().0, "Raymond, Maine");
    }
    #[test]
    fn the_ports_file_reads_whole() {
        assert_eq!(PORTS.len(), include_str!("places.tsv").lines().count());
        assert!(PORTS.values().all(|p| (-90.0..=90.0).contains(&p.0) && (-180.0..=180.0).contains(&p.1) && *p != (0.0, 0.0)));
        assert_eq!(port_name("NEW BERN, NC"), "New Bern, NC");
        assert_eq!(port_name("VANCOUVER, CANADA"), "Vancouver, Canada");
    }
}
