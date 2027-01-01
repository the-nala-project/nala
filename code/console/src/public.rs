//! Public web mode (Nala 1.0, `--public` / NALA_PUBLIC=1): what the internet sees at yachtpedigree.com.
//!
//! Only read-only pages and the payment hand-off. No curator screens, nothing that changes boat data:
//!   /                 landing page: the preamble (business/SITE_PREAMBLE.md, our words) + the classes on file
//!   /class/<id>       Class Profile (free)
//!   /dossier/<id>     Hull Dossier: a preview, and the full dossier once paid (the Stripe return link proves payment)
//!   /report/<id>      same as /dossier (Class Profiles link here)
//!   /buy/<product>    hand-off to Stripe Checkout (sparse-dossier guard first)
//!   /stripe/webhook   Stripe's signed "payment completed" notice
//!   /img/<id>, /stock/<file>   approved images and credited artwork
//!   /thanks, /healthz
//! Member sign-in comes later; until then the paid link (with Stripe's checkout id) is the key to a bought dossier.

use anyhow::Result;
use sqlx::{PgConnection, Row};

use crate::esc;

/// Not found, in the site's own look
pub fn missing() -> String {
    page("Not found", r#"<article class="report"><h1>Not found</h1><p>That page isn't here. Try the <a href="/sail">sailing classes</a>,
<a href="/power">power classes</a> or the <a href="/finder">Buyer's Guide</a>.</p></article>"#)
}

/// A full public page: the same mahogany look, a slim public header, no curator tabs
pub fn page(title: &str, body: &str) -> String { page_meta(title, None, None, body) }

/// The same page with its own search-engine description and canonical address (boat pages, BJ Dec 9 2026: "sell")
pub fn page_meta(title: &str, description: Option<&str>, canonical: Option<&str>, body: &str) -> String { page_full(title, description, canonical, None, body) }

/// A guide page shared on Facebook and the like shows a frame of its first film, not the house picture (BJ Dec 30 2026: ROSEWAY on
/// the rocks). Only the preview card changes; the page looks the same.
pub fn page_shared(title: &str, body: &str) -> String {
    let film = body.split("youtube.com/embed/").nth(1).or_else(|| body.split("youtube-nocookie.com/embed/").nth(1))
        .map(|r| r.chars().take_while(|c| c.is_ascii_alphanumeric() || *c == '-' || *c == '_').collect::<String>())
        .filter(|id| id.len() == 11).map(|id| format!("https://i.ytimg.com/vi/{id}/hqdefault.jpg"));
    page_full(title, None, None, film.as_deref(), body)
}

/// Guides whose Facebook picture is not their first film (BJ Dec 30 2026: JESS CONN keeps the Boats 'N Hoes frame, "fucking perfect
/// the way it is", though Kid Rock's Cowboy now plays first)
const SHARE_PICK: &[(&str, &str)] = &[("jess-conn", "2OjAf3yNKHc")];

/// `page_shared` for a guide, by its slug
pub fn guide_shared(slug: &str, title: &str, body: &str) -> String {
    match SHARE_PICK.iter().find(|(g, _)| *g == slug) {
        Some((_, id)) => page_full(title, None, None, Some(&format!("https://i.ytimg.com/vi/{id}/hqdefault.jpg")), body),
        None => page_shared(title, body),
    }
}

/// The browser and search title: the page's own subject first, then the site name, unless that runs past 80 characters; then the
/// subject alone (OpenSEO crawl, Jan 1 2027, flagged titles over 60; BJ set the limit at 80)
pub(crate) const SITE_NAME: &str = "Pedigreed Yacht Guide";
pub(crate) fn shown_title(title: &str) -> String {
    let full = format!("{title} · {SITE_NAME}");
    if title == SITE_NAME || full.chars().count() > 80 { title.to_string() } else { full }
}

/// Pages that are a piece of writing to read (search engines told so with Article markup)
fn is_article(path: &str) -> bool {
    path.starts_with("/guide/") || path.starts_with("/kittery-point") || matches!(path, "/story" | "/west" | "/luminaries" | "/tall-sea-tales"
        | "/sail/vintage-customs" | "/sail/far-east-built" | "/sail/motor-sailors" | "/builders/great-lakes" | "/ocean-races")
}

/// The section a page sits under, for its breadcrumb trail (only pages that exist)
fn parent(path: &str) -> Option<(&'static str, &'static str)> {
    let first = path.trim_start_matches('/').split('/').next()?;
    if path.trim_start_matches('/').split('/').count() < 2 { return None }
    match first {
        "power" => Some(("/power", "Power yachts")),
        "sail" => Some(("/sail", "Sailing yachts")),
        "builders" => Some(("/builders", "Builders")),
        "fleet" => Some(("/fleet", "State of the Fleet")),
        "kittery-point" => Some(("/kittery-point", "The Captain Nemo boat")),
        _ => None,
    }
}

fn unesc(s: &str) -> String {
    s.replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&#39;", "'").replace("&amp;", "&")
}

/// Search-engine extras for a finished public page, added once on the way out (OpenSEO crawl, Jan 1 2027): its own canonical address
/// when the page did not set one, and structured data (the site on the home page; Article and a breadcrumb trail on the written pieces,
/// the power and sail pages, classes and boats). Nothing a visitor sees changes. `query` is kept only where it picks the page (?kind=).
pub fn seo_head(html: &str, path: &str, query: Option<&str>) -> String {
    let Some(at) = html.find("<title>").filter(|&i| html[..i].contains("<head>")) else { return html.to_string() };
    let base = crate::stripe::public_url().trim_end_matches('/').to_string();
    let path = if path.len() > 1 { path.trim_end_matches('/') } else { path };
    let kind = query.into_iter().flat_map(|q| q.split('&')).find(|kv| kv.starts_with("kind=") && matches!(path, "/builders" | "/designers"));
    let url = format!("{base}{path}{}", kind.map(|k| format!("?{k}")).unwrap_or_default());
    let mut add = String::new();
    if !html[..at].contains(r#"rel="canonical""#) { add += &format!(r#"<link rel="canonical" href="{}">"#, esc(&url)); }
    let title = html[at + 7..].split("</title>").next().map(unesc).unwrap_or_default();
    let headline = title.strip_suffix(&format!(" · {SITE_NAME}")).unwrap_or(&title).to_string();
    let mut ld: Vec<serde_json::Value> = Vec::new();
    if path == "/" {
        ld.push(serde_json::json!({"@context": "https://schema.org", "@type": "WebSite", "name": SITE_NAME, "url": format!("{base}/")}));
    }
    if is_article(path) {
        ld.push(serde_json::json!({"@context": "https://schema.org", "@type": "Article", "headline": headline, "url": url, "inLanguage": "en",
            "publisher": {"@type": "Organization", "name": SITE_NAME, "url": format!("{base}/")}}));
    }
    let crumbs = is_article(path) || ["/power/", "/sail/", "/class/", "/dossier/", "/fleet/"].iter().any(|p| path.starts_with(p));
    if crumbs && !path.ends_with("/mine") {
        let mut items = vec![(format!("{base}/"), "Home".to_string())];
        if let Some((p, name)) = parent(path) { items.push((format!("{base}{p}"), name.to_string())); }
        items.push((url.clone(), headline.clone()));
        let list: Vec<serde_json::Value> = items.iter().enumerate().map(|(i, (u, n))|
            serde_json::json!({"@type": "ListItem", "position": i + 1, "name": n, "item": u})).collect();
        ld.push(serde_json::json!({"@context": "https://schema.org", "@type": "BreadcrumbList", "itemListElement": list}));
    }
    for v in ld { add += &format!(r#"<script type="application/ld+json">{}</script>"#, v.to_string().replace("</", "<\\/")); }
    if add.is_empty() { return html.to_string() }
    format!("{}{add}\n{}", &html[..at], &html[at..])
}

fn page_full(title: &str, description: Option<&str>, canonical: Option<&str>, image: Option<&str>, body: &str) -> String {
    let image = image.map(esc).unwrap_or_else(|| format!("{}/stock/hinckley-bermuda-40-yawl.jpg", crate::stripe::public_url().trim_end_matches('/')));
    // Each page its own search description, from its own opening words (BJ Dec 30 2026, after the SEO audit found one for all 50)
    let own = if description.is_none() { description_from(body) } else { None };
    let description = esc(description.or(own.as_deref()).unwrap_or("Pedigreed Yacht Guide: the sourced pedigree of classic American and heirloom sailing and power yachts, class by class and hull by hull."));
    let canonical = canonical.map(|c| format!(r#"<link rel="canonical" href="{}">"#, esc(c))).unwrap_or_default();
    format!(r#"<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="description" content="{description}">{canonical}
<title>{}</title>
<meta property="og:type" content="website"><meta property="og:site_name" content="Pedigreed Yacht Guide"><meta property="og:title" content="{}">
<meta property="og:description" content="The sourced pedigree of classic American and heirloom yachts, class by class and hull by hull.">
<meta property="og:image" content="{image}"><meta name="twitter:card" content="summary_large_image">
<link rel="icon" href="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 32 32'%3E%3Crect width='32' height='32' rx='6' fill='%233a1c12'/%3E%3Cpath d='M15 4v19H6zM17 8v15h8zM5 25h22l-3 4H8z' fill='%23c9a46b'/%3E%3C/svg%3E"><style>{}{}{}
header.pub .sitename {{ font-family:var(--serif); font-weight:600; font-size:26px; margin:0; letter-spacing:.01em; }}
header.pub .sitename a.home {{ display:flex; flex-direction:column; line-height:1.05; }} .powered {{ font-family:var(--sans); font-size:11px; letter-spacing:.18em; text-transform:uppercase; color:var(--brass); font-weight:600; margin-top:3px; }}
header.pub {{ display:flex; align-items:center; gap:24px; padding:14px 28px; }} header.pub nav {{ background:none; border:0; padding:0; display:flex; gap:18px; }}
header.pub nav a {{ color:#e9dcc6; text-decoration:none; }} .lede {{ font-family:var(--serif); font-size:21px; line-height:1.5; }}
.classes {{ display:grid; grid-template-columns:repeat(auto-fill, minmax(230px, 1fr)); gap:12px; margin:14px 0; }}
h4.yard {{ font-family:var(--serif); font-size:22px; margin:22px 0 0; color:var(--accent); }} .classes a {{ display:block; padding:12px 14px; background:var(--panel); border:1px solid var(--line); border-top:3px solid var(--brass); border-radius:4px; text-decoration:none; color:var(--fg); }}
.classes.builders {{ grid-template-columns:repeat(auto-fill, minmax(150px, 1fr)); }} .builders a {{ text-align:center; }} .builders .yard {{ font-family:var(--serif); font-size:20px; color:var(--accent); }}
.classes a small {{ display:block; color:var(--muted); }} .buy {{ background:var(--panel); border:1px solid var(--brass); border-radius:6px; padding:16px 18px; margin:18px 0; }}
.buy input {{ min-width:240px; }} .locked {{ color:var(--muted); }}
.finder fieldset {{ border:1px solid var(--line); border-radius:4px; margin:10px 0; padding:8px 12px; }} .finder legend {{ font-weight:600; }}
.finder label {{ display:inline-block; margin:4px 14px 4px 0; }} .finder-results li {{ margin:12px 0; }} .pro {{ color:var(--fg); }} table.fleet td, table.fleet th {{ padding:6px 8px; font-size:14px; }} .fleet-page {{ max-width:none; }} .con {{ color:#a0522d; }}
nav.crumbs {{ max-width:1200px; margin:14px auto 0; font-size:15px; }} nav.crumbs a {{ color:var(--accent); text-decoration:none; }}
nav.crumbs a:hover, header.pub nav a:hover {{ text-decoration:underline; }}
header.pub nav {{ overflow:visible; max-height:none; min-height:0; flex-wrap:wrap; }}
@media (max-width: 760px) {{ header.pub {{ flex-wrap:wrap; gap:8px; padding:12px 16px; }} header.pub nav {{ width:100%; gap:4px 16px; font-size:15px; }}
  header.pub nav a {{ padding:4px 0; }} .report table {{ display:block; max-width:100%; overflow-x:auto; }} .report h1 {{ font-size:38px; overflow-wrap:anywhere; }} main {{ padding:0 16px 32px !important; }} }}
</style></head><body style="height:auto;display:block">
<header class="pub"><div class="sitename"><a href="/" class="home">Pedigreed Yacht Guide<small class="powered">Powered by Nala</small></a></div><nav><a href="/">Home</a><a href="/sail">Sail</a><a href="/finder">Finder</a><a href="/fleet">Fleet</a><a href="/voyages">Where in the World</a><a href="/power">Power</a><a href="/builders">Builders</a><a href="/designers">Designers</a><a href="/guide/materials-and-techniques">Materials &amp; Techniques</a><a href="/tall-sea-tales">Tall Sea Tales</a><a href="/services">Yard Services</a><a href="/pricing">Pricing</a><a href="/account">Account</a></nav></header>
<main style="display:block;padding:0 24px 40px">{}</main>{}</body></html>"#,
        esc(&shown_title(title)), esc(title), crate::CSS, crate::report::REPORT_CSS, crate::home::CSS, body, crate::site::footer())
}

/// A page's search description from its own words: the first paragraph after its main heading with some text in it, tags out,
/// cut near 155 characters at a word. None when the page has no such paragraph (the house line is used then).
pub(crate) fn description_from(body: &str) -> Option<String> {
    let rest = &body[body.find("</h1>")? + 5..];
    let mut at = 0;
    while let Some(i) = rest[at..].find("<p") {
        let start = at + i;
        let open_end = start + rest[start..].find('>')? + 1;
        let tag = &rest[start..open_end];
        let close = open_end + rest[open_end..].find("</p>")?;
        at = close + 4;
        if !(tag == "<p>" || tag.starts_with("<p ")) || tag.contains("kicker") || tag.contains("tabs") || tag.contains("warn") { continue; }
        let inner = &rest[open_end..close];
        let mut t = String::new(); let mut linked = 0usize; let mut inside = false; let mut in_link = false;
        let mut tagbuf = String::new();
        for c in inner.chars() { match c {
            '<' => { inside = true; tagbuf.clear() }
            '>' => { inside = false; if tagbuf.starts_with("a ") || tagbuf == "a" { in_link = true } else if tagbuf == "/a" { in_link = false } t.push(' ') }
            _ if inside => tagbuf.push(c),
            _ => { t.push(c); if in_link && !c.is_whitespace() { linked += 1 } } } }
        // a row of links (a page's own menu) is not a description
        if linked * 2 > t.chars().filter(|c| !c.is_whitespace()).count() { continue; }
        let t = t.replace("&amp;", "&").replace("&#39;", "'").replace("&quot;", "\"").replace("&lt;", "<").replace("&gt;", ">").replace("&nbsp;", " ");
        let t = t.split_whitespace().collect::<Vec<_>>().join(" ");
        if t.chars().count() < 50 { continue; }
        if t.chars().count() <= 158 { return Some(t); }
        let cut: String = t.chars().take(155).collect();
        // end on a whole sentence when one ends far enough in
        if let Some(i) = cut.rfind(". ").or_else(|| cut.ends_with('.').then(|| cut.len() - 1)) { if i >= 90 { return Some(cut[..=i].to_string()); } }
        let cut = cut.rsplit_once(' ').map(|(a, _)| a).unwrap_or(&cut).trim_end_matches(|c: char| c == ',' || c == ';' || c == ':');
        return Some(format!("{cut}…"));
    }
    None
}

/// "← All classes" trail above a page; on a boat page it also links the boat's class (the first class link in the page)
pub fn crumbs(body: &str) -> String {
    let class = body.find(r#"<a href="/class/"#).and_then(|i| body[i..].find("</a>").map(|j| body[i..i + j + 4].to_string()));
    format!(r#"<nav class="crumbs"><a href="/#classes">← All classes</a>{}</nav>"#, class.map(|a| format!(" › {a}")).unwrap_or_default())
}

/// Landing page: the preamble and every class with hulls on file
pub async fn landing(conn: &mut PgConnection) -> Result<String> {
    let nums = crate::home::numbers(conn).await?;
    let week = crate::home::boat_of_the_week(conn).await?;
    let mut builders = Vec::new();
    for (kind, all) in [("sail", "/sail"), ("power", "/power")] { builders.push(builder_tiles(conn, kind, all).await?); }
    Ok(landing_page(&nums, &week, &builders))
}

/// The home page from its parts (the database ones gathered by `landing`; the preview passes samples)
pub(crate) fn landing_page(nums: &str, week: &str, builders: &[(i64, String)]) -> String {
    use crate::home;
    // BJ Dec 28 2026: open on boats, not the essay (moved whole to /story); the schooner went with it; About the curator, then Tall Sea Tales at the very bottom (BJ Dec 30 2026)
    let mut h = format!(r#"<article class="report">{}<p class="kicker">Pedigreed Yacht Guide · Powered by Nala</p><h1>What's left of a great tradition</h1>
<p class="lede">The yachts American yards, and a few abroad, built to a standard rather than a price: mostly from the 1950s into the 1990s, with the wooden boats that came before them and the few yards still building that way today. Every surviving hull we can find, who drew her, who built her, who has refit her, where she has been and what the market thinks she is now worth, each fact with its source.</p>"#, home::top_picture());
    h += &home::find_box("");
    h += &home::strip();
    h += nums;
    h += week;
    h += r#"<p class="lede">For nearly half a century after the Second World War, American yards built the best yachts in the world. Then a 1991 luxury tax
and a recession closed many of them. The yards that came through had never built to a price. <a href="/story"><b>Read the whole story →</b></a></p>"#;
    h += r#"<h2>Ways in</h2><ul class="waysin">
<li><a href="/voyages"><b>Where has she been?</b></a> Pick a boat and see her story on a map: where she was built, her races, her films, her stops from AIS.</li>
<li><a href="/finder"><b>The Buyer's Guide</b></a> Tell it what you want in a classic and it shows the classes that fit, with the essays on buying one.</li>
<li><a href="/guide/cheap-classic"><b>How does a boat get in?</b></a> Good designer, good yard, and at least $200,000 all in: the price plus what it takes to put her right.</li>
<li><a href="/power"><b>Power yachts</b></a> Picnic Boats and Talarias, Hatteras and Bertram, Grand Banks, Burger: built to the same standard, kept apart from the sailboats.</li>
</ul>"#;
    h += r#"<h2 id="classes">The builders</h2><p class="muted">This is a curated collection of some of the finest sail and motor yachts from a mostly bygone era of excellence. We have tried to document and preserve the history and tradition of the men and the boats, and of those who still strive to continue the legacy. Pick a builder to see the boats. You'll find sections on the designers and a rich collection of provenance for many individual hulls. We invite you to find your old girl and help tell her story by adding what you know about her. YachtPedigree is both a repository of classic yachts and a research tool for anyone looking to buy a classic with provenance.</p>"#;
    for ((kind, title, all), (n, list)) in [("sail", "Sailing yachts", "/sail"), ("power", "Power yachts", "/power")].into_iter().zip(builders) {
        h += &format!(r#"<h3 id="{kind}">{title} <small class="muted">· {n} classes</small></h3>{list}<p><a href="{all}">See all {n} {} classes →</a></p>"#,
            if kind == "sail" { "sailing" } else { "power" });
    }
    h += r#"<p class="foot">Pedigreed Yacht Guide, powered by Nala. Facts are cited to their sources; broker-claimed facts are marked until verified. Owner names are never published.</p>"#;
    h += r#"<p class="lede"><a href="/about"><b>About the curator</b></a> A Maine-coast sailor picks the boats. His story, and who this site is for.</p>"#;
    h += &home::tales();   // BJ Dec 30 2026: "move the tall sea tales section down to the very bottom"
    h += "</article>";
    h
}

/// "/class/<slug>" form of a class name: "Hinckley Bermuda 40" -> "hinckley-bermuda-40"
pub fn slug(label: &str) -> String {
    let mut out = String::new();
    for ch in label.to_lowercase().chars() {
        if ch.is_ascii_alphanumeric() { out.push(ch) } else if !out.ends_with('-') { out.push('-') }
    }
    out.trim_matches('-').to_string()
}

/// the same rule in SQL, for looking a slug up
pub const SLUG_SQL: &str = "trim(both '-' from regexp_replace(lower(d.label), '[^a-z0-9]+', '-', 'g'))";

/// Renamed classes: the old address opens the class under its new name
const RENAMED: &[(&str, &str)] = &[("lyman-morse-46", "lyman-morse-seguin-44-46"), ("lyman-morse-49", "lyman-morse-seguin-49"),
    ("ta-shing-44", "mason-44"), ("ta-shing-63", "nordhavn-62"), ("ta-shing-63-2000-on", "nordhavn-62-2000-on"),
    ("ta-shing-64", "nordhavn-64"), ("ta-shing-68", "nordhavn-68"),
    ("morris-leigh-30-2000-on", "morris-m29"),
    ("little-harbor-51-pilothouse", "little-harbor-51"), ("lyman-morse-52", "lyman-morse-seguin-52")]; // used only once the class is renamed

/// A class id from a slug or an id (old links keep working); the class with the most hulls wins a shared slug
pub async fn class_id(conn: &mut PgConnection, key: &str) -> Result<Option<String>> {
    if uuid_like(key) { return Ok(Some(key.to_string())); }
    if let Some(id) = class_by_slug(conn, key).await? { return Ok(Some(id)); }
    match RENAMED.iter().find(|(old, _)| *old == key) { Some((_, new)) => class_by_slug(conn, new).await, None => Ok(None) }
}

async fn class_by_slug(conn: &mut PgConnection, key: &str) -> Result<Option<String>> {
    Ok(sqlx::query_scalar(sqlx::AssertSqlSafe(format!(
        "SELECT d.entity_id::text FROM core.entity d LEFT JOIN gold.design_production g ON g.design_id = d.entity_id
          WHERE d.entity_type = 'design' AND d.merged_into IS NULL AND {SLUG_SQL} = $1 ORDER BY coalesce(g.hulls_on_file, 0) DESC LIMIT 1")))
        .bind(key).fetch_optional(&mut *conn).await?)
}

fn uuid_like(s: &str) -> bool { s.len() == 36 && s.chars().all(|c| c.is_ascii_hexdigit() || c == '-') }

/// The home page: every builder of that kind with hulls on file, by name only, each a link to her classes on /sail or /power
/// (BJ Dec 12 2026: no classes on the front page, too busy). "Other yards" is on the full list only.
async fn builder_tiles(conn: &mut PgConnection, kind: &str, page: &str) -> Result<(i64, String)> {
    let rows: Vec<(String, String)> = sqlx::query_as("SELECT g.design_id::text, g.design FROM gold.design_production g
          WHERE g.hulls_on_file > 0 AND gold.design_kind(g.design_id) = $1").bind(kind).fetch_all(&mut *conn).await?;
    let mut yards: Vec<String> = yard_and_length(conn, &rows).await?.into_values().map(|y| y.0).filter(|y| y != "Other yards").collect();
    yards.sort_by(|a, b| crate::order::natural_cmp(a, b));
    yards.dedup();
    // release.sh reads the yards off the home page by class="yard">
    let tiles: String = yards.iter().map(|y| format!(r#"<a href="{page}#yard-{}"><b class="yard">{}</b></a>"#, slug(y), esc(y))).collect();
    Ok((rows.len() as i64, format!(r#"<div class="classes builders">{tiles}</div>"#)))
}

/// sail, power or motorsailer classes with hulls on file, as cards (gold.design_kind, migration 74: no vessel_type = sail)
pub async fn class_cards(conn: &mut PgConnection, kind: &str, style: Option<&str>) -> Result<(i64, String)> {
    let rows = sqlx::query("SELECT g.design_id::text, g.design, g.hulls_on_file, g.first_year, g.last_year, count(*) OVER () FROM gold.design_production g
          WHERE g.hulls_on_file > 0 AND gold.design_kind(g.design_id) = $1
            AND NOT EXISTS (SELECT 1 FROM core.claim a WHERE a.entity_id = g.design_id AND a.attribute = 'admission_status'
                   AND a.value_text = 'rejected' AND a.status = 'accepted' AND a.recorded_to IS NULL)
            AND ($2::text IS NULL OR EXISTS (SELECT 1 FROM core.claim ps WHERE ps.entity_id = g.design_id AND ps.attribute = 'power_style'
             AND ps.value_text = $2 AND ps.status = 'accepted' AND ps.recorded_to IS NULL))
          ORDER BY g.hulls_on_file DESC, g.design").bind(kind).bind(style).fetch_all(&mut *conn).await?;
    let total: i64 = rows.first().map(|r| r.get(5)).unwrap_or(0);
    let list = rows.iter().map(|r| {
        let (id, name, n, a, b): (String, String, i64, Option<i32>, Option<i32>) = (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4));
        let card = card(&name, &name, n, a, b);
        (id, name, card)
    }).collect();
    Ok((total, by_yard(conn, list).await?))
}

fn card(label: &str, shown: &str, n: i64, a: Option<i32>, b: Option<i32>) -> String {
    let years = match (a, b) { (Some(a), Some(b)) if a != b => format!("{a}–{b}"), (Some(a), _) => a.to_string(), _ => String::new() };
    format!(r#"<a href="/class/{}"><b>{}</b><small>{n} hull{} on file{}</small></a>"#, slug(label), esc(shown), if n == 1 { "" } else { "s" },
        if years.is_empty() { String::new() } else { format!(" · {years}") })
}

/// The length a class goes by: the number in her name ("Bermuda 40", "OC42", "37A"); three digits are a model number ("Sabre 362", "Swan 371")
pub fn name_length(label: &str) -> Option<f64> {
    let l = label.trim_end_matches(" (2000 on)");
    let mut run = String::new();
    for c in l.chars().chain(std::iter::once(' ')) {
        if c.is_ascii_digit() { run.push(c); continue }
        if run.len() == 2 { if let Ok(v) = run.parse::<f64>() { if v >= 18.0 { return Some(v) } } }
        run.clear();
    }
    None
}

/// Yard and length of each class, for listing (BJ Dec 2: by yard, then by length, shortest first). Length: the design's published
/// length, else the number in her name, else the median registered length
pub async fn yard_and_length(conn: &mut PgConnection, classes: &[(String, String)]) -> Result<std::collections::HashMap<String, (String, f64)>> {
    let ids: Vec<String> = classes.iter().map(|c| c.0.clone()).collect();
    let rows: Vec<(String, Option<String>, Option<f64>, Option<f64>)> = sqlx::query_as("SELECT d.id,
            (SELECT min(p.label) FROM core.relationship r JOIN core.entity p ON p.entity_id = r.to_entity AND p.merged_into IS NULL
              WHERE r.from_entity = d.id::uuid AND r.rel_type = 'built_by' AND r.status = 'accepted' AND r.recorded_to IS NULL),
            (SELECT c.value_num::float8 FROM core.claim c WHERE c.entity_id = d.id::uuid AND c.attribute = 'loa_ft' AND c.status = 'accepted' AND c.recorded_to IS NULL
                AND coalesce(c.basis, '') <> 'class_proxy' ORDER BY c.recorded_from DESC LIMIT 1),
            (SELECT c.value_num::float8 FROM core.claim c WHERE c.entity_id = d.id::uuid AND c.attribute = 'loa_ft' AND c.status = 'accepted' AND c.recorded_to IS NULL
                ORDER BY c.recorded_from DESC LIMIT 1)
          FROM unnest($1::text[]) AS d(id)").bind(&ids).fetch_all(&mut *conn).await?;
    let facts: std::collections::HashMap<String, (Option<String>, Option<f64>, Option<f64>)> = rows.into_iter().map(|r| (r.0, (r.1, r.2, r.3))).collect();
    let first = |l: &str| l.split_whitespace().next().unwrap_or("").to_lowercase();
    // a class with no yard on file joins the yard its name shares with the others ("Hinckley 43" -> Hinckley)
    let mut named: std::collections::HashMap<String, String> = Default::default();
    for (id, l) in classes { if let Some(Some(y)) = facts.get(id).map(|f| f.0.clone()) { if first(&y) == first(l) { named.insert(first(l), y); } } }
    for (id, l) in classes { if let Some(Some(y)) = facts.get(id).map(|f| f.0.clone()) { named.entry(first(l)).or_insert(y); } }
    Ok(classes.iter().map(|(id, l)| {
        let (yard, own, median) = facts.get(id).cloned().unwrap_or_default();
        let yard = yard.or_else(|| named.get(&first(l)).cloned()).unwrap_or_else(|| "Other yards".into());
        (id.clone(), (yard, own.or_else(|| name_length(l)).or(median).unwrap_or(999.0)))
    }).collect())
}

/// Yard A to Z ("Other yards" last), then the class name A to Z, numbers by value (BJ Dec 9 2026: every list alphanumeric; the length
/// is no longer used, so a Mark still follows her base boat by name)
pub fn listing_order(a: (&str, f64, &str), b: (&str, f64, &str)) -> std::cmp::Ordering {
    use crate::order::natural_cmp;
    (a.0 == "Other yards").cmp(&(b.0 == "Other yards")).then_with(|| natural_cmp(a.0, b.0)).then_with(|| natural_cmp(a.2, b.2))
}

/// Cards under a heading for each yard, A to Z ("Other yards" last); within a yard A to Z by class name
async fn by_yard(conn: &mut PgConnection, list: Vec<(String, String, String)>) -> Result<String> {
    let keys: Vec<(String, String)> = list.iter().map(|x| (x.0.clone(), x.1.clone())).collect();
    let at = yard_and_length(conn, &keys).await?;
    let mut list: Vec<(String, f64, String, String)> = list.into_iter().map(|(id, name, card)| { let (y, l) = at.get(&id).cloned().unwrap_or(("Other yards".into(), 999.0)); (y, l, name, card) }).collect();
    list.sort_by(|a, b| listing_order((&a.0, a.1, &a.2), (&b.0, b.1, &b.2)));
    let mut h = String::new();
    let mut yard = String::new();
    for (y, _, _, card) in &list {
        if *y != yard { if !yard.is_empty() { h += "</div>" } h += &format!(r#"<h4 class="yard" id="yard-{}">{}</h4>{}<div class="classes">"#, slug(y), esc(y), affiliated(y)); yard = y.clone(); }
        h += card;
    }
    Ok(if yard.is_empty() { r#"<div class="classes"></div>"#.into() } else { h + "</div>" })
}

/// What a yard belongs with, said beside its heading (BJ Dec 15 2026: Back Cove, "affiliated with Sabre")
fn affiliated(yard: &str) -> &'static str {
    if yard == "Back Cove Yachts" { r#"<p class="muted">Affiliated with Sabre Yachts</p>"# } else { "" }
}

/// The post-millennial classics of one kind (BJ Dec 2 2026: "post millennial classics that carry on the tradition"): the classes
/// set aside as modern (built 2000 on, migration 69), as cards; kept out of the classic figures
pub async fn modern_cards(conn: &mut PgConnection, kind: &str, style: Option<&str>) -> Result<(i64, String)> {
    let rows = sqlx::query(
        "WITH d AS (SELECT e.entity_id, e.label FROM core.entity e WHERE e.entity_type = 'design' AND e.merged_into IS NULL AND gold.is_modern(e.entity_id)
                      AND NOT EXISTS (SELECT 1 FROM core.claim a WHERE a.entity_id = e.entity_id AND a.attribute = 'admission_status'
                             AND a.value_text = 'rejected' AND a.status = 'accepted' AND a.recorded_to IS NULL)
                      AND gold.design_kind(e.entity_id) = $1
                      AND ($2::text IS NULL OR EXISTS (SELECT 1 FROM core.claim ps WHERE ps.entity_id = e.entity_id AND ps.attribute = 'power_style'
             AND ps.value_text = $2 AND ps.status = 'accepted' AND ps.recorded_to IS NULL))),
              h AS (SELECT r.to_entity AS did, (SELECT c.value_num::int FROM core.claim c WHERE c.entity_id = r.from_entity AND c.attribute = 'year_built'
                             AND c.recorded_to IS NULL AND c.status <> 'rejected' ORDER BY c.status = 'accepted' DESC LIMIT 1) AS y
                      FROM core.relationship r JOIN core.entity x ON x.entity_id = r.from_entity AND x.merged_into IS NULL
                     WHERE r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected' AND r.to_entity IN (SELECT entity_id FROM d)
                       AND NOT EXISTS (SELECT 1 FROM core.claim a WHERE a.entity_id = r.from_entity AND a.attribute = 'admission_status'
                                         AND a.value_text = 'rejected' AND a.status = 'accepted' AND a.recorded_to IS NULL))
         SELECT d.entity_id::text, d.label, count(*), min(h.y), max(h.y) FROM d JOIN h ON h.did = d.entity_id GROUP BY d.entity_id, d.label ORDER BY count(*) DESC, d.label")
        .bind(kind).bind(style).fetch_all(&mut *conn).await?;
    let n = rows.len() as i64;
    let list = rows.iter().map(|r| {
        let (id, label, hulls, a, b): (String, String, i64, Option<i32>, Option<i32>) = (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4));
        let c = card(&label, label.trim_end_matches(" (2000 on)"), hulls, a, b);
        (id, label, c)
    }).collect();
    Ok((n, by_yard(conn, list).await?))
}

/// The heading and lead for the post-millennial classics, on the Sail and Power pages and their class pages
// BJ Dec 29 2026: renamed from "Post-millennial classics that carry on the tradition"
pub const POST_MILLENNIAL: &str = "Future classics: modern builds in the old-school aesthetic";
pub const POST_MILLENNIAL_LEAD: &str = "Built from 2000 on with the lines of the classics: sheer, overhangs and varnish above the water, a modern keel and rig below. \
    Hoek Design and Spirit Yachts lead them, with the old yards that carry their own names forward. We keep them apart so the classic figures stay classic.";

/// /sail and /power: every class of that kind
pub async fn class_list(conn: &mut PgConnection, kind: &str) -> Result<String> {
    let (n, list) = class_cards(conn, kind, None).await?;
    let has_era: bool = sqlx::query_scalar("SELECT to_regprocedure('gold.is_modern(uuid)') IS NOT NULL").fetch_one(&mut *conn).await?;
    let modern = if has_era {
        match modern_cards(conn, kind, None).await? {
            (0, _) => String::new(),
            (m, cards) => format!(r#"<h2 id="post-millennial">{POST_MILLENNIAL}</h2><p class="muted">{POST_MILLENNIAL_LEAD} {m} classes.</p>{cards}"#),
        }
    } else { String::new() };
    let (title, other, other_t) = if kind == "power" { ("Power yachts", "/sail", "sailing yachts") } else { ("Sailing yachts", "/power", "power yachts") };
    let art = if kind == "power" { crate::stock::power_banner("power list", None, esc) } else { String::new() };
    // BJ Dec 15 2026: VENDETTA, a modern commuter in the old style, on the power page
    let vendetta = if kind == "power" { crate::videos::fill_films(include_str!("../editorial/power_vendetta.html")) } else { String::new() };
    // motor sailors are a part of sail, trawlers a part of power: no tabs of their own (BJ Dec 2)
    let splits = if kind == "power" { power_splits(conn).await?.iter().filter(|p| p.0 != "trawlers")
        .map(|(a, t)| format!(r#"<p class="subcats"><a href="/power/{a}">{t} →</a></p>"#)).collect::<String>() } else { String::new() };
    let sub = if kind == "power" { r#"<p class="subcats"><b>Within power:</b> <a href="/power/trawlers">Trawlers →</a></p>{splits}<p class="subcats"><a href="/builders?kind=power#b-riva">Riva, the Italian Hinckley →</a></p><p class="subcats"><a href="/guide/chris-craft-runabouts">Chris-Craft, the American Rivas →</a></p><p class="subcats"><a href="/guide/dunkirk-little-ships">The Little Ships of Dunkirk →</a></p>"#.replace("{splits}", &splits) }
              else { r##"<p class="subcats"><b>Within sail:</b> <a href="/sail/motor-sailors">Classic Motor Sailors →</a></p><p class="subcats"><a href="#more">More about sail ↓</a></p>"##.to_string() };
    // BJ Dec 16 2026: "I want all these but they should not be heading up the page"
    let more = if kind == "power" { "" } else { r#"<h2 id="more">More about sail</h2><p class="subcats"><a href="/sail/far-east-built">New England Style, Far East Built →</a></p><p class="subcats"><a href="/sail/vintage-customs">Vintage customs and small runs →</a></p><p class="subcats"><a href="/west">WEST: the iceboat glue that changed boatbuilding →</a></p><p class="subcats"><a href="/guide/ten-metres">The 10 Metres: the ones still with us →</a></p><p class="subcats"><a href="/class/sangermani-s-s-56">PATRICIAN TIGER, the Sangermani →</a></p><p class="subcats"><a href="/class/de-dood-s-s-42">LUCKY STAR, the Steinway that sails →</a></p><p class="subcats"><a href="/guide/yanks-and-dutchmen">These Yanks and Dutchmen do it right for you →</a></p>"# };
    Ok(format!(r#"<article class="report"><p class="kicker">Pedigreed Yacht Guide</p><h1>{title}</h1>{art}<p class="muted">{n} classes with hulls on file,
by yard, A to Z. Free Class Profiles; a full Hull Dossier on any boat is available to buy. Not sure where to start? Try the <a href="/finder">Classic Buyer's Guide</a>. Looking for <a href="{other}">{other_t}</a>?</p>{sub}{vendetta}{list}{modern}{more}</article>"#))
}

/// /sail/motor-sailors: the Classic Motor Sailors (BJ Dec 2 2026), built up to and including 2010; every class, hulls on file or not
pub async fn motor_sailors(conn: &mut PgConnection) -> Result<String> {
    let rows = sqlx::query("SELECT e.entity_id::text, e.label, coalesce(g.hulls_on_file, 0)::bigint, g.first_year, g.last_year,
              (SELECT c.value_num::int FROM core.claim c WHERE c.entity_id = e.entity_id AND c.attribute = 'design_year' AND c.status = 'accepted' AND c.recorded_to IS NULL LIMIT 1)
           FROM core.entity e LEFT JOIN gold.design_production g ON g.design_id = e.entity_id
          WHERE e.entity_type = 'design' AND e.merged_into IS NULL AND gold.design_kind(e.entity_id) = 'motorsailer' AND NOT gold.is_modern(e.entity_id)
            AND NOT EXISTS (SELECT 1 FROM core.claim a WHERE a.entity_id = e.entity_id AND a.attribute = 'admission_status'
                   AND a.value_text = 'rejected' AND a.status = 'accepted' AND a.recorded_to IS NULL)
          ORDER BY 2").fetch_all(&mut *conn).await?;
    let mut cards = Vec::new();
    for r in &rows {
        let (id, name, n, a, b, y): (String, String, i64, Option<i32>, Option<i32>, Option<i32>) = (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4), r.get(5));
        let years = match (a, b) { (Some(a), Some(b)) if a != b => format!(" · {a}–{b}"), (Some(a), _) => format!(" · {a}"),
            _ => y.map(|y| format!(" · design of {y}")).unwrap_or_default() };
        let hulls = match n { 0 => "no hulls on file yet".to_string(), 1 => "1 hull on file".into(), n => format!("{n} hulls on file") };
        let c = format!(r#"<a href="/class/{}"><b>{}</b><small>{hulls}{years}</small></a>"#, slug(&name), esc(&name));
        cards.push((id, name, c));
    }
    let list = by_yard(conn, cards).await?;
    Ok(format!(r#"<article class="report"><p class="kicker"><a href="/sail">Sail</a> › Motor sailors</p><h1>Classic Motor Sailors</h1>
<p class="lede">Sailing yachts built to go well under power too, through 2010. A sailing design with two engines counts; one with a single engine is here only
when a source explicitly calls her a motor sailor. Many sailors move to one in later years.</p>
<p class="muted">{} classes. Free Class Profiles; a full Hull Dossier on any boat is available to buy. Looking for <a href="/sail">sailing yachts</a> or
<a href="/power">power yachts</a>?</p>{list}</article>"#, rows.len()))
}

/// /sail/far-east-built (BJ Dec 13 2026): Mason and Hylas, New England style boats built in Taiwan, as a group of their own. The
/// classes stay on /sail too. Little Harbor is NOT here, though some were built in Taiwan: BJ keeps her classes together as one set.
/// (heading, class names starting with, what we say)
const FAR_EAST: &[(&str, &str, &str)] = &[
    ("Mason", "Mason ", "Drawn by Al Mason, whose long career included work with Carl Alberg, John Alden, Philip Rhodes and Sparkman &amp; Stephens, and built by Ta Shing
in Tainan, Taiwan. The 43 came first, in 1978; the 44 followed in 1985."),
    ("Hylas", "Hylas ", "Built by Queen Long Marine in Kaohsiung, Taiwan, under the Hylas name since 1984. The 49 grew out of a Sparkman &amp; Stephens design,
the Stevens 47. Larger boats that followed, such as the 54 and the 70, were drawn by German Frers."),
];

pub async fn far_east(conn: &mut PgConnection) -> Result<String> {
    let mut body = String::new();
    for (yard, starts, about) in FAR_EAST {
        let rows: Vec<(String, i64, Option<i32>, Option<i32>)> = sqlx::query_as(
            "SELECT d.label, count(*), min(h.y), max(h.y) FROM core.entity d JOIN LATERAL (
                    SELECT (SELECT c.value_num::int FROM core.claim c WHERE c.entity_id = r.from_entity AND c.attribute = 'year_built'
                              AND c.recorded_to IS NULL AND c.status <> 'rejected' ORDER BY c.status = 'accepted' DESC LIMIT 1) AS y
                      FROM core.relationship r JOIN core.entity x ON x.entity_id = r.from_entity AND x.merged_into IS NULL
                     WHERE r.to_entity = d.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
                       AND NOT EXISTS (SELECT 1 FROM core.claim a WHERE a.entity_id = r.from_entity AND a.attribute = 'admission_status'
                                         AND a.value_text = 'rejected' AND a.status = 'accepted' AND a.recorded_to IS NULL)) h ON true
              WHERE d.entity_type = 'design' AND d.merged_into IS NULL AND starts_with(d.label, $1)
                AND NOT EXISTS (SELECT 1 FROM core.claim a WHERE a.entity_id = d.entity_id AND a.attribute = 'admission_status'
                       AND a.value_text = 'rejected' AND a.status = 'accepted' AND a.recorded_to IS NULL)
              GROUP BY d.label").bind(*starts).fetch_all(&mut *conn).await?;
        if rows.is_empty() { continue }
        let mut rows = rows;
        rows.sort_by(|a, b| crate::order::natural_cmp(&a.0, &b.0));
        let cards: String = rows.iter().map(|(l, n, a, b)| card(l, l, *n, *a, *b)).collect();
        body += &format!(r#"<h2 id="{}">{yard}</h2><p>{about}</p><div class="classes">{cards}</div>"#, slug(yard));
    }
    Ok(format!(r#"<article class="report"><p class="kicker"><a href="/sail">Sail</a> › Far East built</p><h1>New England Style, Far East Built</h1>
<p class="lede">These yachts have the look and manners of the New England cruising boats on the rest of this site, but they were built in Taiwan.
We give them a page of their own so that it is plain where they come from.</p>{body}
<h2 id="reputation">The reputation, good and bad</h2>
<p>When the first boats came out of Taiwan, the word on the docks was that the yards laid up good, heavy hulls and did fantastic joiner work,
but had not yet learned corrosion or mechanical systems. This is what was said of the early Taiwan boats as a whole, not a finding on any Mason or Hylas.
Ask about it, boat by boat.</p>
<ul><li><b>Fuel tanks.</b> Many early boats had black iron tanks. They rust, often from the outside in, where water gets down to them from the deck.
On some boats the cabin sole has to be torn out to replace them. Ask what her tanks are made of, how old they are, and how they would come out.
A boat whose tanks have already been done is worth more than one whose tanks have not.</li>
<li><b>Metal and wiring.</b> Have the surveyor look hard at the fittings, the plumbing and the wiring, and ask what has been replaced since she was new.</li>
<li><b>Teak below.</b> Acres of it, beautifully fitted. Some sailors love it; others find it dark and dreary. Go below on a gray day before you decide,
and bring whoever will be living aboard with you.</li></ul>
<p class="muted">Free Class Profiles; a full Hull Dossier on any boat is available to buy. See all <a href="/sail">sailing yachts</a>.</p></article>"#))
}

/// /builders/great-lakes (BJ Dec 14 2026): the sweet water yards and how tied up they are with the classic boats. The yards stay on
/// /builders and the classes on /sail and /power as well. (heading, place, class names starting with, what we say)
const GREAT_LAKES: &[(&str, &str, &[&str], &str)] = &[
    ("Tartan", "Grand River and Fairport Harbor, Ohio, on Lake Erie", &["Tartan "], "Gordon Douglass and Ray McLeod built small racing boats at Grand River. In 1960 they joined with Charlie Britton
to build a 27-foot cruising boat in the new material, fiberglass, and went to Sparkman &amp; Stephens for the design. Good Old Boat magazine calls the Tartan 27 that firm's first
design for fiberglass. She came out in 1961 and 712 were built. After a fire took the plant in January 1971, Britton formed Tartan Marine and carried on. Sparkman &amp; Stephens
drew the larger Tartans below too. Ted Hood, of Marblehead, Massachusetts, drew another for the yard, the Black Watch 37."),
    ("Kanter", "St. Thomas, Ontario, near Lake Erie", &["Kanter "], "Manfred Kanter learned his trade as an apprentice in Germany, then started his own yard in Ontario, building in welded metal, one owner at a time.
Chuck Paine, of Camden, Maine, drew his aluminum passagemakers, the 53 <em>Cancan</em> and the Bougainvillea 62 among them: Maine on paper, Ontario in metal."),
    ("Gozzard", "Goderich, Ontario, on Lake Huron", &["Gozzard "], "Ted Gozzard came from Sheffield, England, a carpenter and joiner. He started Bayfield Boat Yard in 1970, then his own yard in Goderich,
where he shaped his hulls by carving a wooden model and trusting his eye. Clipper bow, bowsprit, a sweeping sheer. The family still runs the yard."),
    ("C&amp;C", "Niagara-on-the-Lake and Oakville, Ontario, on Lake Ontario", &["C&C "], "George Cuthbertson and George Cassian opened a design office in 1961. In 1969 it joined with three boatyards, Hinterhoeller, Bruckmann and
Belleville Marine, to become C&amp;C Yachts. They built a second plant in Middletown, Rhode Island, and drew boats for others: the <a href=\"/class/baltic-39\">Baltic 39</a>, built in Finland,
is a Great Lakes design. After the fire of 1994 the name went to Tartan's owners in Ohio."),
    ("Whitby", "Whitby, Ontario, on Lake Ontario", &["Alberg 37", "Whitby 42"], "Kurt Hansen came from Denmark and started out importing boats. In 1960 he bought a plant in Whitby and went into fiberglass. For the Alberg 30 and the
Alberg 37 he used Carl Alberg, the same man who drew the Cape Dorys for Massachusetts.</p>
<p>For the <a href=\"/class/whitby-42\">Whitby 42</a> he went to Ted Brewer, an Ontario man who had learned the trade at the Luders yard in Stamford, Connecticut, and had opened his office in Brooklin, Maine."),
    ("Palmer Johnson", "Sturgeon Bay, Wisconsin, on Lake Michigan", &["Palmer Johnson "], "The yard goes back to 1918. Pat Haggerty, of Texas Instruments, bought it in 1961, and under him it became known for building in aluminum.
The Sturgeon Bay yard closed in 2015."),
    ("Burger", "Manitowoc, Wisconsin, on Lake Michigan", &["Burger "], "Henry Burger started out in 1863 building Mackinaw fishing boats. In 1938 the Burger yard launched <em>Tamaris</em>, an 81-foot ketch it calls the country's first
all-welded steel auxiliary. In 1957 came <em>Dyna</em>, a 58-foot aluminum yawl by Sparkman &amp; Stephens, which the yard says was the first Great Lakes yacht to win the Newport to Bermuda Race.
The doors shut in November 1990. It opened again in February 1993 and is still building."),
];

pub async fn great_lakes(conn: &mut PgConnection) -> Result<String> {
    let mut body = String::new();
    for (yard, place, starts, about) in GREAT_LAKES {
        let starts: Vec<String> = starts.iter().map(|s| s.to_string()).collect();
        let mut rows: Vec<(String, i64, Option<i32>, Option<i32>)> = sqlx::query_as(
            "SELECT d.label, count(*), min(h.y), max(h.y) FROM core.entity d JOIN LATERAL (
                    SELECT (SELECT c.value_num::int FROM core.claim c WHERE c.entity_id = r.from_entity AND c.attribute = 'year_built'
                              AND c.recorded_to IS NULL AND c.status <> 'rejected' ORDER BY c.status = 'accepted' DESC LIMIT 1) AS y
                      FROM core.relationship r JOIN core.entity x ON x.entity_id = r.from_entity AND x.merged_into IS NULL
                     WHERE r.to_entity = d.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
                       AND NOT EXISTS (SELECT 1 FROM core.claim a WHERE a.entity_id = r.from_entity AND a.attribute = 'admission_status'
                                         AND a.value_text = 'rejected' AND a.status = 'accepted' AND a.recorded_to IS NULL)) h ON true
              WHERE d.entity_type = 'design' AND d.merged_into IS NULL AND EXISTS (SELECT 1 FROM unnest($1::text[]) s WHERE starts_with(d.label, s))
                AND NOT gold.is_modern(d.entity_id)
                AND NOT EXISTS (SELECT 1 FROM core.claim a WHERE a.entity_id = d.entity_id AND a.attribute = 'admission_status'
                       AND a.value_text = 'rejected' AND a.status = 'accepted' AND a.recorded_to IS NULL)
              GROUP BY d.label").bind(&starts).fetch_all(&mut *conn).await?;
        rows.sort_by(|a, b| crate::order::natural_cmp(&a.0, &b.0));
        let cards: String = rows.iter().map(|(l, n, a, b)| card(l, l, *n, *a, *b)).collect();
        body += &format!(r#"<h2 id="{}">{yard}</h2><p class="muted">{place}</p><p>{about}</p>"#, slug(&yard.replace("&amp;", "&")));
        if !cards.is_empty() { body += &format!(r#"<div class="classes">{cards}</div>"#); }
    }
    Ok(format!(r#"<article class="report"><p class="kicker"><a href="/builders">Builders</a> › Great Lakes</p><h1>The Sweet Water Seas</h1>
<p class="lede">Some of the finest salt water yachts in this collection were built a long way from salt water, on the shores of the Great Lakes.</p>
<p>Follow any one of these yards back and you run into the same names that run through the New England boats. Sparkman &amp; Stephens drew for Ohio and Wisconsin.
Chuck Paine drew in Maine for a builder in Ontario. Carl Alberg drew for Massachusetts and for Ontario. Ted Hood of Marblehead drew for Ohio.
And it ran the other way too: C&amp;C of Ontario opened a plant in Rhode Island. The designers, the builders and the boats went back and forth, and the two traditions are hard to pull apart.</p>
<h2 id="materials">New ways to build</h2>
<p>The lakes were also where a good deal of the new was tried: welded steel and aluminum at Manitowoc, and fiberglass at Grand River, when many yards were still planking in wood.</p>
{body}
<h2 id="fresh-water">Why a fresh water boat is worth looking for</h2>
<p>The season on the lakes is short, and fresh water is far easier on a boat than salt. In the curator's view, a boat that has spent most of her life on the Great Lakes comes out of it much better than
her sister on the coast, and is worth a premium. Built there is not the same as kept there, though: plenty of these boats went straight to the sea. Ask where she has lived, year by year, and have the surveyor check.</p>
<p class="muted">These yards are also listed with <a href="/builders">all the builders</a>.</p></article>"#))
}

/// The splits of the power side (BJ Dec 15 2026): address, power_style, title, a line under the title, and the write-up once the curator has one.
/// Trawlers and sport fishermen are his for now; the others are stubs, which show on /power and in the sitemap as soon as a class is marked with the style
pub const POWER_SPLITS: &[(&str, &str, &str, &str, &str)] = &[
    ("trawlers", "trawler", "Trawlers", "", ""),
    ("sport-fishermen", "sportfisherman", "Sport fishermen", "Built to run offshore, raise big fish and bring everybody home.", include_str!("../editorial/power_sportfishermen.html")),
    ("downeasters", "downeast", "Downeasters", "Yachts that kept the lines of the Maine lobster boat.", ""),
    ("express-cruisers", "express", "Express cruisers", "Low, quick boats with the helm and the living space close to one level.", ""),
    ("sedans", "sedan", "Sedans", "The main cabin is up on deck, with windows all around.", include_str!("../editorial/power_sedans.html")),
    ("convertibles", "convertible", "Convertibles", "Cruising boats with a fishing cockpit. The offshore ones are with the <a href=\"/power/sport-fishermen\">sport fishermen</a>.", ""),
    ("cabin-cruisers", "cabin cruiser", "Cabin cruisers", "Powerboats with berths, a galley and a head, for a weekend or longer.", ""),
    ("motor-yachts", "motor yacht", "Motor yachts", "The big ones, built for living aboard.", ""),
];

/// The splits that have a class with boats on file
pub async fn power_splits(conn: &mut PgConnection) -> Result<Vec<(&'static str, &'static str)>> {
    let styles: Vec<String> = sqlx::query_scalar("SELECT DISTINCT ps.value_text FROM core.claim ps JOIN core.entity d ON d.entity_id = ps.entity_id AND d.entity_type = 'design' AND d.merged_into IS NULL
          WHERE ps.attribute = 'power_style' AND ps.status = 'accepted' AND ps.recorded_to IS NULL AND ps.value_text IS NOT NULL
            AND EXISTS (SELECT 1 FROM core.relationship r WHERE r.to_entity = d.entity_id AND r.rel_type = 'instance_of_design' AND r.status = 'accepted' AND r.recorded_to IS NULL)")
        .fetch_all(&mut *conn).await?;
    Ok(POWER_SPLITS.iter().filter(|p| styles.iter().any(|s| s == p.1)).map(|p| (p.0, p.2)).collect())
}

/// /power/<split>: the power classes of that style, classic then 2000 on; None when there is no such split
pub async fn power_split(conn: &mut PgConnection, page: &str) -> Result<Option<(&'static str, String)>> {
    let Some(&(key, style, title, line, story)) = POWER_SPLITS.iter().find(|p| p.0 == page) else { return Ok(None) };
    let (n, list) = class_cards(conn, "power", Some(style)).await?;
    let (m, cards) = modern_cards(conn, "power", Some(style)).await?;
    let art = crate::stock::power_banner(key, Some(style), esc);
    let modern = if m == 0 { String::new() } else {
        format!(r#"<h2 id="post-millennial">{POST_MILLENNIAL}</h2><p class="muted">{POST_MILLENNIAL_LEAD} {m} classes.</p>{cards}"#) };
    let lead = if line.is_empty() { String::new() } else { format!(r#"<p class="lede">{line}</p>"#) };
    let story = crate::videos::fill_films(story);
    let count = if n + m == 0 { "None on file yet.".to_string() } else if n == 0 { "The ones on file so far were built from 2000 on.".to_string() } else {
        format!("{n} class{} with hulls on file, by yard, A to Z. Free Class Profiles; a full Hull Dossier on any boat is available to buy.", if n == 1 { "" } else { "es" }) };
    Ok(Some((title, format!(r#"<article class="report"><p class="kicker"><a href="/power">Power</a> › {title}</p><h1>{title}</h1>{art}{lead}{story}
<p class="muted">{count}
See all <a href="/power">power yachts</a>.</p>{list}{modern}</article>"#))))
}

/// Hull Dossier: full when this checkout paid for this boat; otherwise a preview with the purchase box
/// The full (paid or unlocked) dossier: the report plus the paid sections before the closing of the article
async fn full_dossier(conn: &mut PgConnection, hull: &str, cs: Option<&str>) -> Result<String> {
    let full = crate::report::render(conn, hull).await?;
    // "Where she has been" goes in before the closing of the dossier article
    let at = full.rfind("</article>").unwrap_or(full.len());
    Ok(format!("{}{}{}{}", &full[..at], crate::voyages::dossier_section(conn, hull, cs).await?,
        crate::races::dossier_section(conn, hull).await? + &crate::provenance::section(conn, hull).await? + &crate::estimate::section(conn, hull).await?, &full[at..]))
}

/// A member's unlocked dossiers (member.entitlement 'dossier_unlocked': bought with a credit, or an owner's reward)
pub async fn unlocked(conn: &mut PgConnection, member: &str, hull: &str) -> Result<bool> {
    Ok(sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM member.entitlement WHERE customer_id::text = $1 AND hull_id::text = $2
                             AND kind = 'dossier_unlocked' AND (valid_until IS NULL OR valid_until > now()))")
        .bind(member).bind(hull).fetch_one(&mut *conn).await?)
}

pub async fn dossier(conn: &mut PgConnection, hull: &str, checkout: Option<&str>, member: Option<&str>) -> Result<String> {
    if let Some(m) = member {
        if unlocked(conn, m, hull).await? { return full_dossier(conn, hull, None).await; }
    }
    if let Some(cs) = checkout {
        match crate::stripe::paid_for(conn, hull, cs).await? {
            Some(true) => return full_dossier(conn, hull, Some(cs)).await,
            Some(false) => return Ok(format!(r#"<article class="report"><h1>Payment received</h1><p>Stripe is confirming your payment. This page
                will show the full dossier in a moment: <a href="/dossier/{hull}?cs={}">refresh</a>.</p></article>"#, esc(cs))),
            None => {} // not a checkout for this boat: fall through to the preview
        }
    }
    let full = crate::report::render(conn, hull).await?;
    // the preview is everything above the first section: name, class, completeness, headline figures, the class picture
    let cut = full.find("<h2>").unwrap_or(full.len());
    let (pct, min): (i32, f64) = sqlx::query_as(
        "SELECT gold.dossier_completeness($1::uuid), (SELECT value::float8 FROM member.setting WHERE name = 'min_dossier_pct')")
        .bind(hull).fetch_one(&mut *conn).await?;
    let sections: Vec<String> = sqlx::query_scalar("SELECT section FROM gold.dossier_sections($1::uuid) WHERE filled")
        .bind(hull).fetch_all(&mut *conn).await?;
    let can_buy = (pct as f64) >= min;
    let price = if can_buy { crate::site::dossier_price(conn).await? } else { None };
    let mut h = full[..cut].to_string();
    if can_buy { h = h.replacen("<!--buy-->", &buy_box(hull, price.as_deref(), min), 1); }   // the first one near the top, above the photos
    h += &format!(r#"<h2>The full Hull Dossier</h2><p class="locked">Includes: {}. Every fact with its source.</p>"#, esc(&sections.join(" · ")));
    // never a count or a "none" in public (BJ Dec 3): the same line on every boat, so it says nothing about this one
    h += r#"<p class="locked"><b>USCG accidents reported</b>: the U.S. Coast Guard accident record is checked in every full dossier.</p>"#;
    h += &crate::races::teaser(conn, hull).await?;
    h += &crate::voyages::teaser(conn, hull).await?;
    if can_buy { h += &buy_box(hull, price.as_deref(), min); } else { h += &crate::stripe::sparse_message(pct, min); }
    Ok(h + "</article>")
}

/// The boat shown whole at /sample, so a buyer sees what the dossier holds before paying (BJ Dec 9 2026). BJ picks it:
/// the hull's id, as in its /dossier/<id> address. None = no sample page and no sample links.
pub const SAMPLE_HULL: Option<&str> = Some("44af8e63-d609-451b-b7d0-7f3042412ac5");   // SKIMMER, 1966 Hinckley Bermuda 40 (66%, 3 sources; picked Dec 9)

/// "Buy this Hull Dossier" with the price, what it holds and the sample; shown twice on a boat page (top and bottom)
fn buy_box(hull: &str, price: Option<&str>, min: f64) -> String {
    let price = price.map(|p| format!(" · <b>{}</b>", esc(p))).unwrap_or_default();
    let sample = if SAMPLE_HULL.is_some() { r#" <a href="/sample">See a sample dossier</a>."# } else { "" };
    format!(r#"<div class="buy"><form action="/buy/dossier_1" method="get"><input type="hidden" name="hull" value="{hull}">
            <p><b>Buy this Hull Dossier</b>{price} · one boat, yours to keep: lineage, registry record, sister ships, survival record,
            and the source of every fact.{sample} Payment is handled by Stripe; Nala never sees your card.</p>
            <p><small><b>Never charged for a thin dossier:</b> one under {min:.0}% complete can't be bought, and you are told so before you pay.</small></p>
            <input name="email" type="email" placeholder="your email, for the receipt" required> <button class="ok">Continue to payment</button></form></div>"#)
}

/// /sample: one whole dossier, free, under a line saying it is the sample. None when BJ has not picked a boat.
pub async fn sample(conn: &mut PgConnection) -> Result<Option<String>> {
    let Some(hull) = SAMPLE_HULL else { return Ok(None) };
    let full = full_dossier(conn, hull, None).await?;
    let (pct, min): (i32, f64) = sqlx::query_as(
        "SELECT gold.dossier_completeness($1::uuid), (SELECT value::float8 FROM member.setting WHERE name = 'min_dossier_pct')")
        .bind(hull).fetch_one(&mut *conn).await?;
    // SKIMMER at 66% read as an unfinished report (review, Jan 1 2027): say what the figure is, and the promise, before the dossier starts
    Ok(Some(format!(r#"<div class="buy"><p><b>This is a sample Hull Dossier</b>: everything a buyer gets for one boat, shown free. Every other
        boat on file has the same dossier for sale on its page. <a href="/#classes">Find your boat</a>.</p>
        <p>She shows <b>{pct}% complete</b>. That is the share of the dossier's sections a source has documented for her, not a report
        left half written: what is on file is all here, and what isn't found yet is listed at the bottom. Open <i>What the % means</i>
        under her meter for the sections one by one.</p>
        <p><b>You are never charged for a thin dossier.</b> One under {min:.0}% complete can't be bought, and you are told so before you pay.</p></div>{full}"#)))
}

/// After a purchase that was not for one boat (a 3-pack, a membership)
pub fn thanks() -> String {
    r#"<article class="report"><h1>Thank you</h1><p>Your payment went through. Stripe emails your receipt. Member sign-in, where your
dossier credits live, is coming next; until then, reply to the receipt email and we will set you up.</p><p><a href="/">Back to the classes</a></p></article>"#.into()
}

/// Where the two sloop icons on the home page go (BJ Dec 1 2026). None = the icon shows but does not click yet.
const VINTAGE_BOAT: Option<&str> = Some("https://en.wikipedia.org/wiki/Bermuda_40#/media/File:Bermuda_40_MkIII_yawl.jpg");   // a Bermuda 40 yawl (BJ)
const MODERN_CRAFT: Option<&str> = Some("https://www.facebook.com/eastcoastyachtsales/photos/2004-lyman-morse-52-sparkman-stephens-nala-is-a-semi-custom-52-sparkman-stephens/649998650461690/");
    // NALA, the 2004 Lyman-Morse 52 by Sparkman & Stephens: the boat the site is named after (BJ)

/// A small classic sloop, one colour (brass), drawn by us
fn sloop(href: Option<&str>, label: &str, yawl: bool) -> String {
    // a 1960s yawl in profile: sheer line, spoon bow, counter stern, tall main with a curved leech, jib, little mizzen
    let full = r#"<svg viewBox="0 0 48 32" width="44" height="29" aria-hidden="true" fill="currentColor"><path d="M3.6 22.4Q25 24.4 46.4 20.6L39.6 25.6Q33.4 27 30.4 30.6L16.2 30.8Q13 28 9.2 26.4Z"/><rect x="23.5" y=".4" width=".9" height="22.6"/><path d="M23.3 1.6Q19.4 11.8 10.6 21.4H23.3Z"/><path d="M24.9 3.2 42.8 20.9H25.3Z"/><rect x="7.4" y="9.6" width=".6" height="13"/><path d="M7.2 10.4Q5.4 15.8 2.6 21.2H7.2Z"/></svg>"#;
    // a sloop (Nala) is the same yacht without the mizzen
    let mizzen = r#"<rect x="7.4" y="9.6" width=".6" height="13"/><path d="M7.2 10.4Q5.4 15.8 2.6 21.2H7.2Z"/>"#;
    let svg = if yawl { full.to_string() } else { full.replace(mizzen, "") };
    match href {
        Some(u) => format!(r#"<a class="sloop" href="{}" target="_blank" rel="noopener" title="{}" aria-label="{}">{svg}</a>"#, esc(u), esc(label), esc(label)),
        None => format!(r#"<span class="sloop" title="{}">{svg}</span>"#, esc(label)),
    }
}

/// "Not every pedigreed thoroughbred is vintage" (BJ's words), under the home-page story
pub(crate) fn not_all_vintage() -> String {
    format!(r#"<style>.sloop{{color:var(--brass);display:inline-block;vertical-align:-6px;margin:0 3px}} a.sloop:hover{{color:var(--accent)}}</style>
<p class="lede">But not every pedigreed thoroughbred we have registered here is vintage. {} The tradition carries on in some small,
solid bastions of craftsmanship and art to this day. You can find those here too. {}</p>"#,
        sloop(VINTAGE_BOAT, "A Bermuda 40 yawl, a classic of the 1960s", true), sloop(MODERN_CRAFT, "Nala, a 2004 Lyman-Morse 52 sloop by Sparkman & Stephens", false))
}

#[cfg(test)]
mod tests {
    use super::name_length;
    #[test]
    fn lengths_in_names() {
        assert_eq!(name_length("Hinckley Bermuda 40 MKII"), Some(40.0));
        assert_eq!(name_length("Hank Hinckley OC42"), Some(42.0));
        assert_eq!(name_length("Gozzard 37A"), Some(37.0));
        assert_eq!(name_length("Sabre 362 (2000 on)"), None);
        assert_eq!(name_length("Morris Frances"), None);
        assert_eq!(name_length("Grand Banks 47 (2000 on)"), Some(47.0));
    }
}

#[cfg(test)]
mod shared_tests {
    #[test]
    fn guide_preview_is_its_first_film() {   // BJ Dec 30 2026: the Facebook post shows ROSEWAY on the rocks
        let (title, body) = crate::editorial::guide("roseway").expect("roseway");
        let h = super::page_shared(&title, &body);
        assert!(h.contains(r#"og:image" content="https://i.ytimg.com/vi/BaE_DF_wTHk/hqdefault.jpg""#), "{}", &h[..900]);
        assert!(super::page("x", "<p>y</p>").contains("/stock/hinckley-bermuda-40-yawl.jpg"));
    }
}

#[cfg(test)]
mod share_pick_tests {
    #[test]
    fn jess_conn_keeps_boats_n_hoes() {   // BJ Dec 30 2026: Kid Rock plays first, the Facebook picture stays Boats 'N Hoes
        let (title, body) = crate::editorial::guide("jess-conn").expect("jess-conn");
        assert!(body.contains("glb2U6y-GdU"));
        assert!(super::guide_shared("jess-conn", &title, &body).contains(r#"og:image" content="https://i.ytimg.com/vi/2OjAf3yNKHc/hqdefault.jpg""#));
    }
}

#[cfg(test)]
mod one_heading_own_description {
    #[test]
    fn a_page_has_one_main_heading_and_its_own_description() {
        let body = r#"<article class="report"><p class="kicker">Nala Guide</p><h1>MAME</h1><p>Short.</p><p class="lede">MAME, a Tartan 41 out of Lake Champlain, set out to beat a Hinckley &amp; did it. She is still sailing on the Sound today, with <a href="/x">her owner</a> aboard and a fresh bottom.</p></article>"#;
        let h = super::page("MAME", body);
        assert_eq!(h.matches("<h1").count(), 1, "the site name in the header is not a heading");
        let d = h.split(r#"<meta name="description" content=""#).nth(1).unwrap().split('"').next().unwrap();
        assert!(d.starts_with("MAME, a Tartan 41 out of Lake Champlain, set out to beat a Hinckley &amp; did it."), "{d}");
        assert!(d.ends_with('…') && d.chars().count() <= 170, "{d}");
        assert!(!d.contains('<'));
        let bare = super::page("Plain", "<article><h1>Plain</h1></article>");
        assert!(bare.contains("Pedigreed Yacht Guide: the sourced pedigree"), "the house line when a page has no paragraph");
    }
}

#[cfg(test)]
mod seo_tests {
    use super::*;
    #[test]
    fn long_titles_drop_the_site_name() {
        assert_eq!(shown_title("Pricing"), "Pricing · Pedigreed Yacht Guide");
        assert_eq!(shown_title("Centerboards: shoal draft without giving up the windward work"),
            "Centerboards: shoal draft without giving up the windward work");
        assert_eq!(shown_title("ROSEWAY: the last of the racing fishermen"), "ROSEWAY: the last of the racing fishermen · Pedigreed Yacht Guide");
        assert_eq!(shown_title(SITE_NAME), SITE_NAME);
    }
    #[test]
    fn every_page_gets_its_own_canonical_and_guides_get_article_markup() {
        let p = page("What a cheap classic really costs: a 1973 Bristol 35", "<article><h1>x</h1><p>y</p></article>");
        let out = seo_head(&p, "/guide/cheap-classic/", Some("utm=1"));
        assert!(out.contains(r#"rel="canonical" href="http://localhost:3001/guide/cheap-classic">"#), "{out}");
        assert!(out.contains(r#""@type":"Article""#) && out.contains(r#""@type":"BreadcrumbList""#));
        assert!(out.contains(r#""headline":"What a cheap classic really costs: a 1973 Bristol 35""#));
        assert_eq!(out.matches("<title>").count(), 1);
        // a page that set its own canonical keeps it, only one
        let own = page_meta("Tartan 41", None, Some("https://yachtpedigree.com/class/tartan-41"), "<p>x</p>");
        assert_eq!(seo_head(&own, "/class/tartan-41", None).matches(r#"rel="canonical""#).count(), 1);
        // ?kind= picks the page; other queries do not
        assert!(seo_head(&page("Builders", "<p>x</p>"), "/builders", Some("kind=power")).contains("/builders?kind=power\""));
        assert!(seo_head(&page("Home", "<p>x</p>"), "/", None).contains(r#""@type":"WebSite""#));
        // the power list's breadcrumb goes through /power
        assert!(seo_head(&page("Sport fishermen", "<p>x</p>"), "/power/sport-fishermen", None).contains(r#""name":"Power yachts""#));
    }
}
