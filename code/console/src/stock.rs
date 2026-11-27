//! Background artwork (decision 72): free-licence images of classic yachts in code/console/static/stock/,
//! listed with their credits in credits.csv. Only files on that list are ever served. Never pictures of a
//! particular hull: those live in bronze.image with the boat records.

use anyhow::{Result, bail};

const DIR: &str = "code/console/static/stock";

pub struct Art { pub file: String, pub title: String, pub author: String, pub licence: String, pub source: String, pub use_: String }

/// The credit list (file, title, author, licence, source, use)
pub fn list() -> Vec<Art> {
    let text = std::fs::read_to_string(format!("{DIR}/credits.csv")).unwrap_or_default();
    let mut rdr = csv::ReaderBuilder::new().from_reader(text.as_bytes());
    rdr.records().filter_map(|r| r.ok()).filter(|r| r.len() >= 6)
        .map(|r| Art { file: r[0].into(), title: r[1].into(), author: r[2].into(), licence: r[3].into(), source: r[4].into(), use_: r[5].into() })
        .collect()
}

/// Bytes of a listed file (anything not on the credit list is refused)
pub fn file(name: &str) -> Result<Vec<u8>> {
    if !list().iter().any(|a| a.file == name) { bail!("not a listed artwork file: {name}"); }
    Ok(std::fs::read(format!("{DIR}/{name}"))?)
}

/// A full-width banner picked by `key` (so a page always gets the same picture), with its credit line
pub fn banner(key: &str, kind: &str, esc: fn(&str) -> String) -> String {
    let arts: Vec<Art> = list().into_iter().filter(|a| a.use_ == kind).collect();
    if arts.is_empty() { return String::new(); }
    let n = key.bytes().fold(0usize, |h, b| h.wrapping_mul(31).wrapping_add(b as usize));
    let a = &arts[n % arts.len()];
    format!(r#"<figure class="banner"><img src="/stock/{}" alt="{}"><figcaption>{} · {} · <a href="{}" target="_blank" rel="noopener">{}</a></figcaption></figure>"#,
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
pub async fn class_banner(conn: &mut sqlx::PgConnection, design_ids: &[String], key: &str, esc: fn(&str) -> String) -> anyhow::Result<String> {
    use sqlx::Row;
    let have: bool = sqlx::query_scalar("SELECT to_regclass('bronze.image') IS NOT NULL").fetch_one(&mut *conn).await?;
    if have && !design_ids.is_empty() {
        let row = sqlx::query(
            "SELECT image_id, coalesce(subject, ''), coalesce(author, ''), coalesce(license, ''), coalesce(page_url, '') FROM bronze.image
              WHERE status = 'accepted' AND design_id::text = ANY($1) ORDER BY depicts = 'boat' DESC, kind <> 'photo', image_id LIMIT 1")
            .bind(design_ids).fetch_optional(&mut *conn).await?;
        if let Some(r) = row {
            let (id, subj, author, lic, url): (i64, String, String, String, String) = (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4));
            return Ok(format!(r#"<figure class="banner class-pic"><img src="/img/{id}" alt="{}"><figcaption>{} · sister ship of this class, not necessarily this boat · {} · <a href="{}" target="_blank" rel="noopener">{}</a></figcaption></figure>"#,
                esc(&subj), esc(&subj), esc(&author), esc(&url), esc(&lic)));
        }
    }
    Ok(banner(key, "banner", esc))
}
