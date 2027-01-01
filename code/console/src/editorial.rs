//! Editorial text kept in the repo (code/console/editorial/): designer write-ups and further-reading links.
//! BJ's words, checked before they go in; links only for other people's articles, never their text.

use crate::esc;

const BIOS: &str = include_str!("../editorial/designers.md");
const READING: &str = include_str!("../editorial/reading.csv");
const BUILDERS: &str = include_str!("../editorial/builders.md");
/// The Ocean races page (/races): one "## <race>" per race, in page order
const RACES: &str = include_str!("../editorial/ocean_races.md");
/// Short essays on the Buyer's Guide page (/finder). BJ's words, Dec 12 2026. Car facts: en.wikipedia.org/wiki/Duesenberg_Model_J
const BUYERS: &str = include_str!("../editorial/buyers_guide.md");
const CLASS_NOTES: &str = include_str!("../editorial/class_notes.md");
/// Explainer pages at /guide/<slug>: (slug, text). Text: "# Title", a "classes:" line, then "## Heading" sections and paragraphs.
/// On a line of its own: {FILM:id|title|channel} is a film, {NOTE:words to click|paragraph|...} a footnote that opens, [words](/page) a link to one of our pages.
const GUIDES: &[(&str, &str)] = &[
    ("centerboards", include_str!("../editorial/centerboards.md")),
    ("materials-and-techniques", include_str!("../editorial/materials_techniques.md")),
    ("cheap-classic", include_str!("../editorial/cheap_classic.md")),
    ("do-you-really-want-to", include_str!("../editorial/do_you_really.md")),
    ("where-dreams-meet-heartbreak", include_str!("../editorial/dreams_heartbreak.md")),
    ("yanks-and-dutchmen", include_str!("../editorial/yanks_dutchmen.md")),
    ("insurance", include_str!("../editorial/insurance.md")),
    ("rigs", include_str!("../editorial/rigs.md")),
    ("racing-rules", include_str!("../editorial/racing_rules.md")),
    ("who-yah-got", include_str!("../editorial/who_yah_got.md")),
    ("island-piglets", include_str!("../editorial/island_piglets.md")),
    ("why-some-hate-them", include_str!("../editorial/why_some_hate_them.md")),
    ("sea-witch", include_str!("../editorial/sea_witch.md")),
    ("ten-metres", include_str!("../editorial/ten_metres.md")),
    ("carolina-sportfishermen", include_str!("../editorial/carolina_sportfishermen.md")),
    ("chris-craft-runabouts", include_str!("../editorial/chris_craft.md")),
    ("ranger-1937", include_str!("../editorial/ranger_1937.md")),
    ("dunkirk-little-ships", include_str!("../editorial/dunkirk_little_ships.md")),
    ("refitting-a-classic", include_str!("../editorial/refit_classic.md")),
    ("jess-conn", include_str!("../editorial/jess_conn.md")),   // BJ Dec 29 2026
    ("roseway", include_str!("../editorial/roseway.md")),   // BJ Dec 30 2026
    ("boatyard-ten", include_str!("../editorial/boatyard_ten.md")),   // BJ Dec 30 2026: the curator, unfiltered
    ("mame", include_str!("../editorial/mame.md")),
    ("mary-ellen", include_str!("../editorial/mary_ellen.md")),   // BJ Dec 30 2026: "I'm in love"   // BJ Dec 30 2026: "our next cover girl"
    ("love-and-war", include_str!("../editorial/love_and_war.md")),   // BJ Dec 30 2026: "my kinda old girl showing them what's what at her age"
    ("my-blue-moby-dick", include_str!("../editorial/my_blue_moby_dick.md")),   // BJ Dec 30 2026: curator unfiltered, offer and all
    ("blue-star", include_str!("../editorial/blue_star.md")),   // BJ Dec 30 2026: the curator, unfiltered
    ("ships-cats", include_str!("../editorial/ships_cats.md")),   // BJ Dec 30 2026: tall sea tale
    ("shelburne-shipyard", include_str!("../editorial/shelburne_shipyard.md")),   // BJ Dec 30 2026: "definitely a heritage yard... tell the story of the steamers"
    ("mustangs-and-swans", include_str!("../editorial/mustangs_and_swans.md")),   // BJ Dec 31 2026: "write it up"
    ("retired-race-horse", include_str!("../editorial/retired_race_horse.md")),   // BJ Dec 31 2026: his Tartan 34C, "before you buy"
];
/// The Tall Sea Tales page (/tall-sea-tales; his name for it): every piece on the site, grouped (BJ Dec 16 2026: "these need to be more prominent")
const STORIES: &str = include_str!("../editorial/tall_sea_tales.md");
/// Guides every class page links to, whatever the class
const FOR_EVERY_CLASS: &[&str] = &["insurance"];

