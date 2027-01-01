//! Background artwork (decision 72): free-licence images of classic yachts in code/console/static/stock/,
//! listed with their credits in credits.csv. Only files on that list are ever served. Never pictures of a
//! particular hull: those live in bronze.image with the boat records.

use anyhow::{Result, bail};

const DIR_APP: &str = "code/console/static/stock";
/// The app runs in the project root, cargo test in code/console
fn dir() -> &'static str { if std::path::Path::new(DIR_APP).exists() { DIR_APP } else { "static/stock" } }
/// The home page picture, fixed (BJ Dec 15 2026)
pub const HOME_PICTURE: &str = "navahoe-emerald-1897-johnston.jpg";

pub struct Art { pub file: String, pub title: String, pub author: String, pub licence: String, pub source: String, pub use_: String }

/// The credit list (file, title, author, licence, source, use)
pub fn list() -> Vec<Art> {
    let text = std::fs::read_to_string(format!("{}/credits.csv", dir())).unwrap_or_default();
    let mut rdr = csv::ReaderBuilder::new().from_reader(text.as_bytes());
    rdr.records().filter_map(|r| r.ok()).filter(|r| r.len() >= 6)
        .map(|r| Art { file: r[0].into(), title: r[1].into(), author: r[2].into(), licence: r[3].into(), source: r[4].into(), use_: r[5].into() })
        .collect()
}

/// Bytes of a listed file (anything not on the credit list is refused)
pub fn file(name: &str) -> Result<Vec<u8>> {
    if !list().iter().any(|a| a.file == name) { bail!("not a listed artwork file: {name}"); }
    Ok(std::fs::read(format!("{}/{name}", dir()))?)
}

/// A full-width banner picked by `key` (so a page always gets the same picture), with its credit line
pub fn banner(key: &str, kind: &str, esc: fn(&str) -> String) -> String {
    let arts: Vec<Art> = list().into_iter().filter(|a| a.use_ == kind).collect();
    if arts.is_empty() { return String::new(); }
    let n = key.bytes().fold(0usize, |h, b| h.wrapping_mul(31).wrapping_add(b as usize));
    // BJ Dec 15 2026: the home page always shows the same picture; adding art to the list must never swap it
    let pinned = if key == "landing" { arts.iter().position(|a| a.file == HOME_PICTURE) } else { None };
    let a = &arts[pinned.unwrap_or(n % arts.len())];
    let cls = if key == "landing" { "banner hero" } else { "banner" };   // BJ Dec 15 2026: shown whole, never cropped
    format!(r#"<figure class="{cls}"><img src="/stock/{}" alt="{}"><figcaption>{} · {} · <a href="{}" target="_blank" rel="noopener">{}</a></figcaption></figure>"#,
        esc(&a.file), esc(&a.title), esc(&a.title), esc(&a.author), esc(&a.source), esc(&a.licence))
}

/// A slim masthead strip for a console tab: one named artwork, cropped low, with its credit on hover and below
pub fn strip(file: &str, esc: fn(&str) -> String) -> String {
    let Some(a) = list().into_iter().find(|a| a.file == file) else { return String::new() };
    format!(r#"<figure class="banner strip"><img src="/stock/{}" alt="{}" title="{} · {} · {}"><figcaption>{} · {} · <a href="{}" target="_blank" rel="noopener">{}</a></figcaption></figure>"#,
        esc(&a.file), esc(&a.title), esc(&a.title), esc(&a.author), esc(&a.licence),
        esc(&a.title), esc(&a.author), esc(&a.source), esc(&a.licence))
}

