//! Builders and Designers directories (Claude's file; BJ, Nov 30 2026). Public pages /builders and /designers, a short
//! "today" line for a class's builders and designers, and the curator's References tab where BJ accepts the facts that
//! infra/envs/live/load_refs.sh proposes (yard status, location, website, services; designer -> class; who got the molds).
//! Public pages show ACCEPTED facts only. Builder lineage is the 'acquired' link (acquirer -> yard it took from, role
//! 'molds' / 'plans' / ...; the note holds the one-paragraph story).

use anyhow::Result;
use sqlx::{PgConnection, Row};

use crate::esc;

/// accepted values of one attribute of a party, joined
const FACT: &str = "(SELECT string_agg(DISTINCT c.value_text, '; ') FROM core.claim c WHERE c.entity_id = p.entity_id AND c.attribute = $A
                       AND c.status = 'accepted' AND c.recorded_to IS NULL)";

fn fact(attr: &str) -> String { FACT.replace("$A", &format!("'{attr}'")) }

/// A link to a website, shown by its host name ("perryboat.com")
fn site(url: &str) -> String {
    if url.is_empty() { return String::new(); }
    let host = url.split('/').nth(2).unwrap_or(url).trim_start_matches("www.");
    format!(r#"<a href="{}" target="_blank" rel="noopener">{}</a>"#, esc(url), esc(host))
}

/// The classes linked to a party, as public class links: built (design -built_by-> party) or designed (party -designed-> design)
async fn classes(conn: &mut PgConnection, party: &str, designed: bool) -> Result<String> { built_of_kind(conn, party, designed, None).await }

/// Links to classes; those we hold no boats for yet are named after the others and say so
async fn class_links(conn: &mut PgConnection, rows: &[(String, String)], by_name: bool) -> Result<String> {
    // classes the curator has set aside (admission_status rejected) are not listed
    let ids: Vec<String> = rows.iter().map(|r| r.0.clone()).collect();
    let aside: std::collections::HashSet<String> = sqlx::query_scalar("SELECT entity_id::text FROM core.claim WHERE attribute = 'admission_status' AND value_text = 'rejected'
            AND status = 'accepted' AND recorded_to IS NULL AND entity_id = ANY($1::text[]::uuid[])").bind(&ids).fetch_all(&mut *conn).await?.into_iter().collect();
    let kept: Vec<(String, String)> = rows.iter().filter(|r| !aside.contains(&r.0)).cloned().collect();
    let rows = &kept[..];
    if rows.is_empty() { return Ok(String::new()) }
    let ids: Vec<String> = rows.iter().map(|r| r.0.clone()).collect();
    let with: std::collections::HashSet<String> = sqlx::query_scalar("SELECT DISTINCT r.to_entity::text FROM core.relationship r JOIN core.entity e ON e.entity_id = r.from_entity AND e.merged_into IS NULL
          WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected' AND r.to_entity = ANY($1::text[]::uuid[])").bind(&ids).fetch_all(&mut *conn).await?.into_iter().collect();
    let link = |l: &str| format!(r#"<a href="/class/{}">{}</a>"#, crate::public::slug(l), esc(l));
    // by yard (a designer's list spans several), then A to Z (BJ Dec 9: every list alphanumeric)
    let at = crate::public::yard_and_length(conn, rows).await?;
    let mut rows = rows.to_vec();
    rows.sort_by(|a, b| { let k = |r: &(String, String)| at.get(&r.0).cloned().unwrap_or(("~".into(), 999.0)); let (x, y) = (k(a), k(b));
        crate::public::listing_order((&x.0, x.1, &a.1), (&y.0, y.1, &b.1)) });
    if by_name {   // a designer's list: the builder names as shown, A to Z, then the class A to Z within each (BJ Dec 3, Dec 9)
        let brand = |l: &str| { let w = l.split_whitespace().next().unwrap_or("").to_lowercase(); if w == "swan" { "nautor".to_string() } else { w } };
        rows.sort_by(|a, b| crate::order::natural_cmp(&brand(&a.1), &brand(&b.1)).then_with(|| crate::order::natural_cmp(&a.1, &b.1)));
    }
    let have: Vec<String> = rows.iter().filter(|r| with.contains(&r.0)).map(|r| link(&r.1)).collect();
    let none: Vec<String> = rows.iter().filter(|r| !with.contains(&r.0)).map(|r| link(&r.1)).collect();
    Ok(match (have.is_empty(), none.is_empty()) {
        (_, true) => have.join(", "),
        (true, false) => format!(r#"{} <small class="muted">(no boats on file yet)</small>"#, none.join(", ")),
        _ => format!(r#"{}. <small class="muted">No boats on file yet: {}</small>"#, have.join(", "), none.join(", ")),
    })
}

/// The same, built classes only of one kind ("sail" or "power": power = an accepted vessel_type 'power' on the class)
async fn built_of_kind(conn: &mut PgConnection, party: &str, designed: bool, kind: Option<&str>) -> Result<String> {
    if let (false, Some(k)) = (designed, kind) {
        let rows: Vec<(String, String)> = sqlx::query_as("SELECT DISTINCT d.entity_id::text, d.label FROM core.relationship r
              JOIN core.entity d ON d.entity_id = r.from_entity AND d.merged_into IS NULL
             WHERE r.to_entity = $1::uuid AND r.rel_type = 'built_by' AND r.status = 'accepted' AND r.recorded_to IS NULL AND d.entity_type = 'design'
               AND NOT gold.is_modern(d.entity_id)   -- modern versions (2000 on) are set aside for now (migration 69)
               AND (EXISTS (SELECT 1 FROM core.claim v WHERE v.entity_id = d.entity_id AND v.attribute = 'vessel_type' AND v.value_text = 'power'
                             AND v.status = 'accepted' AND v.recorded_to IS NULL)
                    OR d.label LIKE 'Nordhavn %') = ($2 = 'power')   -- Nordhavn is a power house, her motorsailer too (BJ Dec 14)
             ORDER BY 2").bind(party).bind(k).fetch_all(&mut *conn).await?;
        return Ok(class_links(conn, &rows, false).await?);
    }
    let sql = if designed {
        "SELECT d.entity_id::text, d.label FROM core.relationship r JOIN core.entity d ON d.entity_id = r.to_entity AND d.merged_into IS NULL
          WHERE r.from_entity = $1::uuid AND r.rel_type = 'designed' AND r.status = 'accepted' AND r.recorded_to IS NULL
            AND NOT gold.is_modern(d.entity_id) ORDER BY 2"
    } else {
        "SELECT DISTINCT d.entity_id::text, d.label FROM core.relationship r JOIN core.entity d ON d.entity_id = r.from_entity AND d.merged_into IS NULL
          WHERE r.to_entity = $1::uuid AND r.rel_type = 'built_by' AND r.status = 'accepted' AND r.recorded_to IS NULL
            AND d.entity_type = 'design' AND NOT gold.is_modern(d.entity_id) ORDER BY 2"
    };
    let rows: Vec<(String, String)> = sqlx::query_as(sql).bind(party).fetch_all(&mut *conn).await?;
    Ok(class_links(conn, &rows, designed).await?)
}

/// "Where did the molds go": accepted 'acquired' links touching this yard, as sentences
pub async fn stories(conn: &mut PgConnection, party: &str) -> Result<Vec<String>> {
    let rows = sqlx::query("SELECT a.label, a.entity_id::text, b.label, b.entity_id::text, coalesce(r.role, ''), coalesce(r.note, ''), coalesce(r.locator, '')
           FROM core.relationship r JOIN core.entity a ON a.entity_id = r.from_entity JOIN core.entity b ON b.entity_id = r.to_entity
          WHERE r.rel_type = 'acquired' AND r.status = 'accepted' AND r.recorded_to IS NULL AND $1::uuid IN (r.from_entity, r.to_entity)
          ORDER BY 1, 3").bind(party).fetch_all(&mut *conn).await?;
    Ok(rows.iter().map(|r| {
        let (to, to_id, from, from_id, what, story, src): (String, String, String, String, String, String, String) =
            (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4), r.get(5), r.get(6));
        let text = if !story.is_empty() { esc(&story) } else { format!("{} took over the {} of {}.", esc(&to), esc(&what), esc(&from)) };
        let src = if src.is_empty() { String::new() } else { format!(r#" <small class="muted">({})</small>"#, site(&src)) };
        format!(r##"<li>{text}{src} <small class="muted"><a href="/builders#b-{from_id}">{}</a> → <a href="/builders#b-{to_id}">{}</a></small></li>"##,
            esc(&from), esc(&to))
    }).collect())
}

/// Power yards on /builders for their own sake: (anchor, name as in editorial/builders.md, place, website). No class of theirs is on
/// file, and all are in business. One yard, one entry (BJ Dec 15 2026: Riva first, then Chris-Craft; Gar Wood, Lyman and Hacker to follow).
const POWER_YARDS: &[(&str, &str, &str, &str)] = &[("riva", "Riva", "Sarnico, Italy", "https://www.riva-yacht.com"),
    ("chris-craft", "Chris-Craft", "Founded at Algonac, Michigan", "https://www.chriscraft.com"),
    // the Carolina sport fisherman yards (BJ Dec 16 2026); their story is /guide/carolina-sportfishermen
    ("scarborough", "Scarborough Boatworks", "Wanchese, North Carolina", "https://www.scarboroughboatworks.com"),
    ("jarrett-bay", "Jarrett Bay Boatworks", "North Carolina", "https://www.jarrettbay.com"),
    ("paul-mann", "Paul Mann Custom Boats", "Manns Harbor, North Carolina", "https://www.paulmanncustomboats.com"),
    ("spencer", "Spencer Yachts", "Wanchese, North Carolina", "https://www.spenceryachtsinc.com"),
    ("bayliss", "Bayliss Boatworks", "Wanchese, North Carolina", "https://www.baylissboatworks.com")];

/// Public /builders?kind=sail|power: every yard with an accepted builder role or an accepted class it built, on a Sail or a
/// Power tab (BJ Dec 2: sorted by sail and power, but many yards build both). A yard that builds both is on each tab with only
/// that tab's classes; a yard with no class on file goes on Power when it is a power-only builder (ref.power_builder), else Sail.
pub async fn builders(conn: &mut PgConnection, kind: &str) -> Result<String> {
    let kind = if kind == "power" { "power" } else { "sail" };
    let rows = sqlx::query(sqlx::AssertSqlSafe(format!(
        "SELECT * FROM (SELECT p.entity_id::text AS id, p.label, coalesce({}, '') AS status, coalesce({}, ''), coalesce({}, ''), coalesce({}, '')
           FROM core.entity p
          WHERE p.entity_type = 'party' AND p.merged_into IS NULL
            AND (EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = p.entity_id AND c.attribute = 'party_role' AND c.value_text = 'builder'
                          AND c.status = 'accepted' AND c.recorded_to IS NULL)
              OR EXISTS (SELECT 1 FROM core.relationship r WHERE r.to_entity = p.entity_id AND r.rel_type = 'built_by' AND r.status = 'accepted' AND r.recorded_to IS NULL))
          ) x ORDER BY status <> 'active', label",
        fact("party_status"), fact("location"), fact("website"), fact("service_specialty"))))
        .fetch_all(&mut *conn).await?;
    let mut h = String::from(r#"<article class="report"><p class="kicker">Pedigreed Yacht Guide</p><h1>The builders</h1>
<p class="lede">The yards behind the classes: the ones still building and servicing their boats, and the ones that closed, with where their
molds and plans went. An owner of an older boat often needs exactly this: who can still work on her, and who holds her drawings.</p>
<h2>The Sweet Water Seas</h2><p>Tartan, Kanter, Gozzard, C&amp;C, Whitby, Palmer Johnson and Burger all built on the Great Lakes, and yet their story is bound up with the New England boats:
the same designers drew for both. <a href="/builders/great-lakes">Read about the Great Lakes builders →</a></p>
<h2>Wood, glue and an iceboat</h2><p>Many of the finest wooden hulls built today are cold-molded: thin layers of wood glued into one solid shell, with no seams to leak. Three brothers in Michigan who wanted a better iceboat had a lot to do with that.
<a href="/west">Read about WEST →</a></p>
<h2 id="finns">Why the Finns are here</h2><p>This is mostly a New England collection, so why Swan and Baltic? The curator's answer: the same blue water character, and the same design pedigree.</p>
<p>Fifteen of the Swan classes on file here, the 36, 41, 44, 47 and 65 among them, came off the boards at Sparkman &amp; Stephens, the New York office that also drew for Hinckley, Morris and Tartan. Baltic was started by men who left the Swan yard, and its first boats were drawn by C&amp;C of Ontario.</p>
<p>They were built to go offshore and come home again, and that's the test for every sailboat here. Where she was built comes second.</p>"#);
    // a yard we have no status for is never listed as closed (BJ Dec 12: Gozzard is very much in business)
    let (mut open, mut closed, mut unknown) = (String::new(), String::new(), String::new());
    let mut rows: Vec<(String, String, String, String, String, String)> = rows.iter().map(|r| (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4), r.get(5))).collect();
    if kind == "power" {
        for (anchor, name, place, web) in POWER_YARDS {
            if !rows.iter().any(|r| r.1 == *name) { rows.push((anchor.to_string(), name.to_string(), "active".into(), place.to_string(), web.to_string(), String::new())); }
        }
    }
    rows.sort_by(|a, b| crate::order::natural_cmp(&a.1, &b.1));   // A to Z, numbers by value (BJ Dec 9)
    for (id, name, status, loc, web, svc) in rows {
        if POWER_YARDS.iter().any(|y| y.0 == id) {
            open += &format!(r#"<section class="dir" id="b-{id}"><h3>{}</h3><p class="muted">Still in business · {}</p>{}<p><b>Further reading</b></p><ul>{}</ul><p><b>Website:</b> {}</p></section>"#,
                esc(&name), esc(&loc), crate::editorial::builder_bio(&name), crate::editorial::reading(&name), site(&web));
            continue;
        }
        let built = built_of_kind(conn, &id, false, Some(kind)).await?;
        if built.is_empty() {
            let any = classes(conn, &id, false).await?;
            let power_only: bool = sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM ref.power_builder b WHERE $1 ILIKE b.spelling::text || '%')")
                .bind(&name).fetch_one(&mut *conn).await?;
            if !any.is_empty() || power_only != (kind == "power") { continue; }
        }
        let st = stories(conn, &id).await?;
        let logo = crate::images::mark(conn, &id, "logo", &name, 90).await?;
        let mut card = format!(r#"<section class="dir" id="b-{id}">{logo}<h3>{}</h3><p class="muted">{}{}</p>"#, esc(&name),
            match status.as_str() { "active" => "Still in business", "defunct" => "Closed", _ => "Today's status not checked yet" },
            if loc.is_empty() { String::new() } else { format!(" · {}", esc(&loc)) });
        card += &crate::editorial::builder_bio(&name);
        if name == "Sabre Yachts" && kind == "sail" {   // BJ Dec 14
            card += "<p>Sabre made her name in sailboats. Today she builds only power boats.</p>";
        }
        let read = crate::editorial::reading(&name);   // the yard's further-reading links (editorial/reading.csv)
        if !read.is_empty() { card += &format!(r#"<p><b>Further reading</b></p><ul>{read}</ul>"#); }
        if crate::services::takes_boats_back(&name) {   // BJ Dec 15 2026
            card += r#"<p><b>Refits:</b> this yard does refit work. See <a href="/services#back-to-the-builder">Back to the builder</a>.</p>"#;
        }
        if !svc.is_empty() { card += &format!("<p><b>Today:</b> {}</p>", esc(&svc.replace(';', ","))); }
        if !web.is_empty() { card += &format!("<p><b>Website:</b> {}</p>", site(&web)); }
        if !built.is_empty() { card += &format!("<p><b>Classes on file:</b> {built}</p>"); }
        if name == "Nordhavn" {   // the trawlers are filed under the yard that built them for her
            let by: Vec<(String, String)> = sqlx::query_as("SELECT DISTINCT d.entity_id::text, d.label FROM core.relationship r
                  JOIN core.entity d ON d.entity_id = r.from_entity AND d.merged_into IS NULL AND d.label LIKE 'Nordhavn %'
                  JOIN core.entity y ON y.entity_id = r.to_entity AND y.label = 'Ta Shing'
                 WHERE r.rel_type = 'built_by' AND r.status = 'accepted' AND r.recorded_to IS NULL AND NOT gold.is_modern(d.entity_id) ORDER BY 2").fetch_all(&mut *conn).await?;
            if !by.is_empty() { card += &format!("<p><b>Built for Nordhavn by Ta Shing:</b> {}</p>", class_links(conn, &by, false).await?); }
        }
        let drew = classes(conn, &id, true).await?;   // a yard that also drew boats for others: C&C and the Baltic 39 (BJ Dec 12)
        if !drew.is_empty() { card += &format!("<p><b>Designed for other yards:</b> {drew}</p>"); }
        card += &brochures(conn, &id).await?;
        card += &crate::videos::entity_block(conn, &id).await?;
        if !st.is_empty() { card += &format!("<p><b>Where the molds and plans went</b></p><ul>{}</ul>", st.join("")); }
        card += "</section>";
        match status.as_str() { "active" => open += &card, "defunct" => closed += &card, _ => unknown += &card }
    }
    h += DIR_CSS;
    h += &format!(r#"<p class="tabs">{}</p>"#, [("sail", "Sail builders"), ("power", "Power builders")].iter().map(|(k, t)|
        if *k == kind { format!("<b>{t}</b>") } else { format!(r#"<a href="/builders?kind={k}">{t}</a>"#) }).collect::<Vec<_>>().join(" · "));
    h += &format!("<h2>Still in business</h2>{}", if open.is_empty() { "<p class=\"muted\">None on file yet.</p>".into() } else { open });
    if !unknown.is_empty() { h += &format!("<h2>More yards</h2>{unknown}"); }
    if !closed.is_empty() { h += &format!("<h2>Closed</h2>{closed}"); }
    h += r#"<p class="foot">Facts are cited to their sources and accepted by our curator. Corrections are welcome.</p></article>"#;
    Ok(h)
}

/// The yard's own brochures (BJ Dec 13 2026): a class picture that also carries the yard (party_id). The cover shows here, and opens the
/// class page, where the rest of the brochure is.
async fn brochures(conn: &mut PgConnection, party: &str) -> Result<String> {
    let rows: Vec<(i64, String)> = sqlx::query_as("SELECT i.image_id, d.label
            FROM bronze.image i JOIN core.entity d ON d.entity_id = i.design_id AND d.merged_into IS NULL
           WHERE i.status = 'accepted' AND i.party_id::text = $1 AND i.depicts = 'sistership' ORDER BY d.label, i.sort, i.image_id LIMIT 12")
        .bind(party).fetch_all(&mut *conn).await?;
    if rows.is_empty() { return Ok(String::new()) }
    Ok(format!(r#"<p><b>From the yard's own brochures</b></p><div class="brochures">{}</div>"#, rows.iter().map(|(id, name)|
        format!(r#"<a href="/class/{slug}"><img src="/img/{id}" alt="{n} brochure" loading="lazy"><span>{n}</span></a>"#, n = esc(name), slug = crate::public::slug(name))).collect::<String>()))
}

/// Designers on /designers for their own sake: (anchor, name as in editorial/designers.md). No class of theirs is on file.
const HISTORIC: &[(&str, &str)] = &[("starling-burgess", "W. Starling Burgess"), ("bill-lapworth", "Bill Lapworth"), ("jim-taylor", "Jim Taylor"), ("bruce-king", "Bruce King"), ("philip-rhodes", "Philip L. Rhodes"), ("doug-peterson", "Doug Peterson"), ("william-fife", "William Fife"), ("nathanael-herreshoff", "Nathanael Herreshoff"), ("hoek", "Hoek Design")];

/// Public /designers: every designer with an accepted role or an accepted class they designed
pub async fn designers(conn: &mut PgConnection) -> Result<String> {
    let rows = sqlx::query(sqlx::AssertSqlSafe(format!(
        "SELECT p.entity_id::text, p.label, coalesce({}, ''),
                coalesce((SELECT c.note FROM core.claim c WHERE c.entity_id = p.entity_id AND c.attribute = 'website' AND c.status = 'accepted'
                           AND c.recorded_to IS NULL LIMIT 1), '')
           FROM core.entity p
          WHERE p.entity_type = 'party' AND p.merged_into IS NULL
            AND (EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = p.entity_id AND c.attribute = 'party_role' AND c.value_text = 'naval_architect'
                          AND c.status = 'accepted' AND c.recorded_to IS NULL)
              OR EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = p.entity_id AND r.rel_type = 'designed' AND r.status = 'accepted' AND r.recorded_to IS NULL))
          ORDER BY p.label", fact("website"))))
        .fetch_all(&mut *conn).await?;
    let mut rows: Vec<(String, String, String, String)> = rows.iter().map(|r| (r.get(0), r.get(1), r.get(2), r.get(3))).collect();
    for (anchor, name) in HISTORIC {   // a great name with a write-up but no class on file (BJ Dec 14: Starling Burgess)
        if !rows.iter().any(|r| r.1 == *name) { rows.push((anchor.to_string(), name.to_string(), String::new(), String::new())); }
    }
    rows.sort_by(|a, b| surname_key(&a.1).cmp(&surname_key(&b.1)).then_with(|| crate::order::natural_cmp(&a.1, &b.1)));   // BJ Dec 3: by last name; then A to Z
    let mut h = String::from(r#"<article class="report"><p class="kicker">Pedigreed Yacht Guide</p><h1>The designers</h1>
<p class="lede">The naval architects behind the classes, with the boats of theirs we keep, and where to read more about their work.</p>
<p>Designers draw the boats. For the people who sailed them hardest, see <a href="/luminaries">Luminaries of American yachting →</a></p>"#);
    h += DIR_CSS;
    for (id, name, web, note) in rows {
        if HISTORIC.iter().any(|x| x.0 == id) {
            // their portrait, if one is on the stock list as a "portrait" titled with their name (BJ Dec 15: Burgess)
            let portrait = stock_portrait(&name);
            let art = designer_art(&name);
            h += &format!(r#"<section class="dir" id="d-{id}">{portrait}<h3 style="font-size:1em">{}</h3>{}{art}</section>"#, esc(&name), crate::videos::fill_films(&crate::editorial::bio(&name)));
            continue;
        }
        let designed = classes(conn, &id, true).await?;
        let bio = crate::videos::fill_films(&crate::editorial::bio(&name));
        let read = crate::editorial::reading(&name);
        let mut portrait = crate::images::mark(conn, &id, "portrait", &name, 220).await?;
        if portrait.is_empty() { portrait = stock_portrait(&name); }   // BJ Dec 28 2026: a portrait from the stock list, as for Burgess
        let art = designer_art(&name);   // BJ Dec 28 2026: pictures of their work for every designer, several for S&S
        let art = art + &crate::images::designer_work(conn, &id, esc).await?;   // BJ Dec 31 2026: moved here off the class pages
        let vids = crate::videos::entity_block(conn, &id).await?;
        h += &format!(r#"<section class="dir" id="d-{id}">{portrait}<h3 style="font-size:1em">{}</h3>{}{}{}{}{art}{vids}</section>"#, esc(&name),
            if !bio.is_empty() { bio } else if note.is_empty() { String::new() } else { format!("<p>{}</p>", esc(&note)) },
            if web.is_empty() { String::new() } else { format!("<p><b>More:</b> {}</p>", site(web.split("; ").next().unwrap_or(""))) },
            if designed.is_empty() { String::new() } else { format!("<p><b>Classes on file:</b> {designed}</p>") },
            if read.is_empty() { String::new() } else { format!("<p><b>Further reading:</b></p><ul>{read}</ul>") });
    }
    h += r#"<p class="foot">Designers' write-ups and drawings belong to them; we link to them rather than copy them.</p></article>"#;
    Ok(h)
}

const DIR_CSS: &str = r#"<style>.dir::after{content:"";display:block;clear:both}.dir img.mark{float:right;margin:4px 0 8px 16px;border-radius:4px}.dir{border-top:1px solid var(--line);padding:10px 0 4px}.dir h3{margin:0 0 2px}.dir p{margin:4px 0}.dir ul{margin:4px 0 8px 18px}.brochures{display:flex;flex-wrap:wrap;gap:14px;margin:6px 0 10px}.brochures a{width:150px;max-width:44%;font-size:.9em}.brochures img{width:100%;height:auto;display:block;border-radius:4px;margin-bottom:3px}</style>"#;

/// Sort key for a designer: the family name. "Bill Tripp Jr." -> tripp, "Ted Hood Design Group" -> hood, "G. H. Stadel & Son" -> stadel,
/// "McCurdy & Rhodes" -> mccurdy (a partnership goes by its first name), "Van de Stadt" -> stadt.
pub fn surname_key(label: &str) -> String {
    match label { "Stephens Waring Yacht Design" => return "stephens".into(), "C. Raymond Hunt Associates" => return "hunt".into(), _ => {} }
    let mut s = label.trim().to_string();
    for tail in [" Design Group", " Yacht Design", " Design", " & Son", " Jr.", " Jr", " Sr."] {
        if let Some(x) = s.strip_suffix(tail) { s = x.to_string(); }
    }
    let s = s.split('&').next().unwrap_or("").trim();
    s.split_whitespace().last().unwrap_or("").to_lowercase()
}

/// For a class page: each builder's status today and the molds stories, one table row each (empty when nothing accepted)
pub async fn class_rows(conn: &mut PgConnection, design: &str, builder_names: &[String]) -> Result<String> {
    let ids: Vec<(String, String, String, String)> = sqlx::query_as(sqlx::AssertSqlSafe(format!(
        "SELECT DISTINCT p.entity_id::text, p.label, coalesce({}, ''), coalesce({}, '') FROM core.entity p
          WHERE p.entity_type = 'party' AND p.merged_into IS NULL
            AND (p.label = ANY($2) OR p.entity_id IN (SELECT r.to_entity FROM core.relationship r WHERE r.from_entity = $1::uuid
                   AND r.rel_type = 'built_by' AND r.status = 'accepted' AND r.recorded_to IS NULL))
          ORDER BY 2", fact("party_status"), fact("website"))))
        .bind(design).bind(builder_names).fetch_all(&mut *conn).await?;
    let mut today = Vec::new();
    let mut st = Vec::new();
    for (id, name, status, web) in &ids {
        match status.as_str() {
            "active" => today.push(format!(r##"<a href="/builders#b-{id}">{}</a> is still in business{}"##, esc(name),
                if web.is_empty() { String::new() } else { format!(" · {}", site(web.split("; ").next().unwrap_or(""))) })),
            "defunct" => today.push(format!(r##"<a href="/builders#b-{id}">{}</a> has closed"##, esc(name))),
            _ => {}
        }
        st.extend(stories(conn, id).await?);
    }
    let mut h = String::new();
    if !today.is_empty() { h += &format!("<tr><th>Builder today</th><td>{}</td></tr>", today.join("<br>")); }
    if !st.is_empty() { h += &format!("<tr><th>Molds and plans</th><td><ul style=\"margin:0 0 0 16px\">{}</ul></td></tr>", st.join("")); }
    Ok(h)
}

/// Curator: the References tab. Proposed reference facts on builders/designers and proposed designer/builder/lineage links.
pub async fn review(conn: &mut PgConnection) -> Result<String> {
    let facts = sqlx::query("SELECT c.claim_id, p.label, c.attribute, c.value_text, c.asserted_by, coalesce(c.note, ''), coalesce(c.locator, '')
           FROM core.claim c JOIN core.entity p ON p.entity_id = c.entity_id AND p.entity_type = 'party'
          WHERE c.asserted_by LIKE 'reference:%' AND c.status = 'proposed' AND c.recorded_to IS NULL ORDER BY p.label, c.attribute")
        .fetch_all(&mut *conn).await?;
    let links = sqlx::query("SELECT r.rel_id, f.label, r.rel_type, t.label, coalesce(r.role, ''), r.asserted_by, coalesce(r.note, ''), coalesce(r.locator, '')
           FROM core.relationship r JOIN core.entity f ON f.entity_id = r.from_entity JOIN core.entity t ON t.entity_id = r.to_entity
          WHERE r.asserted_by LIKE 'reference:%' AND r.status = 'proposed' AND r.recorded_to IS NULL ORDER BY r.rel_type, f.label, t.label")
        .fetch_all(&mut *conn).await?;
    let mut h = format!(r#"<h2>References</h2><p class="muted">{} facts and {} links proposed from the builder and designer references
(data/builders.csv, data/reference/, data/builder_lineage.csv; loaded with load_refs.sh). <b>reference:draft</b> rows are Claude's
first draft from memory: check them. Accepted ones appear on the public <a href="/builders" target="_blank">Builders</a> and
<a href="/designers" target="_blank">Designers</a> pages and on class pages.</p><div id="refs" data-scope>"#, facts.len(), links.len());
    h += &crate::bulk_bar("refs", &[
        ("Accept selected", "/references-bulk/accepted".into(), "ok", ""),
        ("Reject selected", "/references-bulk/rejected".into(), "no", "Reject the selected facts?"),
    ], "");
    h += "<table><tr><th></th><th>Who</th><th>Fact</th><th>Value</th><th>Source</th></tr>";
    for r in &links {
        let (id, f, ty, t, role, by, note, loc): (i64, String, String, String, String, String, String, String) =
            (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4), r.get(5), r.get(6), r.get(7));
        let what = match ty.as_str() { "designed" => "designed".to_string(), "built_by" => "built by".into(),
            "acquired" => format!("took the {role} of"), o => o.replace('_', " ") };
        h += &format!(r#"<tr><td><input type="checkbox" class="pick" value="rel:{id}" onchange="nalaCount('#refs')"></td><td>{}</td><td>{}</td><td>{}<br><small class="muted">{}</small></td><td><small>{}{}</small></td></tr>"#,
            esc(&f), esc(&what), esc(&t), esc(&note), esc(&by), if loc.is_empty() { String::new() } else { format!("<br>{}", site(&loc)) });
    }
    for r in &facts {
        let (id, p, a, v, by, note, loc): (i64, String, String, String, String, String, String) =
            (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4), r.get(5), r.get(6));
        h += &format!(r#"<tr><td><input type="checkbox" class="pick" value="claim:{id}" onchange="nalaCount('#refs')"></td><td>{}</td><td>{}</td><td>{}<br><small class="muted">{}</small></td><td><small>{}{}</small></td></tr>"#,
            esc(&p), esc(&crate::friendly(&a)), esc(&v), esc(&note), esc(&by), if loc.is_empty() { String::new() } else { format!("<br>{}", site(&loc)) });
    }
    Ok(h + "</table></div>")
}

#[cfg(test)]
mod surname_tests {
    #[test]
    fn by_last_name() {
        let mut v = vec!["Bill Tripp Jr.", "Chuck Paine", "Fontaine Design Group", "G. H. Stadel & Son", "McCurdy & Rhodes", "Ron Holland",
            "Sparkman & Stephens", "Stephens Waring Yacht Design", "Ted Hood Design Group", "Van de Stadt", "Vince Lazzara",
            "Richard C. Lazzara", "Wilho Aarnipalo"];
        v.sort_by_key(|l| (super::surname_key(l), l.to_string()));
        assert_eq!(v, ["Wilho Aarnipalo", "Fontaine Design Group", "Ron Holland", "Ted Hood Design Group", "Richard C. Lazzara", "Vince Lazzara",
            "McCurdy & Rhodes", "Chuck Paine", "Sparkman & Stephens", "G. H. Stadel & Son", "Van de Stadt", "Stephens Waring Yacht Design",
            "Bill Tripp Jr."]);
    }
}

/// A designer's portrait from the stock list: use "portrait", titled with their name (BJ Dec 15 2026: Burgess)
fn stock_portrait(name: &str) -> String {
    crate::stock::list().into_iter().find(|a| a.use_ == "portrait" && a.title == name)
        .map(|a| format!(r#"<img class="mark portrait" src="/stock/{}" alt="{}" title="{}" style="max-height:220px;max-width:220px">"#, a.file, esc(name), esc(&a.licence)))
        .unwrap_or_default()
}

/// Pictures of a designer's work: stock "designer-art" titled with their name, in the stock list's order; the author field is the
/// caption, the credit goes under it. One is shown full width; two or more as a row of pictures (BJ Dec 28 2026: several for S&S).
fn designer_art(name: &str) -> String {
    let art: Vec<_> = crate::stock::list().into_iter().filter(|a| a.use_ == "designer-art" && a.title == name).collect();
    let fig = |a: &crate::stock::Art| format!(r#"<figure style="margin:0"><img src="/stock/{}" alt="{}" title="{}" loading="lazy" style="width:100%;height:auto"><figcaption>{}</figcaption></figure>"#,
        a.file, esc(&a.author), esc(&a.licence), esc(&a.author));
    match art.len() {
        0 => String::new(),
        1 => format!(r#"<div style="margin:1em 0">{}</div>"#, fig(&art[0])),
        _ => format!(r#"<div style="display:grid;grid-template-columns:repeat(auto-fill,minmax(220px,1fr));gap:12px;margin:1em 0">{}</div>"#, art.iter().map(fig).collect::<String>()),
    }
}

#[cfg(test)]
mod hunt_art_tests {
    #[test]
    fn ray_hunt_has_pictures_of_his_boats() {   // BJ Dec 29 2026: no free portrait of him, so two of his designs
        let art = super::designer_art("C. Raymond Hunt Associates");
        assert!(art.contains("/stock/hunt-international-110.jpg") && art.contains("/stock/hunt-boston-whaler-13-1965.jpg"));
        assert!(art.contains("Photo: Mfife") && art.contains("Photo: Joe Ross"));
    }
}

#[cfg(test)]
mod hoek_tests {
    #[test]
    fn hoek_is_on_the_designers_page() {   // BJ Dec 29 2026: "do we have Hoek as a designer? we need to"
        assert!(super::HISTORIC.iter().any(|x| x.1 == "Hoek Design"));
        assert_eq!(super::surname_key("Hoek Design"), "hoek");
        let bio = crate::videos::fill_films(&crate::editorial::bio("Hoek Design"));
        assert!(bio.contains("Edam") && bio.contains("etyFbr-PcaQ"));
    }
}