/// An explainer page as (title, HTML), or None for an unknown slug.
/// [words](/our/page) inside a paragraph becomes a link; only our own pages (BJ Dec 30 2026, Shelburne Shipyard to MAME and the curator)
fn inline_links(p: &str) -> String {
    let mut out = String::new();
    let mut rest = p;
    while let Some(i) = rest.find('[') {
        let after = &rest[i + 1..];
        if let Some((t, tail)) = after.split_once("](/") {
            if !t.contains('[') {
                if let Some(j) = tail.find(')') {
                    let u = &tail[..j];
                    if !u.contains(char::is_whitespace) {
                        out += &rest[..i];
                        out += &format!(r#"<a href="/{}">{}</a>"#, u, t);
                        rest = &tail[j + 1..];
                        continue;
                    }
                }
            }
        }
        out += &rest[..=i];
        rest = after;
    }
    out + rest
}

/// The curator, unfiltered (BJ Dec 30 2026): these open behind a warning, South Park style, and the reader clicks through it
pub const UNFILTERED: &[&str] = &["boatyard-ten", "blue-star", "my-blue-moby-dick"];
fn unfiltered_gate(h: &str) -> String {
    format!(r#"<div class="warning" style="border:2px solid #b3261e;border-radius:6px;padding:14px 18px;margin:12px 0 18px;background:rgba(179,38,30,.06)"><p class="warn" style="margin:0 0 6px"><b>WARNING</b></p><p class="warn" style="margin:0">What follows is the curator, unfiltered: coarse language, crude jokes and opinions nobody asked for. Due to its content it should not be read by anyone. It is certainly not for the easily offended, the politically correct, or anyone with a shred of common decency.</p></div><details class="unfiltered"><summary style="cursor:pointer;color:var(--accent);font-weight:600;margin-bottom:12px">You have been warned. Read it anyway →</summary>{h}</details>"#)
}

pub fn guide(slug: &str) -> Option<(String, String)> {
    let text = GUIDES.iter().find(|(s, _)| *s == slug)?.1;
    let mut title = String::new();
    let mut h = String::new();
    let mut cur = String::new();
    let flush = |cur: &mut String, h: &mut String| if !cur.is_empty() { *h += &format!("<p>{}</p>", inline_links(&esc(cur))); cur.clear(); };
    for line in text.lines() {
        let l = line.trim();
        if let Some(t) = l.strip_prefix("## ") { flush(&mut cur, &mut h); h += &format!("<h2>{}</h2>", esc(t)); }
        else if let Some(t) = l.strip_prefix("# ") { title = t.to_string(); }
        else if l.starts_with("classes:") || l.starts_with("<!--") { continue; }
        else if l.starts_with('|') { flush(&mut cur, &mut h); h += &table_row(l); }
        else if l.starts_with("{FILM:") { flush(&mut cur, &mut h); h += &crate::videos::fill_films(l); }
        else if let Some(n) = l.strip_prefix("{PIC:").and_then(|r| r.strip_suffix('}')) {   // {PIC:file in stock|caption}: a picture with its credit (BJ Dec 30 2026, MAME)
            flush(&mut cur, &mut h);
            let (file, cap) = n.split_once('|').unwrap_or((n, ""));
            if let Some(a) = crate::stock::list().into_iter().find(|a| a.file == file) {
                h += &format!(r#"<figure style="margin:18px 0"><img src="/stock/{}" loading="lazy" style="width:100%;max-width:760px;border-radius:6px" alt="{}"><figcaption style="color:var(--muted);font-size:14px;margin-top:6px">{} <span class="muted">· {}</span></figcaption></figure>"#,
                    esc(&a.file), esc(&a.title), esc(if cap.is_empty() { &a.title } else { cap }), esc(&a.author));
            }
        }
        else if let Some(n) = l.strip_prefix("{VID:").and_then(|r| r.strip_suffix('}')) {   // {VID:film in stock|poster in stock|caption}: a film file with its credit (BJ Dec 30 2026, MAME under sail)
            flush(&mut cur, &mut h);
            let mut p = n.splitn(3, '|');
            let (file, poster, cap) = (p.next().unwrap_or(""), p.next().unwrap_or(""), p.next().unwrap_or(""));
            if let Some(a) = crate::stock::list().into_iter().find(|a| a.file == file) {
                h += &format!(r#"<figure style="margin:18px 0"><video controls playsinline preload="metadata" poster="/stock/{}" style="width:100%;max-width:760px;border-radius:6px;background:#000"><source src="/stock/{}" type="video/mp4"></video><figcaption style="color:var(--muted);font-size:14px;margin-top:6px">{} <span class="muted">· {}</span></figcaption></figure>"#,
                    esc(poster), esc(&a.file), esc(if cap.is_empty() { &a.title } else { cap }), esc(&a.author));
            }
        }
        else if let Some(n) = l.strip_prefix("{NOTE:").and_then(|r| r.strip_suffix('}')) {   // {NOTE:words to click|paragraph|paragraph} opens in place
            flush(&mut cur, &mut h);
            let mut parts = n.split('|');
            h += &format!(r#"<details class="note" style="margin:-.4em 0 1.2em"><summary style="cursor:pointer;color:var(--accent);font-size:.95rem">* {}</summary>"#, esc(parts.next().unwrap_or("")));
            for t in parts { h += &format!("<p>{}</p>", esc(t)); }
            h += "</details>";
        }
        else if let Some((t, u)) = l.strip_prefix('[').and_then(|r| r.strip_suffix(')')).and_then(|r| r.split_once("](/")) {
            flush(&mut cur, &mut h); h += &format!(r#"<p><a href="/{}">{}</a></p>"#, esc(u), esc(t));
        }
        else if l.is_empty() { flush(&mut cur, &mut h); }
        else { if !cur.is_empty() { cur.push(' '); } cur += l; }
    }
    flush(&mut cur, &mut h);
    let h = close_tables(&h);
    let h = if UNFILTERED.contains(&slug) { unfiltered_gate(&h) } else { h };
    let body = format!(r#"<article class="report"><p class="kicker">Nala Guide</p><h1>{}</h1>{h}</article>"#, esc(&title));
    Some((title, body))
}

/// One markdown table line as an HTML row: the "|---|" line is dropped, the first line after a non-table line is the header.
/// A cell "[text](https://...)" becomes a link; everything else is escaped.
fn table_row(l: &str) -> String {
    let cells: Vec<&str> = l.trim().trim_matches('|').split('|').map(str::trim).collect();
    if cells.iter().all(|c| !c.is_empty() && c.chars().all(|ch| ch == '-' || ch == ':')) { return String::new(); }
    let cell = |c: &str| -> String {
        if let (Some(t), Some(u)) = (c.strip_prefix('[').and_then(|r| r.split_once("](")), c.strip_suffix(')')) {
            let url = &u[u.find("](").map(|i| i + 2).unwrap_or(0)..];
            if url.starts_with("https://") { return format!(r#"<a href="{}">{}</a>"#, esc(url), esc(t.0)); }
        }
        esc(c)
    };
    format!("<tr>{}</tr>", cells.iter().map(|c| format!("<td>{}</td>", cell(c))).collect::<String>())
}

/// Wraps each run of table rows in a table, its first row as the header.
fn close_tables(h: &str) -> String {
    let mut out = String::new();
    let mut rest = h;
    while let Some(i) = rest.find("<tr>") {
        out += &rest[..i];
        let run_end = { let mut j = i; while rest[j..].starts_with("<tr>") { j += rest[j..].find("</tr>").unwrap() + 5; } j };
        let run = &rest[i..run_end];
        let first_end = run.find("</tr>").unwrap() + 5;
        out += &format!("<table>{}{}</table>", run[..first_end].replace("<td>", "<th>").replace("</td>", "</th>"), &run[first_end..]);
        rest = &rest[run_end..];
    }
    out + rest
}

/// The explainers a class page links to, as (slug, title): those whose "classes:" line names the class,
/// every FOR_EVERY_CLASS guide, the centerboard guide for any class with CB, C/B or centerboard in its name,
/// and the rig guide for any class with a rig in its name.
pub fn guides_for(class_label: &str) -> Vec<(&'static str, String)> {
    let mut out = Vec::new();
    for (slug, text) in GUIDES {
        let named = text.lines().find_map(|l| l.trim().strip_prefix("classes:"))
            .map(|l| l.split(';').any(|c| c.trim().eq_ignore_ascii_case(class_label.trim()))).unwrap_or(false);
        if named || FOR_EVERY_CLASS.contains(slug) || (*slug == "centerboards" && crate::checks::is_cb_name(class_label)) || (*slug == "rigs" && is_rig_name(class_label)) {
            let title = text.lines().find_map(|l| l.strip_prefix("# ")).unwrap_or(slug).to_string();
            out.push((*slug, title));
        }
    }
    out
}

/// The class name says which rig she carries
fn is_rig_name(s: &str) -> bool {
    s.to_lowercase().split(|c: char| !c.is_alphanumeric()).any(|w| ["sloop", "cutter", "solent", "slutter", "ketch", "yawl", "schooner"].contains(&w))
}

/// /tall-sea-tales: the pieces by group, each with a line on what it is about.
pub fn stories() -> String {
    let mut h = String::from(r#"<article class="report"><p class="kicker">Pedigreed Yacht Guide</p><h1>Tall Sea Tales</h1>
<blockquote class="motto" style="margin:4px 0 14px;font-style:italic">“Don’t spoil a good story by telling the truth!” <span style="font-style:normal">— Mrs. Isabella Stewart Gardner</span></blockquote>
<p class="lede">The boats, the people who built and sailed them, and the ideas that changed them. All in one place. The name is a joke. The stories are real.</p>"#);
    for l in STORIES.lines().map(str::trim) {
        if let Some(g) = l.strip_prefix("## ") { h += &format!("<h2>{}</h2>", esc(g)); }
        else if l.starts_with('/') {
            let mut c = l.splitn(3, '|').map(str::trim);
            let (u, t, about) = (c.next().unwrap_or(""), c.next().unwrap_or(""), c.next().unwrap_or(""));
            h += &format!(r#"<p><a href="{}"><b>{}</b></a><br>{}</p>"#, esc(u), esc(t), esc(about));
        }
    }
    h + "</article>"
}

/// One Tall Sea Tales entry by its address: (address, title, blurb)
pub fn story(url: &str) -> Option<(String, String, String)> {
    STORIES.lines().map(str::trim).filter(|l| l.starts_with('/')).find_map(|l| {
        let mut c = l.splitn(3, '|').map(str::trim);
        let (u, t, a) = (c.next()?, c.next()?, c.next().unwrap_or(""));
        (u == url).then(|| (u.to_string(), t.to_string(), a.to_string()))
    })
}

/// Every explainer slug, for the sitemap.
pub fn guide_slugs() -> impl Iterator<Item = &'static str> { GUIDES.iter().map(|(s, _)| *s) }

/// A designer's write-up as HTML paragraphs ("" when none). `name` is the designer's name in the data.
pub fn bio(name: &str) -> String { paras(BIOS, name) }

/// A builder's write-up as HTML paragraphs ("" when none). `name` is the builder's name in the data.
/// A paragraph that is only "[words](/page)" becomes a link to one of our pages.
pub fn builder_bio(name: &str) -> String {
    crate::videos::fill_films(&paras(BUILDERS, name).split_inclusive("</p>").map(|p| {
        // a picture on a line of its own: {PIC:file in stock|caption}, with its credit
        if let Some(n) = p.strip_prefix("<p>{PIC:").and_then(|r| r.strip_suffix("}</p>")) {
            let (file, cap) = n.split_once('|').unwrap_or((n, ""));
            return crate::stock::list().into_iter().find(|a| a.file == file).map(|a| format!(r#"<figure style="margin:18px 0"><img src="/stock/{}" loading="lazy" style="width:100%;max-width:760px;border-radius:6px" alt="{}"><figcaption style="color:var(--muted);font-size:14px;margin-top:6px">{} <span class="muted">· {}</span></figcaption></figure>"#,
                esc(&a.file), esc(&a.title), if cap.is_empty() { esc(&a.title) } else { cap.to_string() }, esc(&a.author))).unwrap_or_default();
        }
        let inner = p.strip_prefix("<p>[").and_then(|r| r.strip_suffix(")</p>"));
        if let Some((t, u)) = inner.and_then(|r| r.split_once("](/")) { return format!(r#"<p><a href="/{u}">{t}</a></p>"#); }
        // an outside link on a line of its own (a listing): new tab, no link credit passed
        if let Some((t, u)) = inner.and_then(|r| r.split_once("](https://")) { return format!(r#"<p><a href="https://{u}" target="_blank" rel="nofollow noopener">{t}</a></p>"#); }
        p.to_string()
    }).collect::<String>())
}
/// The races on /races, in order, each with its history (may be empty)
pub fn ocean_races() -> Vec<(String, String)> {
    RACES.lines().filter_map(|l| l.strip_prefix("## ")).map(|r| (r.trim().to_string(), paras(RACES, r))).collect()
}

/// The essays at the foot of the Buyer's Guide, in reading order: (anchor, heading)
const ESSAYS: &[(&str, &str)] = &[("condo-or-passage", "Condo or passage?"), ("speak-boat", "Does your broker speak boat?"), ("good-witch", "Are you a good witch, or a bad witch?"), ("two-wheels", "What two wheels are telling you"), ("fix-first", "What to fix first"), ("get-at-it", "Can you get at it?"), ("one-good-head", "One good head beats three"), ("duesenberg", "Every one is a Duesenberg"),
    ("paint-last", "Paint comes last"), ("accustomed-to", "The style she is accustomed to"), ("barn-find", "Is the yacht barn find a myth?"), ("jib-and-jigger", "Jib and jigger"), ("yard-bills", "Even the pros guess low"), ("where-to-sail", "Where will you sail her?"), ("pick-the-yard", "Boatyard pirates: pick the yard before you pick the boat"), ("old-boats-win", "The old boats keep winning"), ("on-a-budget", "Pedigree on a budget"), ("small-fortune", "How to make a small fortune")];
pub fn buyers_essays() -> String { ESSAYS.iter().map(|e| one_essay(e)).collect() }
/// One Buyer's Guide essay by its id (the power tab shows only the ones that fit power buyers; BJ Dec 28 2026)
pub fn buyers_essay(id: &str) -> String { ESSAYS.iter().find(|(i, _)| *i == id).map(one_essay).unwrap_or_default() }
fn one_essay((id, t): &(&str, &str)) -> String {
    {
        let film = match *id {
            "old-boats-win" => crate::videos::fill_films("{FILM:Q72I9M_M0aA|Why $3 Million Carbon Race Boats Keep Losing the Newport Bermuda Race to 60-Year-Old Designs|Yachts & Boats}"),
            _ => String::new(),
        };
        let mut body = paras(BUYERS, t);
        if *id == "fix-first" {
            // the Swan sketch (BJ Dec 16 2026): the scene it plays on, right under the punch line
            body = after_para(&body, &esc("\"No, no. That's from a Swan."), &crate::videos::fill_films("{FILM:Ui8wCHvnNWg|The scene it plays on: Bob Newhart, the new librarian and the Ark (2004)|TNT}"));
        }
        if *id == "get-at-it" {
            // each film beside the words it belongs to (BJ Dec 15 2026: he read the page and could not find them)
            body = after_para(&body, "A Shannon 43 sank", &crate::videos::fill_films("{FILM:5MyGU_3W3WA|Walt Schulz goes through a Shannon 43, 22 years after she was built|Shannon Boat Company}"));
            let sole = crate::videos::fill_films("{FILM:5CJ7wAdE_18|See the edge of the board: the Alden 44's solid cabin sole|Yacht Hunters}").replace("autoplay=1&amp;rel=0", "autoplay=1&amp;rel=0&amp;start=1430");
            body = after_para(&body, "Is the cabin sole solid wood, or wallpaper?", &format!("{SOLE}{sole}"));
            body = after_para(&body, "Terror, sheer terror", &crate::videos::fill_films("{FILM:Yaozi2rRAWo|Sailing Rogue 1 EP 3: Water Infiltration Check|Sailing Rogue One}"));
        }
        if *id == "pick-the-yard" {
            body = after_para(&body, &esc("The curator isn't the only one."), &crate::videos::fill_films("{FILM:IehwMfg5Rk8|Why I don’t let boatyards touch my sailboat|Be The Captain}"));
        }
        if *id == "one-good-head" {
            let door = crate::videos::fill_films("{FILM:0Ekkl-MvLYc|Open the door and see for yourself: the head on a 2002 Puffin 42|Yacht Hunters}").replace("autoplay=1&amp;rel=0", "autoplay=1&amp;rel=0&amp;start=1159");
            body = after_para(&body, "That was the deal breaker.", &door);
            body += r#"<p><a href="/guide/yanks-and-dutchmen">See the Dutch girl: These Yanks and Dutchmen do it right for you →</a></p>"#;
        }
        format!(r#"<section id="{id}"><h2>{t}</h2>{body}{film}</section>"#)
    }
}

/// The edge of an Alden 44's cabin sole, a frame of Captain Q's film; the curator's picture and caption (Dec 14 2026)
const SOLE: &str = r#"<figure style="margin:18px 0"><img src="/stock/alden-44-solid-sole.jpg" loading="lazy" style="width:100%;max-width:640px;border-radius:6px" alt="The edge of an Alden 44 cabin sole board: the teak and holly strips run through its full thickness"><figcaption style="color:var(--muted);font-size:14px;margin-top:6px">Why would you want a solid cabin sole? Nearly forty years later, here's the answer. This is a 1984 <a href="/class/alden-44">Alden 44</a>. Look at the edge of the board: the teak and holly go all the way through. As Walt Schulz says, it ain't wallpaper veneer. <a href="https://www.youtube.com/watch?v=5CJ7wAdE_18&amp;t=1430s" target="_blank" rel="noopener">See it in the film</a></figcaption></figure>"#;

/// `add` put in right after the paragraph that starts with `start` (unchanged when there is none)
fn after_para(html: &str, start: &str, add: &str) -> String {
    let at = html.find(&format!("<p>{start}")).and_then(|i| html[i..].find("</p>").map(|j| i + j + 4));
    match at { Some(i) => format!("{}{add}{}", &html[..i], &html[i..]), None => html.to_string() }
}

fn paras(text: &str, name: &str) -> String {
    let mut on = false;
    let mut paras: Vec<String> = Vec::new();
    let mut cur = String::new();
    for line in text.lines() {
        if let Some(h) = line.strip_prefix("## ") {
            if on { break; }
            on = h.trim().eq_ignore_ascii_case(name.trim());
            continue;
        }
        if !on || line.starts_with('#') || line.starts_with("<!--") { continue; }
        if line.trim().is_empty() {
            if !cur.is_empty() { paras.push(std::mem::take(&mut cur)); }
        } else {
            if !cur.is_empty() { cur.push(' '); }
            cur += line.trim();
        }
    }
    if !cur.is_empty() { paras.push(cur); }
    paras.iter().map(|p| format!("<p>{}</p>", esc(p))).collect()
}

/// BJ's curator's notes on a class as HTML ("" when none): paragraphs, "### " sub-headings, "> " verse (each line kept) and "| a | b |" tables
/// (first row the header). `label` is the class name as shown on the site.
pub fn class_note(label: &str) -> String {
    let mut on = false;
    let mut h = String::new();
    let mut cur = String::new();
    let mut rows: Vec<Vec<String>> = Vec::new();
    fn flush(cur: &mut String, rows: &mut Vec<Vec<String>>, h: &mut String) {
        if !cur.is_empty() { *h += &format!("<p>{}</p>", esc(cur)); cur.clear(); }
        if !rows.is_empty() {
            *h += r#"<table class="note">"#;
            for (i, r) in rows.iter().enumerate() {
                let t = if i == 0 { "th" } else { "td" };
                *h += &format!("<tr>{}</tr>", r.iter().map(|c| format!("<{t}>{}</{t}>", esc(c))).collect::<String>());
            }
            *h += "</table>";
            rows.clear();
        }
    }
    for line in CLASS_NOTES.lines() {
        let l = line.trim();
        if let Some(name) = l.strip_prefix("## ") {
            if on { break; }
            on = name.trim().eq_ignore_ascii_case(label.trim());
            continue;
        }
        if !on { continue; }
        if let Some(t) = l.strip_prefix("### ") { flush(&mut cur, &mut rows, &mut h); h += &format!("<h3>{}</h3>", esc(t)); }
        else if l.starts_with('|') {
            if !cur.is_empty() { flush(&mut cur, &mut rows, &mut h); }
            rows.push(l.trim_matches('|').split('|').map(|c| c.trim().to_string()).collect());
        }
        else if let Some(v) = l.strip_prefix("> ") {
            flush(&mut cur, &mut rows, &mut h);
            h = match h.strip_suffix("</blockquote>") { Some(x) => format!("{x}<br>{}</blockquote>", esc(v)), None => format!("{h}<blockquote>{}</blockquote>", esc(v)) };
        }
        else if let Some((t, u)) = l.strip_prefix('[').and_then(|r| r.strip_suffix(')')).and_then(|r| r.split_once("](/")) {
            flush(&mut cur, &mut rows, &mut h); h += &format!(r#"<p><a href="/{}">{}</a></p>"#, esc(u), esc(t));
        }
        // an outside link on a line of its own (a boat's own advert): opens in a new tab, no link credit passed
        else if let Some((t, u)) = l.strip_prefix('[').and_then(|r| r.strip_suffix(')')).and_then(|r| r.split_once("](https://")) {
            flush(&mut cur, &mut rows, &mut h);
            h += &format!(r#"<p><a href="https://{}" target="_blank" rel="nofollow noopener">{}</a></p>"#, esc(u), esc(t));
        }
        else if l.is_empty() || l.starts_with('#') { flush(&mut cur, &mut rows, &mut h); }
        else { if !rows.is_empty() { flush(&mut cur, &mut rows, &mut h); } if !cur.is_empty() { cur.push(' '); } cur += l; }
    }
    flush(&mut cur, &mut rows, &mut h);
    h
}

/// Further-reading links for a class or designer, as list items ("" when none).
pub fn reading(key: &str) -> String {
    let mut r = csv::Reader::from_reader(READING.as_bytes());
    let mut out = String::new();
    for row in r.records().flatten() {
        if !row.get(0).unwrap_or("").trim().eq_ignore_ascii_case(key.trim()) { continue; }
        let (title, publ, url, sum) = (row.get(1).unwrap_or(""), row.get(2).unwrap_or(""), row.get(3).unwrap_or(""), row.get(4).unwrap_or(""));
        if !url.starts_with("https://") && !url.starts_with("http://") { continue; }
        out += &format!(r#"<li><a href="{}" rel="noopener" target="_blank">{}</a> <small class="muted">({})</small>{}</li>"#,
            esc(url), esc(title), esc(publ), if sum.is_empty() { String::new() } else { format!(" — {}", esc(sum)) });
    }
    out
}

#[cfg(test)]
mod tests {
    #[test]
    fn ray_hunt_and_the_carolina_yards() {   // BJ Dec 16 2026
        assert!(super::bio("C. Raymond Hunt Associates").contains("the deep-V hull is his"));
        assert_eq!(crate::directory::surname_key("C. Raymond Hunt Associates"), "hunt");
        assert!(super::builder_bio("Hunt Yachts").contains(r#"<a href="/designers">Ray Hunt, the designer</a>"#));
        let (_, page) = super::guide("carolina-sportfishermen").unwrap();
        assert!(!page.contains("history of the builders goes here"), "the note to ourselves stays off the page");
        for yard in ["Scarborough Boatworks", "Jarrett Bay Boatworks", "Paul Mann Custom Boats", "Spencer Yachts", "Bayliss Boatworks"] {
            assert!(page.contains(yard), "{yard}");
            assert!(super::builder_bio(yard).contains(r#"<a href="/guide/carolina-sportfishermen">"#), "{yard}");
        }
    }
    #[test]
    fn bios_and_reading() {
        assert!(super::bio("Ted Hood Design Group").contains("Courageous"));
        assert!(super::bio("Hank Hinckley").matches("<p>").count() == 2);
        assert!(super::bio("Nobody").is_empty());
        let spirit = super::builder_bio("Spirit Yachts");   // BJ Dec 28 2026: his line first, the Spirit 54 tour from 4:57
        assert!(spirit.starts_with("<p>Spirit Yachts have become James Bond&#39;s nautical Aston Martin.</p>"), "{spirit}");
        assert!(spirit.contains("embed/Wq_oV4qU3GY?start=297&amp;autoplay=1") && spirit.contains("watch?v=Wq_oV4qU3GY&amp;t=297s"), "{spirit}");
        let swan = super::builder_bio("Nautor's Swan");
        assert!(swan.matches("<p>").count() == 5 && swan.contains(r#"<p><a href="/class/de-dood-s-s-42">LUCKY STAR"#) && !swan.contains("](/"));
        assert!(super::reading("Hinckley Bermuda 40").contains("maineboats.com"));
        assert!(super::reading("Hinckley Bermuda 40").contains("b40association.org"));
        assert_eq!(super::reading("Nautor's Swan").matches("<li>").count(), 4);
        assert!(super::reading("Ron Holland").contains("nautorswan.com/company/heritage") && super::bio("Ron Holland").contains("Garuda"));
        assert!(super::reading("Hatteras Yachts").contains("samsmarine.com"));
        assert_eq!(super::reading("Sparkman & Stephens").matches("<li>").count(), 6);
    }

    #[test]
    fn alerion_notes() {
        assert!(super::class_note("Alerion Express 38").contains("Carl Schumacher"));
        let n = super::class_note("Alerion 41");
        assert!(n.contains("saildrive") && n.contains(r#"<a href="/guide/why-some-hate-them">"#) && !n.contains("Schumacher"));
    }
    #[test]
    fn hoek_truly_classic_notes() {
        assert!(super::class_note("Hoek Truly Classic 51").contains("ANNABELLE"));
        let n = super::class_note("Hoek Truly Classic 65");
        assert!(n.contains("The custom sister") && n.contains("WEATHERLY") && n.contains("Henze"));
        assert!(super::class_note("Hoek 55 Tintagel").contains("Round Admiralty Island Race"));
        assert!(super::class_note("Hoek 56 Bartelli II").contains("cold-moulded"));
    }
    #[test]
    fn brooklin_and_kiandra() {
        let b = super::builder_bio("Brooklin Boat Yard");
        assert!(b.contains("Joel White") && b.contains("/stock/brooklin-kiandra-2025.jpg") && b.contains("Brooklin Boat Yard</span>") && !b.contains("{PIC"));
        assert!(b.contains(r#"href="https://www.brooklinboatyard.com/kiandra-2025" target="_blank""#));
        assert!(super::class_note("Fitzgerald 56 Kiandra").contains("cold-molded"));
    }
    #[test]
    fn puffin_42_note() {
        let n = super::class_note("Puffin 42");
        assert!(n.contains("Olivier van Meer") && n.contains("VMG Yachtbuilders") && n.contains(r#"<a href="/guide/yanks-and-dutchmen">"#) && !n.contains("DUCHESS"));
    }
    #[test]
    fn bruce_king_regatta_edition() {
        let b = super::bio("Bruce King");
        assert!(b.contains("hull #1 of the Pacific Seacraft 32 Regatta Edition") && b.contains("six more feet of waterline") && b.contains("Whitehawk"));
    }
    #[test]
    fn shannon_downeast_36_note() {
        let n = super::class_note("Shannon Custom Downeast 36");
        assert!(n.contains("Royal Lowell") && n.contains("own Voyager 36"));
    }
    #[test]
    fn swan_38_gripe() {
        let n = super::class_note("Nautor Swan 38");
        assert!(n.contains("plastic dorades") && n.contains("stainless steel") && !n.contains("RED BEAUTY"));
    }
    #[test]
    fn builder_outside_link() {
        let b = super::builder_bio("Riva");
        assert!(b.contains(r#"href="https://antiqueboatamerica.com/Boat/33_ft_Feet_2011_Riva_45530" target="_blank" rel="nofollow noopener""#));
        assert!(!b.contains("](https://"));
        assert!(b.contains(r#"<img src="/stock/riva-aquariva-and-aquaramas.jpg""#) && b.contains("Antique Boat America") && !b.contains("{PIC"));
    }
    #[test]
    fn class_notes() {
        let w = super::class_note("Swan 43");
        assert!(w.contains(r#"<a href="https://www.facebook.com/groups/449091763605890/posts/1706696231178764/" target="_blank" rel="nofollow noopener">"#));
        let b = super::class_note("Bertram 35");
        assert!(b.contains("<h3>Engines, speed and range</h3>") && b.contains("<th>Engines</th>") && b.matches("<tr>").count() == 5);
        assert!(!b.contains("Sou&#39;wester") && !b.contains("|"));
        assert!(super::class_note("Morris M42").contains("<h3>Three versions</h3>"));
        assert!(super::class_note("Tartan 41").contains(r#"<a href="/guide/mame">"#) && super::class_note("Nautor Swan 41").contains("hull 49 of the 61"));   // BJ Dec 30 2026: the Facebook thread
        let t = super::class_note("Sangermani S&S 56");
        assert!(t.contains("<blockquote>Tyger! Tyger! burning bright<br>In the forests") && t.matches("<br>").count() == 3);
        assert!(super::class_note("De Dood S&S 42").contains("<h3>Is she a Swan?</h3>"));
        let s = super::class_note("Sabre 38");
        assert!(s.contains("<h3>Two versions</h3>") && s.contains("<th>Mark II</th>") && s.matches("<tr>").count() == 9 && !s.contains("|"));
        let b = super::class_note("Bristol 38.8");
        assert!(b.contains("<h3>Boats we know</h3>") && b.contains("MANITOU IV") && b.matches("<tr>").count() == 7);
        assert!(super::class_note("Nobody").is_empty());
    }

    #[test]
    fn guides() {
        let (title, body) = super::guide("centerboards").unwrap();
        assert!(title.starts_with("Centerboards"));
        assert!(body.contains("<h2>The catch</h2>") && !body.contains("classes:") && !body.contains("<!--"));
        assert!(super::guide("nope").is_none());
        let (t, b) = super::guide("refitting-a-classic").unwrap();
        assert!(t.starts_with("Refitting a classic") && b.contains("<h2>Think twice</h2>") && b.contains(r#"<a href="/guide/where-dreams-meet-heartbreak">"#) && !b.contains("<!--"));
        // centerboard guide where it fits, the insurance guide on every class
        assert_eq!(super::guides_for("Hinckley Bermuda 40").len(), 6);   // + mustangs-and-swans, Dec 31 2026
        let (_, b) = super::guide("where-dreams-meet-heartbreak").unwrap();
        assert!(b.matches(r#"<details class="note""#).count() == 1 && !b.contains("{NOTE"));
        assert!(b.matches("youtube-nocookie.com/embed/").count() == 7 && b.matches("<table>").count() == 2 && !b.contains("{FILM") && !b.contains("<!--"));
        let (t, b) = super::guide("yanks-and-dutchmen").unwrap();
        assert!(t == "These Yanks and Dutchmen do it right for you" && b.matches("youtube-nocookie.com/embed/").count() == 5 && !b.contains("{FILM") && !b.contains("](/") && !b.contains("<!--"));
        let (t, b) = super::guide("racing-rules").unwrap();
        assert!(t.starts_with("Racing rules") && b.contains("youtube-nocookie.com/embed/oECeEgEbp6s") && b.contains(r#"<a href="/ocean-races">"#) && !b.contains("{FILM") && !b.contains("](/"));
        assert!(super::guides_for("S&S 39").iter().any(|g| g.0 == "racing-rules"));
        assert_eq!(super::guides_for("Hinckley Sou'wester Sloop C/B").len(), 3);
        assert_eq!(super::guides_for("Shannon 28").len(), 2);
        assert!(super::guides_for("Shannon 51 Aegan Center Cockpit Ketch").iter().any(|g| g.0 == "rigs"));
        assert!(super::guide("rigs").unwrap().1.contains("yankee"));
        let lh: Vec<_> = super::guides_for("Little Harbor 54").into_iter().map(|g| g.0).collect();
        assert_eq!(lh, ["insurance"]);
        let (t, b) = super::guide("insurance").unwrap();
        assert!(t.starts_with("Insuring a classic yacht") && b.contains("<h2>Agreed value or actual cash value</h2>") && !b.contains("<!--"));
        // the boat in the buyer's guide stays unnamed, and the guide is linked from /services/resources, not from class pages
        let (t, b) = super::guide("do-you-really-want-to").unwrap();
        assert!(t == "Do you really want to do this?" && b.matches("<h2>The bad cop").count() == 4 && b.matches("<h2>The good cop").count() == 7 && !b.contains("<!--"));
        let (t, b) = super::guide("ten-metres").unwrap();
        assert!(t.contains("10 Metre class") && b.matches("<table>").count() == 1 && b.contains("Pepperrell Cove") && b.contains("Rapier") && b.contains(r#"<a href="/guide/racing-rules">"#) && !b.contains("<!--") && !b.contains("](/") && !b.contains("**"));
        let (t, b) = super::guide("who-yah-got").unwrap();
        assert!(t.starts_with("Who yah got?") && b.matches("<table>").count() == 3 && b.matches("youtube-nocookie.com/embed/").count() == 5 && !b.contains("<!--") && !b.contains("](/"));
        assert!(super::guides_for("Sabre 38").iter().any(|g| g.0 == "who-yah-got"));
        let (t, b) = super::guide("cheap-classic").unwrap();
        assert!(t.starts_with("What a cheap classic really costs") && b.contains("<h2>Why we count all in</h2>") && !b.contains("<!--"));
        assert!(b.contains("We are leaving out her own name"));
        for (_, t) in super::ESSAYS { assert!(super::paras(super::BUYERS, t).matches("<p>").count() >= 3, "{t}"); }
        assert!(super::buyers_essays().contains("alden-44-solid-sole.jpg"));
        for film in ["Yaozi2rRAWo", "5MyGU_3W3WA", "embed/IehwMfg5Rk8", "embed/5CJ7wAdE_18?autoplay=1&amp;rel=0&amp;start=1430", "embed/0Ekkl-MvLYc?autoplay=1&amp;rel=0&amp;start=1159"] { assert!(super::buyers_essays().contains(film), "{film}"); }
        let e = super::buyers_essays();
        assert!(e.find("smited").unwrap() < e.find("embed/Ui8wCHvnNWg").unwrap() && e.find("embed/Ui8wCHvnNWg").unwrap() < e.find("The joke has a real question").unwrap());
        // every section in the file is on the page
        assert_eq!(super::ESSAYS.len(), super::BUYERS.lines().filter(|l| l.starts_with("## ")).count());
    }
}

#[cfg(test)]
mod dunkirk_tests {
    #[test]
    fn dunkirk_roster_is_a_linked_table() {
        let (title, h) = super::guide("dunkirk-little-ships").unwrap();
        assert_eq!(title, "The Little Ships of Dunkirk");
        assert_eq!(h.matches("<table>").count(), 1);
        assert!(h.contains("<th>Boat</th>"));
        assert!(h.contains(r#"<td><a href="https://www.adls.org.uk/windsong">Windsong</a></td><td>44 ft</td>"#), "{}", &h[h.find("Windsong").unwrap_or(0).saturating_sub(80)..][..200]);
        assert_eq!(h.matches("<tr>").count(), 181);
        assert!(!h.contains("|---"));
        assert!(h.contains("<h2>The idea never died. Ask Louisiana.</h2>"));
        assert!(h.contains("<h2>Weekend toys that went to war for Britannia</h2>") && h.contains("WU7uWd3AwWo") && !h.contains("{FILM"));
        assert!(h.contains("<h2>The man who took Sundowner</h2>") && !h.contains("**") && !h.contains("]("));
    }

    #[test]
    fn every_guide_is_on_the_stories_page() {
        let s = super::stories();
        for g in super::guide_slugs() { assert!(s.contains(&format!(r#"href="/guide/{g}""#)), "{g} is missing from editorial/tall_sea_tales.md"); }
        for p in ["/west", "/luminaries"] { assert!(s.contains(&format!(r#"href="{p}""#))); }
        assert!(super::class_note("De Dood S&S 42").contains(r#"<a href="/west">"#));
    }
}

#[cfg(test)]
mod hatteras_tests {
    #[test]
    fn hatteras_has_its_story_and_film() {   // BJ Dec 29 2026: the Hatteras power boat page, the Telltale Boats film from 5:38
        let b = super::builder_bio("Hatteras Yachts");
        assert!(b.contains("Willis Slane") && b.contains("embed/NsK6jo_SNpk?start=338"));
        assert!(b.contains(r#"<a href="/guide/carolina-sportfishermen">"#));
    }
}

#[cfg(test)]
mod mary_ellen_tests {
    #[test]
    fn mary_ellen() {
        let (t, b) = super::guide("mary-ellen").expect("mary-ellen");
        assert!(t.starts_with("MARY ELLEN") && b.contains("/stock/mary-ellen-concordia-26.jpg") && b.contains("Ivo Tsankov") && b.contains("/dossier/ae793504"));
    }
}

#[cfg(test)]
mod love_and_war_tests {
    #[test]
    fn love_and_war() {   // BJ Dec 30 2026
        let (t, b) = super::guide("love-and-war").expect("love-and-war");
        assert!(t.starts_with("LOVE & WAR") || t.starts_with("LOVE &amp; WAR"));
        for w in ["1974", "1978", "2006", "FREYA", "Cabbage Tree", "4th overall", "my kind of old girl", "Her particulars"] { assert!(b.contains(w), "{w}"); }
        for n in ["Simon", "Phil", "Lindsay", "Shipway"] { assert!(!b.contains(n), "no later owners or crew named: {n}"); }
    }
}

#[cfg(test)]
mod mame_tests {
    #[test]
    fn mame_has_her_pictures() {   // BJ Dec 30 2026
        let (t, b) = super::guide("mame").expect("mame");
        assert!(t.starts_with("MAME"));
        assert_eq!(b.matches(r#"<img src="/stock/mame-tartan-41-"#).count(), 6, "six pictures, every one on the credit list");
        assert!(b.contains(r#"<source src="/stock/mame-tartan-41-under-sail.mp4""#) && b.contains("Film by Mr. Regan") && !b.contains("{VID"), "her film, credited as BJ asked (Dec 30 2026)");
        assert!(b.contains("Courtesy of her owner") && b.contains("4th in class") && b.contains("/class/tartan-41") && !b.contains("{PIC"));
        assert!(!b.contains("Griswold") && !b.contains("Thomas") && !b.contains("Reagan"), "no other names; Mr. Regan only as the credit BJ asked for (spelling BJ Dec 30 2026)");
    }
}

#[cfg(test)]
mod roseway_tests {
    #[test]
    fn roseway_has_the_races_the_rule_and_the_film() {   // BJ Dec 30 2026: Yankee schooners, Bluenose, one mast one man
        let t = super::GUIDES.iter().find(|g| g.0 == "roseway").expect("roseway guide").1;
        for w in ["BLUENOSE", "ESPERANTO", "GERTRUDE L. THEBAUD", "one mast, one man", "{FILM:BaE_DF_wTHk", "Lunenburg"] { assert!(t.contains(w), "{w}"); }
    }
}

#[cfg(test)]
mod boatyard_ten_tests {
    #[test]
    fn the_curator_unfiltered() {   // BJ Dec 30 2026: cleaned up, not sanitized
        let t = super::GUIDES.iter().find(|g| g.0 == "boatyard-ten").expect("boatyard-ten").1;
        for w in ["boatyard ten", "Jabsco", "hen's teeth", "Beneteaus and Hunters", "fucking buoy", "wireless headsets", "dating profile"] { assert!(t.contains(w), "{w}"); }
    }
}

#[cfg(test)]
mod shelburne_tests {
    #[test]
    fn shelburne_tells_the_steamers_and_links_brewster() {   // BJ Dec 30 2026
        let (t, b) = super::guide("shelburne-shipyard").expect("shelburne-shipyard");
        assert!(t.starts_with("Shelburne Shipyard"));
        assert!(b.contains("CHATEAUGAY") && b.contains("John G. Alden") && b.contains("/about#brewster") && b.contains("/guide/mame") && b.contains("Walley World"));
        assert!(!b.contains("first owner was") && b.contains("Nothing good comes of these corporate acquisitions"));
        let (_, m) = super::guide("mame").expect("mame");
        assert!(m.contains(r#"<a href="/guide/shelburne-shipyard">"#));
    }
}

#[cfg(test)]
mod unfiltered_tests {
    #[test]
    fn unfiltered_pieces_open_behind_the_warning() {   // BJ Dec 30 2026
        for g in super::UNFILTERED {
            let (_, b) = super::guide(g).expect("unfiltered guide");
            assert!(b.contains("<b>WARNING</b>") && b.contains("Read it anyway") && b.contains("<details class=\"unfiltered\">"), "{g}");
            let d = crate::public::description_from(&b).unwrap_or_default();
            assert!(!d.contains("WARNING") && !d.contains("curator, unfiltered: coarse"), "{g}: the warning is not the search description: {d}");
        }
        assert!(super::class_note("Little Harbor 53").contains("/guide/blue-star") && !super::class_note("Little Harbor 53").contains("puke"));
        let (_, m) = super::guide("mame").expect("mame");
        assert!(!m.contains("WARNING"));
    }
}

#[cfg(test)]
mod moby_tests {
    #[test]
    fn my_blue_moby_dick_is_unfiltered_with_her_film() {   // BJ Dec 30 2026
        let (t, b) = super::guide("my-blue-moby-dick").expect("moby");
        assert!(t.starts_with("My blue Moby Dick") && b.contains("fiberglass shithouse") && b.contains("$315,000") && b.contains("0Ekkl-MvLYc"));
        assert!(b.contains("<b>WARNING</b>") && !b.contains("{FILM") && !b.contains('*') && !b.contains("bungalow") && !b.contains("Randy"));
    }
}

#[cfg(test)]
mod cats_tests {
    #[test]
    fn ships_cats() {
        let (t, b) = super::guide("ships-cats").expect("cats");
        assert!(t.contains("Ship's cats") && b.contains("V7r34x2Uxqw") && b.contains("Dickin Medal") && b.contains("Sugar, Spice and Betty") && b.contains("Wiscasset"));
        assert!(!super::UNFILTERED.contains(&"ships-cats"));
    }

    #[test]
    fn retired_race_horse() {   // BJ Dec 31 2026
        let (t, b) = super::guide("retired-race-horse").expect("race horse");
        assert!(t.contains("retired race horse") && b.contains("mast partners") && b.contains("waste your money") && b.contains("internal halyards") && b.contains("Brewer Pilots Point") && b.contains("sailing madness") && !b.contains("<!--") && !b.contains("Claude"));
        assert!(super::guides_for("Tartan 34C").iter().any(|(s, _)| *s == "retired-race-horse"));
    }

    #[test]
    fn mustangs_and_swans() {   // BJ Dec 31 2026
        let (t, b) = super::guide("mustangs-and-swans").expect("mustangs");
        assert!(t.contains("A Mustang a minute") && b.contains("680,989") && b.contains("203") && b.contains("Beast Jesus") && b.contains("crayons") && b.contains(r#"<a href="/guide/where-dreams-meet-heartbreak">"#) && b.contains(r#"<a href="/class/nautor-swan-44">"#) && b.contains(r#"<a href="/class/hinckley-bermuda-40">"#));
        assert!(!b.contains("Claude") && !b.contains("<!--"));
        assert!(super::guides_for("Nautor Swan 44").iter().any(|(s, _)| *s == "mustangs-and-swans"));
    }
}
