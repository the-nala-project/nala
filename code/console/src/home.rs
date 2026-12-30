//! The home page's working parts (BJ Dec 28 2026: "sharpen it and make it more intriguing"; Traffic showed people
//! rarely went past the home page). A find-your-boat box, a picture strip of the boats of the era (no crops: each
//! picture whole, all one height), a boat with a story that changes each week, three Tall Sea Tales, and the
//! numbers. The history essay moved, whole and unchanged, to /story with the 1897 schooner picture.

use anyhow::Result;
use sqlx::{PgConnection, Row};

use crate::esc;

/// The strip, left to right, with what each picture links to (a search, so a renamed class never breaks the link)
const STRIP: &[(&str, &str, &str)] = &[
    ("hinckley-bermuda-40-yawl.jpg", "Hinckley Bermuda 40", "Bermuda 40"),
    ("swan-36-finola-2013.jpg", "Swan 36", "Swan 36"),
    ("dorade-1930-ss-yawl.jpg", "Dorade, S&S yawl", "Sparkman"),
    ("swan-65-desperado-2011.jpg", "Swan 65", "Swan 65"),
    ("tartan-34c.jpg", "Tartan 34 C", "Tartan 34"),
];

/// The six Tall Sea Tales on the home page (their titles and blurbs come from tall_sea_tales.md)
// BJ Dec 28 2026: six, two even rows of three: added the S&S duck boats, Ranger 1937 and Who yah got?
const TALES: &[&str] = &["/guide/where-dreams-meet-heartbreak", "/guide/refitting-a-classic", "/guide/dunkirk-little-ships",
    "/designers#d-061a8577-236a-4b1f-aadc-e08c237e24fe", "/guide/ranger-1937", "/guide/who-yah-got"];

fn q(s: &str) -> String { s.bytes().map(|b| if b.is_ascii_alphanumeric() { (b as char).to_string() } else { format!("%{b:02X}") }).collect() }