/// The page header for a class or one of its hulls (BJ): an approved picture of THAT class when we have one
/// (bronze.image, sister-ship pictures of the model), otherwise the sailing art above.
/// `stock_ok` false (class pages, BJ Dec 31 2026: "replace stock photos on the class page with a photo of the actual boat", else blank):
/// the class's own picture, else a frame of its own film, else nothing. No family art, no vintage power boat, no stock.
pub async fn class_banner(conn: &mut sqlx::PgConnection, design_ids: &[String], key: &str, esc: fn(&str) -> String, stock_ok: bool) -> anyhow::Result<String> {
    use sqlx::Row;
    let have: bool = sqlx::query_scalar("SELECT to_regclass('bronze.image') IS NOT NULL").fetch_one(&mut *conn).await?;
    if have && !design_ids.is_empty() {
        let roles: bool = sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema = 'bronze' AND table_name = 'image' AND column_name = 'role')")
            .fetch_one(&mut *conn).await?;
        // BJ's header picture first (migration 45: role 'header'), then a picture of the boat itself, then any photo
        let order = if roles { "(role = 'header') IS TRUE DESC, sort, " } else { "" };
        let caption = if roles { "coalesce(caption, '')" } else { "''" };
        let row = sqlx::query(sqlx::AssertSqlSafe(format!(
            "SELECT image_id, coalesce(subject, ''), coalesce(author, credit, ''), coalesce(license, ''), coalesce(page_url, ''), kind, {caption} FROM bronze.image
              WHERE status = 'accepted' AND depicts <> 'emblem' AND design_id::text = ANY($1) ORDER BY {order}depicts = 'boat' DESC, kind <> 'photo', image_id LIMIT 1")))
            .bind(design_ids).fetch_optional(&mut *conn).await?;
        if let Some(r) = row {
            let (id, subj, author, lic, url, kind, cap): (i64, String, String, String, String, String, String) =
                (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4), r.get(5), r.get(6));
            let what = if !cap.is_empty() { cap } else if kind == "line_drawing" || kind == "sail_plan" { format!("{subj}: the lines of the class") }
                       else { format!("{subj} · sister ship of this class, not necessarily this boat") };
            let lic_html = if url.is_empty() { esc(&lic) } else { format!(r#"<a href="{}" target="_blank" rel="noopener">{}</a>"#, esc(&url), esc(&lic)) };
            return Ok(format!(r#"<figure class="banner class-pic"><img src="/img/{id}" alt="{}"><figcaption>{}</figcaption></figure>{}"#,
                esc(&subj), caption_line(&[esc(&what), known(&author, esc), if known(&lic, esc).is_empty() { String::new() } else { lic_html }]), gallery(conn, design_ids, id, esc).await?));
        }
    }
    if !stock_ok {
        let films: bool = sqlx::query_scalar("SELECT to_regclass('gold.entity_video') IS NOT NULL").fetch_one(&mut *conn).await?;
        if films && !design_ids.is_empty() {
            let film: Option<(String, String, String)> = sqlx::query_as("SELECT url, coalesce(channel, ''), coalesce(title, '') FROM gold.entity_video
                   WHERE entity_id::text = ANY($1) ORDER BY sort, title LIMIT 1").bind(design_ids).fetch_optional(&mut *conn).await?;
            if let Some((url, channel, title)) = film { if let Some(b) = film_banner(&url, &channel, &title, esc) { return Ok(b); } }
        }
        return Ok(String::new());
    }
    // no picture of the class itself: art for its family when we have some (credits.csv use "banner:<word>", e.g. banner:swan)
    if !design_ids.is_empty() {
        let labels: Vec<String> = sqlx::query_scalar("SELECT lower(label) FROM core.entity WHERE entity_id::text = ANY($1)")
            .bind(design_ids).fetch_all(&mut *conn).await?;
        if let Some(a) = list().into_iter().find(|a| a.use_.strip_prefix("banner:").is_some_and(|w| labels.iter().any(|l| l.contains(w)))) {
            return Ok(format!(r#"<figure class="banner"><img src="/stock/{}" alt="{}"><figcaption>{} · {} · <a href="{}" target="_blank" rel="noopener">{}</a></figcaption></figure>"#,
                esc(&a.file), esc(&a.title), esc(&a.title), esc(&a.author), esc(&a.source), esc(&a.licence)));
        }
    }
    // a power boat never gets a sailing picture (BJ Dec 13 2026): her own style first (credits.csv use "power:<style>"), else any vintage power boat
    if !design_ids.is_empty() {
        let power: bool = sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM unnest($1::text[]) d WHERE gold.design_kind(d::uuid) = 'power')")
            .bind(design_ids).fetch_one(&mut *conn).await?;
        if power {
            let style: Option<String> = sqlx::query_scalar("SELECT value_text FROM core.claim WHERE entity_id::text = ANY($1) AND attribute = 'power_style'
                   AND status = 'accepted' AND recorded_to IS NULL AND value_text IS NOT NULL ORDER BY value_text LIMIT 1")
                .bind(design_ids).fetch_optional(&mut *conn).await?;
            return Ok(power_banner(key, style.as_deref(), esc));
        }
    }
    // the stock pick would be the home page's own schooner: a frame of the class's film instead, when it has one (BJ Dec 29 2026:
    // LUCKY STAR first, then all of them, 27 more classes)
    let pick = banner(key, "banner", esc);
    if pick.contains(HOME_PICTURE) {
        let films: bool = sqlx::query_scalar("SELECT to_regclass('gold.entity_video') IS NOT NULL").fetch_one(&mut *conn).await?;
        if films {
            let film: Option<(String, String, String)> = sqlx::query_as("SELECT url, coalesce(channel, ''), coalesce(title, '') FROM gold.entity_video
                   WHERE entity_id::text = ANY($1) ORDER BY sort, title LIMIT 1").bind(design_ids).fetch_optional(&mut *conn).await?;
            if let Some((url, channel, title)) = film { if let Some(b) = film_banner(&url, &channel, &title, esc) { return Ok(b); } }
        }
    }
    Ok(pick)
}

/// A vintage power boat: the picture for her style when there is one, otherwise one of them all
/// The top picture from a class's film: YouTube's own frame of it, clicking through to the film (BJ Dec 29 2026)
pub fn film_banner(url: &str, channel: &str, title: &str, esc: fn(&str) -> String) -> Option<String> {
    let id = crate::videos::youtube_id(url)?;
    let by = if channel.is_empty() { String::new() } else { format!(" · film by {}", esc(channel)) };
    Some(format!(r##"<figure class="banner film-pic"><a href="#watch" title="Watch the film"><img src="https://i.ytimg.com/vi/{id}/maxresdefault.jpg" onerror="this.onerror=null;this.src='https://i.ytimg.com/vi/{id}/hqdefault.jpg'" alt="{}"></a><figcaption>{}{by} · <a href="#watch">&#9654; watch it below</a></figcaption></figure>"##,
        esc(title), esc(title)))
}

pub fn power_banner(key: &str, style: Option<&str>, esc: fn(&str) -> String) -> String {
    let own = style.map(|s| banner(key, &format!("power:{s}"), esc)).unwrap_or_default();
    if own.is_empty() { banner(key, "power", esc) } else { own }
}

/// A credit as shown to the public: nothing at all while it is not known (BJ Dec 2: no "Credit pending" on the pages; never invented)
fn known(credit: &str, esc: fn(&str) -> String) -> String { if credit.trim().eq_ignore_ascii_case("credit pending") { String::new() } else { esc(credit.trim()) } }
fn caption_line(parts: &[String]) -> String { parts.iter().filter(|p| !p.is_empty()).cloned().collect::<Vec<_>>().join(" · ") }

/// The class's other approved pictures, small, under the header (BJ: 5 to 10 per class); each opens full size, with its credit
pub async fn gallery(conn: &mut sqlx::PgConnection, design_ids: &[String], header: i64, esc: fn(&str) -> String) -> anyhow::Result<String> {
    use sqlx::Row;
    let roles: bool = sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema = 'bronze' AND table_name = 'image' AND column_name = 'role')")
        .fetch_one(&mut *conn).await?;
    let (order, caption) = if roles { ("sort, ", "coalesce(caption, subject)") } else { ("", "subject") };
    let rows = sqlx::query(sqlx::AssertSqlSafe(format!(
        "SELECT image_id, coalesce({caption}, ''), coalesce(author, credit, ''), coalesce(license, '') FROM bronze.image
          WHERE status = 'accepted' AND depicts <> 'emblem' AND design_id::text = ANY($1) AND image_id <> $2 ORDER BY {order}image_id LIMIT 12")))
        .bind(design_ids).bind(header).fetch_all(&mut *conn).await?;
    if rows.is_empty() { return Ok(String::new()); }
    let mut h = String::from(r#"<style>.gallery{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(280px,100%),1fr));gap:16px;margin:14px 0 18px;align-items:start}
.gallery figure{margin:0}.gallery img{width:100%;height:auto;display:block;border-radius:4px}
.gallery figcaption{font-size:12px;color:var(--muted);line-height:1.3;margin-top:3px}</style><div class="gallery">"#);
    for r in rows {
        let (id, cap, author, lic): (i64, String, String, String) = (r.get(0), r.get(1), r.get(2), r.get(3));
        h += &format!(r#"<figure><a href="/img/{id}" target="_blank" rel="noopener"><img src="/img/{id}" alt="{}" loading="lazy"></a><figcaption>{}</figcaption></figure>"#,
            esc(&cap), caption_line(&[esc(&cap), known(&author, esc), known(&lic, esc)]));
    }
    Ok(h + "</div>")
}

#[cfg(test)]
mod power_tests {
    #[test]
    fn every_listed_picture_is_on_disk_and_power_gets_power() {
        // cargo test runs in code/console, the app in the project root
        let text = std::fs::read_to_string("static/stock/credits.csv").unwrap();
        let mut uses = Vec::new();
        for r in csv::ReaderBuilder::new().from_reader(text.as_bytes()).records().filter_map(|r| r.ok()) {   // as list() reads it
            assert!(std::path::Path::new("static/stock").join(&r[0]).exists(), "{}", &r[0]);
            uses.push(r[5].to_string());
        }
        for u in ["power", "power:trawler", "power:sportfisherman"] { assert!(uses.iter().any(|x| x == u), "{u}"); }
    }
}

#[cfg(test)]
mod hero_guard {
    /// BJ Dec 15 2026: "the main picture ... its crop ... don't let it fuck up as new revs are applied". Pictures whole, page wide.
    #[test]
    fn home_picture_whole_and_page_wide() {
        let css = include_str!("main.rs");
        let hero = css.lines().find(|l| l.starts_with("figure.banner.hero img")).expect("hero rule");
        assert!(hero.contains("object-fit:contain") && !hero.contains("cover") && hero.contains("height:auto"), "home picture must not be cropped: {hero}");
        assert!(include_str!("report.rs").contains(".report { max-width:1200px;"), "page column must stay wide");
        let csv = include_str!("../static/stock/credits.csv");
        assert!(csv.lines().any(|l| l.starts_with(super::HOME_PICTURE) && l.ends_with(",banner")), "home picture must stay on the credit list");
    }
}

#[cfg(test)]
mod film_banner_tests {
    #[test]
    fn a_class_with_a_film_gets_a_frame_of_it_on_top() {   // BJ Dec 29 2026: LUCKY STAR had the home page's schooner
        let b = super::film_banner("https://www.youtube.com/watch?v=LPodBEHyfrw", "Swan", "LUCKY STAR", |s| s.to_string()).unwrap();
        assert!(b.contains("i.ytimg.com/vi/LPodBEHyfrw/maxresdefault.jpg") && b.contains(r##"href="#watch""##) && !b.contains(super::HOME_PICTURE));
    }
}