/// The find box (home page top, and the results page)
pub fn find_box(value: &str) -> String {
    format!(r#"<form class="findbox" action="/find" method="get" role="search"><label for="findq">Find a boat</label>
<input id="findq" name="q" value="{}" placeholder="Boat name, class or hull number (e.g. Albireo, Swan 411, Bermuda 40 #112)" autocomplete="off">
<button type="submit">Find</button></form>"#, esc(value))
}

/// The picture strip: every picture whole, the row one height (flex grows each by its own shape), credits below
pub fn strip() -> String {
    let arts = crate::stock::list();
    let mut figs = String::new();
    let mut credits = Vec::new();
    for (file, label, search) in STRIP {
        let Some(a) = arts.iter().find(|a| a.file == *file) else { continue };
        let (w, h) = image_size(file).unwrap_or((4, 3));
        figs += &format!(r#"<a class="pic" style="flex:{w} 1 0" href="/find?q={}"><img src="/stock/{}" alt="{}" width="{w}" height="{h}" loading="eager"><span>{}</span></a>"#,
            q(search), esc(file), esc(&a.title), esc(label));
        credits.push(format!(r#"<a href="{}" target="_blank" rel="noopener">{}</a> ({}, {})"#, esc(&a.source), esc(&a.title), esc(if a.author.is_empty() { "Credit pending" } else { &a.author }), esc(&a.licence)));
    }
    if figs.is_empty() { return String::new() }
    format!(r#"<div class="homestrip">{figs}</div><p class="stripcredit">Photos: {}</p>"#, credits.join(" · "))
}

/// Width and height of a JPEG in the stock folder, read from its header (so the strip lays out before the pictures load)
fn image_size(file: &str) -> Option<(u32, u32)> {
    let b = crate::stock::file(file).ok()?;
    let mut i = 2;
    while i + 9 < b.len() {
        if b[i] != 0xFF { return None }
        let m = b[i + 1];
        let len = u16::from_be_bytes([b[i + 2], b[i + 3]]) as usize;
        if (0xC0..=0xC3).contains(&m) { return Some((u16::from_be_bytes([b[i + 7], b[i + 8]]) as u32, u16::from_be_bytes([b[i + 5], b[i + 6]]) as u32)) }
        i += 2 + len;
    }
    None
}

/// The 1897 schooner at the very top, centered, the strip's height (BJ Dec 28 2026: "same size as the other picts")
pub fn top_picture() -> String {
    let arts = crate::stock::list();
    let Some(a) = arts.iter().find(|a| a.file == crate::stock::HOME_PICTURE) else { return String::new() };
    let (w, h) = image_size(&a.file).unwrap_or((2400, 1915));
    format!(r#"<figure class="hometop" style="--ar:{:.4}"><img src="/stock/{}" alt="{}" width="{w}" height="{h}"><figcaption>{} · <a href="{}" target="_blank" rel="noopener">{}</a> · {}</figcaption></figure>"#,
        w as f64 / h as f64, esc(&a.file), esc(&a.title), esc(&a.title), esc(&a.source), esc(if a.author.is_empty() { "Credit pending" } else { &a.author }), esc(&a.licence))
}

/// The numbers line: hulls, classes, films
pub async fn numbers(conn: &mut PgConnection) -> Result<String> {
    let r = sqlx::query("SELECT coalesce(sum(hulls_on_file), 0)::bigint, count(*) FILTER (WHERE hulls_on_file > 0) FROM gold.design_production").fetch_one(&mut *conn).await?;
    let (hulls, classes): (i64, i64) = (r.get(0), r.get(1));
    let films: i64 = sqlx::query_scalar("SELECT (SELECT count(*) FROM gold.hull_video WHERE status = 'accepted')
        + CASE WHEN to_regclass('gold.entity_video') IS NULL THEN 0 ELSE (SELECT count(*) FROM gold.entity_video) END").fetch_one(&mut *conn).await.unwrap_or(0);
    let n = |v: i64| { let s = v.to_string(); let mut o = String::new(); for (k, c) in s.chars().enumerate() { if k > 0 && (s.len() - k) % 3 == 0 { o.push(',') } o.push(c) } o };
    Ok(format!(r#"<div class="homenums"><span><b>{}</b> hulls on file</span><span><b>{}</b> classes</span><span><b>{}</b> films</span><span>every fact with its source</span></div>"#,
        n(hulls), n(classes), n(films)))
}

/// Name, year, class and hull number of a hull, for the boat of the week and the find results
const HULL_FACTS: &str = "(SELECT c.value_text FROM core.claim c WHERE c.entity_id = h.entity_id AND c.attribute = 'name' AND c.status = 'accepted' AND c.recorded_to IS NULL ORDER BY c.accepted_at DESC NULLS LAST LIMIT 1) AS name,
    (SELECT c.value_num::int FROM core.claim c WHERE c.entity_id = h.entity_id AND c.attribute = 'year_built' AND c.status = 'accepted' AND c.recorded_to IS NULL ORDER BY c.accepted_at DESC NULLS LAST LIMIT 1) AS year,
    (SELECT d.label FROM core.relationship r JOIN core.entity d ON d.entity_id = r.to_entity WHERE r.from_entity = h.entity_id AND r.rel_type = 'instance_of_design' LIMIT 1) AS class,
    (SELECT coalesce(c.value_text, c.value_num::int::text) FROM core.claim c WHERE c.entity_id = h.entity_id AND c.attribute = 'hull_no' AND c.status = 'accepted' AND c.recorded_to IS NULL LIMIT 1) AS hull_no";

fn describe(name: Option<&str>, year: Option<i32>, class: Option<&str>, hull_no: Option<&str>) -> String {
    let mut s = String::new();
    if let Some(y) = year { s += &format!("{y} ") }
    s += class.unwrap_or("classic yacht");
    if let Some(n) = hull_no.filter(|n| !n.trim().is_empty()) { s += &format!(", hull {}", n.trim_start_matches('#')) }
    match name.filter(|n| !n.trim().is_empty() && *n != "?") { Some(n) => format!("{}, a {s}", n.to_uppercase()), None => format!("A {s}") }
}

fn youtube_id(url: &str) -> Option<&str> {
    url.split_once("v=").map(|(_, id)| id).or_else(|| url.split_once("youtu.be/").map(|(_, id)| id)).map(|id| &id[..id.len().min(11)])
}

/// The film's title names the boat or the first word of her class (her builder): "Wild Goose, Shannon 43" fits WILD GOOSE, a Shannon 43;
/// "Alden Caravelle 42 - Walkthrough" does not fit a Hinckley Sou'wester 42
fn film_fits(title: &str, name: Option<&str>, class: Option<&str>) -> bool {
    let t = title.to_lowercase();
    let builder = class.and_then(|c| c.split_whitespace().next()).map(|w| w.to_lowercase());
    name.is_some_and(|n| n.len() > 2 && t.contains(&n.to_lowercase())) || builder.is_some_and(|b| b.len() > 2 && t.contains(&b))
}

/// The boat with a story, chosen by BJ: (picture in stock, name line, two sentences, page). None = back to the weekly pick.
const COVER_GIRL: Option<(&str, &str, &str, &str)> = Some(("mame-tartan-41-dockside.jpg", "MAME, a 1974 Tartan 41",
    "Her first owner had owned two Hinckleys and wanted his next boat as good or better. He bought a bare Tartan hull, finished her on Lake Champlain, had Sparkman & Stephens redraw her keel and rudder, and took her to 4th in class in the Bermuda Race.",
    "/guide/mame"));

fn cover_girl((pic, name, words, page): (&str, &str, &str, &str)) -> String {
    format!(r#"<section class="weekboat"><p class="kicker">A boat with a story · the curator's pick</p><a class="thumb" href="{page}"><img src="/stock/{}" alt="{}" loading="lazy"></a><div><h2><a href="{page}">{}</a></h2><p>{}</p><p><a href="{page}"><b>Read her story →</b></a> <span class="muted">her papers, her racing, and the boat she is today.</span></p></div></section>"#,
        esc(pic), esc(name), esc(name), esc(words))
}

/// A boat with a story: one named hull with a film, a different one each week (the same all week for everyone)
pub async fn boat_of_the_week(conn: &mut PgConnection) -> Result<String> {
    // BJ Dec 30 2026: "She is our next 'cover girl'... move annabelle over and feature Mame." The weekly pick waits while a cover girl is set.
    if let Some(c) = COVER_GIRL { return Ok(cover_girl(c)) }
    let row = sqlx::query(sqlx::AssertSqlSafe(format!("SELECT h.entity_id::text, v.url, v.channel, v.title, {HULL_FACTS}
          FROM gold.hull_video v JOIN core.entity h ON h.entity_id = v.hull_id AND h.merged_into IS NULL
         WHERE v.status = 'accepted' AND v.url LIKE '%youtu%'
           AND EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = h.entity_id AND c.attribute = 'name' AND c.status = 'accepted' AND c.recorded_to IS NULL AND c.value_text <> '?')
         ORDER BY md5(h.entity_id::text || to_char(now() AT TIME ZONE 'America/New_York', 'IYYY-IW')) LIMIT 40")))
        .fetch_all(&mut *conn).await?;
    // only a film whose title names her or her builder (BJ Dec 28 2026: an Alden Caravelle 42 film was shown as a Hinckley Sou'wester 42)
    let Some(r) = row.into_iter().find(|r| film_fits(&r.get::<String, _>(3), r.get::<Option<String>, _>(4).as_deref(), r.get::<Option<String>, _>(6).as_deref())) else { return Ok(String::new()) };
    let (id, url, channel, title): (String, String, String, String) = (r.get(0), r.get(1), r.get(2), r.get(3));
    let (name, year, class, hull_no): (Option<String>, Option<i32>, Option<String>, Option<String>) = (r.get(4), r.get(5), r.get(6), r.get(7));
    let thumb = youtube_id(&url).map(|v| format!(r#"<a class="thumb" href="{}" target="_blank" rel="noopener"><img src="https://i.ytimg.com/vi/{}/hqdefault.jpg" alt="From the film" loading="lazy"><span class="play">▶</span></a>"#, esc(&url), esc(v))).unwrap_or_default();
    Ok(format!(r#"<section class="weekboat"><p class="kicker">A boat with a story · this week</p>{thumb}<div><h2><a href="/dossier/{id}">{}</a></h2>
<p>She is on film: <a href="{}" target="_blank" rel="noopener">{}</a> <small class="muted">on {}</small>.</p>
<p><a href="/dossier/{id}"><b>See her pedigree →</b></a> <span class="muted">where she was built, who drew her, where she has been, what she is worth.</span></p></div></section>"#,
        esc(&describe(name.as_deref(), year, class.as_deref(), hull_no.as_deref())), esc(&url), esc(&title), esc(&channel)))
}

/// Three Tall Sea Tales as cards
pub fn tales() -> String {
    let cards: String = TALES.iter().filter_map(|u| crate::editorial::story(u)).map(|(u, t, about)|
        format!(r#"<a href="{}"><b>{}</b><small>{}</small></a>"#, esc(&u), esc(&t), esc(&about))).collect();
    if cards.is_empty() { return String::new() }
    format!(r#"<h2>Tall Sea Tales</h2><div class="classes tales">{cards}</div><p><a href="/tall-sea-tales">All the stories →</a></p>"#)
}

/// /find?q=: classes and boats. Boats by name, or by class and hull number ("Bermuda 40 #112", "Swan 411 hull 15").
pub async fn find_page(conn: &mut PgConnection, raw: &str) -> Result<String> {
    let text: String = raw.chars().filter(|c| !c.is_control()).take(80).collect::<String>().trim().to_string();
    let mut h = format!(r#"<article class="report"><p class="kicker">Pedigreed Yacht Guide</p><h1>Find a boat</h1>{}"#, find_box(&text));
    if text.chars().count() < 2 { return Ok(h + r#"<p class="muted">Type at least two letters: a boat's name, a class, or a class and hull number.</p></article>"#) }
    let like = format!("%{}%", text.replace('\\', "\\\\").replace('%', "\\%").replace('_', "\\_"));
    // class + hull number: the last word a number, the rest the class
    let words: Vec<&str> = text.split_whitespace().collect();
    let (class_part, number) = match words.split_last() {
        Some((last, rest)) if !rest.is_empty() && last.trim_start_matches('#').chars().all(|c| c.is_ascii_digit()) && !last.trim_start_matches('#').is_empty() => {
            let rest: Vec<&str> = rest.iter().copied().filter(|w| !["hull", "no", "no.", "number", "#"].contains(&w.to_lowercase().as_str())).collect();
            (rest.join(" "), Some(last.trim_start_matches('#').trim_start_matches('0').to_string()))
        }
        _ => (String::new(), None),
    };

    let classes = sqlx::query("SELECT g.design, g.hulls_on_file, g.first_year, g.last_year FROM gold.design_production g
          WHERE g.hulls_on_file > 0 AND g.design ILIKE $1
            AND NOT EXISTS (SELECT 1 FROM core.claim a WHERE a.entity_id = g.design_id AND a.attribute = 'admission_status'
                   AND a.value_text = 'rejected' AND a.status = 'accepted' AND a.recorded_to IS NULL)
          ORDER BY g.hulls_on_file DESC, g.design LIMIT 24").bind(&like).fetch_all(&mut *conn).await?;

    let boats = sqlx::query(sqlx::AssertSqlSafe(format!("SELECT id, name, year, class, hull_no FROM (
          SELECT h.entity_id::text AS id, {HULL_FACTS} FROM core.entity h
           WHERE h.entity_type = 'hull' AND h.merged_into IS NULL AND (
                 EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = h.entity_id AND c.attribute = 'name' AND c.status = 'accepted' AND c.recorded_to IS NULL AND c.value_text ILIKE $1)
              OR ($2::text IS NOT NULL AND EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = h.entity_id AND c.attribute = 'hull_no' AND c.status = 'accepted' AND c.recorded_to IS NULL
                      AND ltrim(regexp_replace(coalesce(c.value_text, c.value_num::int::text), '[^0-9]', '', 'g'), '0') = $2)
                  AND EXISTS (SELECT 1 FROM core.relationship r JOIN core.entity d ON d.entity_id = r.to_entity
                      WHERE r.from_entity = h.entity_id AND r.rel_type = 'instance_of_design' AND d.label ILIKE $3)))
           LIMIT 60) x ORDER BY class NULLS LAST, year NULLS LAST, name")))
        .bind(&like).bind(number.as_deref().filter(|n| !n.is_empty()))
        .bind(format!("%{}%", class_part.replace('\\', "\\\\").replace('%', "\\%").replace('_', "\\_")))
        .fetch_all(&mut *conn).await?;

    if classes.is_empty() && boats.is_empty() {
        h += &format!(r#"<p>Nothing on file matches <b>{}</b> yet. Try the class alone (for example "Bermuda 40"), or <a href="/sail">browse the sailing classes</a>.</p>
<p class="muted">Know a boat we're missing? Every class page has a "share what you know" form.</p>"#, esc(&text));
        return Ok(h + "</article>");
    }
    if !classes.is_empty() {
        h += "<h2>Classes</h2><div class=\"classes\">";
        for r in &classes {
            let (name, n, a, b): (String, i64, Option<i32>, Option<i32>) = (r.get(0), r.get(1), r.get(2), r.get(3));
            let years = match (a, b) { (Some(a), Some(b)) if a != b => format!(" · {a}–{b}"), (Some(a), _) => format!(" · {a}"), _ => String::new() };
            h += &format!(r#"<a href="/class/{}"><b>{}</b><small>{n} hull{} on file{years}</small></a>"#, crate::public::slug(&name), esc(&name), if n == 1 { "" } else { "s" });
        }
        h += "</div>";
    }
    if !boats.is_empty() {
        h += &format!("<h2>Boats</h2><ul class=\"finder-results\">");
        for r in &boats {
            let (id, name, year, class, hull_no): (String, Option<String>, Option<i32>, Option<String>, Option<String>) = (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4));
            h += &format!(r#"<li><a href="/dossier/{id}"><b>{}</b></a></li>"#, esc(&describe(name.as_deref(), year, class.as_deref(), hull_no.as_deref())));
        }
        h += "</ul>";
        if boats.len() == 60 { h += r#"<p class="muted">Showing the first 60. Add more of the name or the class to narrow it.</p>"#; }
    }
    Ok(h + "</article>")
}

/// /story: the history essay that used to open the home page, whole, with the 1897 schooner picture (BJ: "that pict has to go somewhere")
pub fn story_page() -> String {
    format!(r#"<article class="report"><p class="kicker">Pedigreed Yacht Guide</p><h1>What's left of a great tradition</h1>{}{STORY}{}{POWER}<p><a href="/">← Find a boat</a></p></article>"#,
        crate::stock::banner("landing", "banner", esc), crate::public::not_all_vintage())
}

/// The essay, word for word as it stood on the home page until Dec 28 2026
const STORY: &str = r#"<p class="lede">For nearly half a century after the Second World War, American yards built the best yachts in the world. Pioneers
like the Hinckley yard and the Pearson brothers led the way into fiberglass yacht construction, and the yards came through the oil
crisis of the 1970s that sent resin costs spiraling. Then, in 1990, Congress passed a 10% luxury tax on new boats over $100,000. It took effect on New Year's Day 1991, just as a recession began, and the
buyers it aimed at simply stopped buying. Builders who had always built many boats to a price had nothing to fall back on; many were
sold, went bankrupt or closed before the tax on boats was repealed in 1993.</p>
<p class="lede">The yards that came through were the ones that had never built to a price. Hinckley, in Southwest Harbor, Maine, built
to a standard rather than a number, and its Bermuda 40, drawn by Bill Tripp Jr. and launched around 1959, put a varnished mahogany
yacht inside a fiberglass hull and stayed in production for three decades.</p>
<p class="lede">Those boats are still out there, with the Swans, the Morrises, the Spirits and the other heirloom classes. Nala keeps their
pedigree: every surviving hull we can find, its designer and builder, where it has sailed and what it is worth, each fact with its source.
These yachts are what is left of that tradition. Each one has a story.</p>
<p><a href="https://www.youtube.com/watch?v=MjC5QiTGRYo" target="_blank" rel="noopener">Watch: How Hinckley Outlived 90 Years of American Boatbuilding Disasters</a> <small class="muted">(Telltale Boats, YouTube)</small></p>"#;

const POWER: &str = r#"<p class="lede">The same yards built power yachts to the same standard: Hinckley's Picnic Boats and Talarias, the Hatteras
and Bertram sportfishermen, Grand Banks trawlers, Burger motor yachts. They are here too, kept apart from the sailboats.</p>"#;

/// The home page's own styles (added to the public page's style block)
pub const CSS: &str = r#"
.findbox { display:flex; flex-wrap:wrap; align-items:center; gap:10px; margin:18px 0 10px; padding:14px 16px; background:var(--panel); border:1px solid var(--line); border-top:3px solid var(--brass); border-radius:4px; }
.findbox label { font-family:var(--serif); font-size:22px; font-weight:600; color:var(--accent); margin-right:6px; }
.findbox input { flex:1 1 320px; font-size:17px; padding:10px 12px; } .findbox button { font-size:16px; padding:10px 20px; background:var(--brass); border-color:var(--brass); color:#1c0f09; font-weight:600; }
.homestrip { display:flex; gap:6px; margin:16px 0 4px; } .homestrip a.pic { position:relative; display:block; min-width:0; text-decoration:none; }
.homestrip img { display:block; width:100%; height:auto; border-radius:3px; border-bottom:3px solid var(--brass); filter:sepia(.18) saturate(.9) contrast(1.02); }
.homestrip a.pic span { position:absolute; left:0; right:0; bottom:3px; padding:16px 8px 6px; font-family:var(--serif); font-size:15px; color:#f6eedf; background:linear-gradient(transparent, rgba(28,15,9,.72)); border-radius:0 0 3px 3px; }
.homestrip a.pic:hover img { filter:none; } .stripcredit { font-size:11px; color:var(--muted); text-align:right; margin:2px 0 10px; } .stripcredit a { color:var(--muted); }
.hometop { margin:4px auto 14px; text-align:center; } .hometop img { display:block; margin:0 auto; width:auto; max-width:100%; border-radius:3px; border-bottom:3px solid var(--brass); filter:sepia(.18) saturate(.9) contrast(1.02);
  height:calc((min(100vw - 80px, 1200px) - 24px) / 6.388); }   /* the strip's height: its pictures' shapes add up to 6.388 */
.hometop figcaption { font-size:11px; color:var(--muted); margin-top:3px; } .hometop figcaption a { color:var(--muted); }
@media (max-width: 760px) { .hometop img { height:auto; width:70%; } }
.homenums { display:flex; flex-wrap:wrap; align-items:baseline; gap:6px 26px; margin:10px 0 18px; padding:10px 0; border-top:2px solid var(--brass); border-bottom:1px solid var(--line); font-size:15px; color:var(--muted); }
.homenums b { font-family:var(--serif); font-size:26px; color:var(--fg); margin-right:4px; }
.weekboat { display:flex; gap:20px; align-items:flex-start; margin:22px 0; padding:16px 18px; background:var(--panel); border:1px solid var(--brass); border-radius:6px; }
.weekboat .kicker { flex-basis:100%; margin:0; } .weekboat { flex-wrap:wrap; } .weekboat > div { flex:1 1 300px; } .weekboat h2 { margin:0 0 6px; } .weekboat h2 a { color:var(--accent); text-decoration:none; }
.weekboat a.thumb { position:relative; flex:0 0 300px; display:block; } .weekboat a.thumb img { width:100%; display:block; border-radius:4px; filter:sepia(.18) saturate(.9); }
.weekboat .play { position:absolute; inset:0; display:flex; align-items:center; justify-content:center; font-size:46px; color:#fff; text-shadow:0 2px 10px rgba(0,0,0,.6); }
.classes.tales { grid-template-columns:repeat(3, 1fr); } .classes.tales a b { font-family:var(--serif); font-size:19px; color:var(--accent); } .classes.tales a small { margin-top:6px; font-size:14px; }
ul.waysin { list-style:none; padding:0; } ul.waysin li { margin:10px 0; font-size:18px; }
@media (max-width: 760px) { .classes.tales { grid-template-columns:1fr; } .homestrip { flex-wrap:wrap; } .homestrip a.pic { flex:1 1 45% !important; } .homestrip a.pic:last-child { flex-basis:100% !important; } .weekboat a.thumb { flex:1 1 100%; } }
"#;

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn strip_pictures_are_listed_and_whole() {
        let s = strip();
        for (f, _, _) in STRIP { assert!(s.contains(&format!("/stock/{f}")), "{f} missing from the strip (not on credits.csv?)") }
        assert!(!CSS.contains("object-fit:cover"), "strip pictures are shown whole");
        assert!(image_size("tartan-34c.jpg").is_some());
        // BJ Dec 28 2026: the body text runs the full page width, no narrow column
        assert!(!include_str!("public.rs").contains("max-width:760px"), "lede text must run the full page width");
    }
    #[test]
    fn describes_and_finds() {
        assert_eq!(describe(Some("Albireo"), Some(1978), Some("Swan 411"), Some("15")), "ALBIREO, a 1978 Swan 411, hull 15");
        assert_eq!(describe(Some("?"), None, None, None), "A classic yacht");
        assert_eq!(youtube_id("https://www.youtube.com/watch?v=Z-lJcVvFnYw"), Some("Z-lJcVvFnYw"));
        assert_eq!(q("Swan 36"), "Swan%2036");
        assert_eq!(tales().matches("<a href=\"").count() - 1, 6, "six Tall Sea Tales on the home page, every one found in tall_sea_tales.md");
        assert!(top_picture().contains(crate::stock::HOME_PICTURE), "the schooner is at the top of the home page");
        assert!(film_fits("Wild Goose, Shannon 43", Some("WILD GOOSE"), Some("Shannon 43")));
        assert!(film_fits("Walt Schulz goes through a Shannon 43", Some("SQUANDO"), Some("Shannon 43")));
        assert!(!film_fits("Alden Caravelle 42 [SOLD] - Walkthrough", Some("BOUNDING HOME"), Some("Hinckley Sou'wester 42")));
        assert!(story_page().contains("luxury tax") && story_page().contains(crate::stock::HOME_PICTURE));
    }
}

#[cfg(test)]
mod preview {
    /// writes a no-database preview of the home page's new parts to /tmp/home_preview.html (run with --ignored)
    #[test] #[ignore]
    fn write_preview() {
        let week = r##"<section class="weekboat"><p class="kicker">A boat with a story · this week</p><a class="thumb" href="#"><img src="https://i.ytimg.com/vi/IKOXGKiSZjc/hqdefault.jpg"><span class="play">▶</span></a><div><h2><a href="#">WILD GOOSE, a 1988 Shannon 43</a></h2><p>She is on film: <a href="#">Wild Goose, Shannon 43</a> <small class="muted">on YouTube</small>.</p><p><a href="#"><b>See her pedigree →</b></a> <span class="muted">where she was built, who drew her, where she has been, what she is worth.</span></p></div></section>"##;
        let nums = r#"<div class="homenums"><span><b>11,356</b> hulls on file</span><span><b>379</b> classes</span><span><b>412</b> films</span><span>every fact with its source</span></div>"#;
        let tile = |names: &[&str]| format!("<div class=\"classes\">{}</div>", names.iter().map(|n| format!("<a class=\"yard\" href=\"#\"><b>{n}</b></a>")).collect::<String>());
        let builders = vec![(210, tile(&["Hinckley", "Nautor Swan", "Sabre", "Tartan", "Shannon", "Morris", "Bristol", "Little Harbor"])), (169, tile(&["Hatteras", "Bertram", "Grand Banks", "Viking", "Sabre", "Hinckley"]))];
        let html = crate::public::page("Pedigreed Yacht Guide", &crate::public::landing_page(nums, week, &builders)).replace("src=\"/stock/", "src=\"file:///home/claude/nala/code/console/static/stock/");
        std::fs::write("/tmp/home_preview.html", html).unwrap();
    }
}
