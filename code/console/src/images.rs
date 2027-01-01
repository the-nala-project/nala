//! Images screen (Claude's file; migration 26). Freely licensed images, each a SISTER SHIP of a model (or a designer's
//! work), never a specific boat unless marked so. BJ approves or rejects them here; approved ones appear on the
//! Pedigree Report with their credit line. The console serves the files itself from bronze_local/images (local only).

use anyhow::{Result, bail};
use sqlx::{PgConnection, Row};

const ROOT: &str = "bronze_local/images/";

/// The image file for <img src="/img/{id}">: only files under bronze_local/images
pub async fn file(conn: &mut PgConnection, id: i64, any_status: bool) -> Result<(String, Vec<u8>)> {
    // pictures added with add_images.sh live in the database (migration 45); the older ones are files in the app image
    let stored: bool = sqlx::query_scalar("SELECT to_regclass('bronze.image_file') IS NOT NULL").fetch_one(&mut *conn).await?;
    if stored {
        if let Some(r) = sqlx::query("SELECT coalesce(i.mime, 'image/jpeg'), f.bytes FROM bronze.image_file f JOIN bronze.image i USING (image_id)
                                       WHERE f.image_id = $1 AND (i.status = 'accepted' OR $2)")
            .bind(id).bind(any_status).fetch_optional(&mut *conn).await? {
            return Ok((r.get(0), r.get(1)));
        }
    }
    let r = sqlx::query("SELECT local_path, coalesce(mime, 'image/jpeg') FROM bronze.image WHERE image_id = $1")
        .bind(id).fetch_one(&mut *conn).await?;
    let path: String = r.get(0);
    if !path.starts_with(ROOT) || path.contains("..") {
        bail!("image path outside {ROOT}");
    }
    Ok((r.get(1), std::fs::read(&path)?))
}

/// One image as a card: picture, what it shows, licence and credit
pub fn card(r: &sqlx::postgres::PgRow, esc: fn(&str) -> String, pick: bool) -> String {
    let id: i64 = r.get("image_id");
    let status: String = r.get("status");
    let shows = match r.get::<String, _>("depicts").as_str() {
        "sistership" => "Sister ship",
        "designer_work" => "Designer's work",
        _ => "This boat",
    };
    // the curator sees "Credit pending" and the status; the public sees neither
    let pending = r.get::<String, _>("license").eq_ignore_ascii_case("credit pending");
    let credit = if pending && !pick { String::new() } else { credit_line(r, esc) };
    let check = if pick { format!(r#"<input type="checkbox" class="pick" value="{id}"> "#) } else { String::new() };
    format!(
        r#"<figure class="img {status}"><a href="/img/{id}" target="_blank"><img src="/img/{id}" loading="lazy" alt="{subj}"></a>
        <figcaption>{check}<b>{subj}</b> · {shows} · {kind}<small>{credit}</small><small>{st}</small></figcaption></figure>"#,
        subj = esc(&r.get::<String, _>("subject")),
        kind = esc(&r.get::<String, _>("kind").replace('_', " ")),
        st = if pick { crate::friendly_status(&status).to_string() } else { String::new() })
}

/// "Photo: Jane Doe / CC BY 4.0, via Wikimedia Commons"
pub fn credit_line(r: &sqlx::postgres::PgRow, esc: fn(&str) -> String) -> String {
    let author: Option<String> = r.get("author");
    let lic: String = r.get("license");
    let src: String = r.get("source");
    let page: Option<String> = r.get("page_url");
    let who = author.filter(|a| !a.is_empty()).map(|a| format!("{} / ", esc(&a))).unwrap_or_default();
    match page {
        Some(p) => format!(r#"{who}{} · <a href="{}" target="_blank" rel="noopener">via {}</a>"#, esc(&lic), esc(&p), esc(&src)),
        None => format!("{who}{} · via {}", esc(&lic), esc(&src)),
    }
}

const SQL: &str = "SELECT image_id, subject, depicts, kind, license, author, source, page_url, status FROM bronze.image";

/// `all`: false (the default) shows only images waiting for a decision; true shows every image.
pub async fn page(conn: &mut PgConnection, esc: fn(&str) -> String, all: bool) -> Result<String> {
    let have: bool = sqlx::query_scalar("SELECT to_regclass('bronze.image') IS NOT NULL").fetch_one(&mut *conn).await?;
    if !have {
        return Ok(r#"<h2>Images</h2><p class="err">Migration 26 is not applied yet.</p>"#.into());
    }
    let rows = sqlx::query(sqlx::AssertSqlSafe(format!("{SQL} ORDER BY status <> 'proposed', subject, image_id")))
        .fetch_all(&mut *conn).await?;
    let waiting = rows.iter().filter(|r| r.get::<String, _>("status") == "proposed").count();
    let mut h = format!(
        r#"<h2>Images</h2><p class="muted">{waiting} to review · {} on file. Only public-domain or freely licensed images; each one shows a
        <b>sister ship</b> of the model (or a designer's work), not a particular boat. Approved images appear on the Pedigree Report with their credit.</p>"#,
        rows.len());
    h += r#"<div id="imgs" data-scope>"#;
    h += &crate::bulk_bar("imgs", &[
        ("Approve selected", "/images-bulk/accepted".into(), "ok", ""),
        ("Reject selected", "/images-bulk/rejected".into(), "no", "Reject the selected images?"),
    ], "");
    h += &crate::show_all_link("/images", all, waiting, rows.len(), "images");
    h += r#"<div class="gallery">"#;
    for r in rows.iter().filter(|r| all || r.get::<String, _>("status") == "proposed") {
        h += &card(r, esc, true);
    }
    h += "</div></div>";
    Ok(h)
}

pub async fn decide(tx: &mut PgConnection, ids: &[i64], status: &str, by: &str) -> Result<u64> {
    if !matches!(status, "accepted" | "rejected" | "proposed") {
        bail!("decision must be accepted or rejected");
    }
    Ok(sqlx::query("UPDATE bronze.image SET status = $2, decided_by = $3, decided_at = now() WHERE image_id = ANY($1)")
        .bind(ids).bind(status).bind(by).execute(&mut *tx).await?.rows_affected())
}

/// Approved images for a Pedigree Report: sister ships of the boat's model, then its designers' work
pub async fn for_report(conn: &mut PgConnection, design_ids: &[String], designer_ids: &[String], esc: fn(&str) -> String) -> Result<String> {
    let rows = sqlx::query(sqlx::AssertSqlSafe(format!(
        "{SQL} WHERE status = 'accepted' AND depicts = 'designer_work' AND party_id::text = ANY($2) AND (design_id IS NULL OR NOT design_id::text = ANY($1))
          ORDER BY kind <> 'brochure', image_id LIMIT 8")))   // this class's own pictures are already at the top (stock::class_banner; BJ: no repeats)
        .bind(design_ids).bind(designer_ids).fetch_all(&mut *conn).await?;
    if rows.is_empty() {
        return Ok(String::new());
    }
    let mut h = String::from(r#"<h2>More by the designer</h2><p class="muted">The designer's other work. Not this boat.</p><div class="gallery">"#);
    for r in &rows {
        h += &card(r, esc, false);
    }
    Ok(h + "</div>")
}

/// The current mark (migration 60) for a designer or builder (portrait / logo) or a class (emblem): an <img>, or empty.
pub async fn mark(conn: &mut PgConnection, entity: &str, kind: &str, alt: &str, px: u32) -> Result<String> {
    let have: bool = sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'image_depicts_check'
                                          AND pg_get_constraintdef(oid) LIKE '%emblem%')").fetch_one(&mut *conn).await?;
    if !have { return Ok(String::new()) }
    let row: Option<(i64, Option<String>)> = sqlx::query_as("SELECT image_id, coalesce(caption, CASE WHEN license ILIKE 'credit pending%' THEN NULL ELSE credit END) FROM bronze.image WHERE status = 'accepted' AND role = 'header' AND kind = $2
          AND (party_id::text = $1 OR (depicts = 'emblem' AND design_id::text = $1)) ORDER BY decided_at DESC NULLS LAST LIMIT 1")
        .bind(entity).bind(kind).fetch_optional(&mut *conn).await?;
    Ok(row.map(|(id, credit)| format!(r#"<img class="mark {kind}" src="/img/{id}" alt="{}" title="{}" style="max-height:{px}px;max-width:{px}px">"#,
        crate::esc(alt), crate::esc(credit.as_deref().unwrap_or("")))).unwrap_or_default())
}

/// A designer's work on /designers (BJ Dec 31 2026, "c": off the class pages, kept on the designer's own entry). Each picture is
/// captioned with the boat's name when the Commons file name gives it ("Anitra_by_Sparkman-Stephens..." -> ANITRA).
pub async fn designer_work(conn: &mut PgConnection, party_id: &str, esc: fn(&str) -> String) -> Result<String> {
    let rows = sqlx::query(sqlx::AssertSqlSafe(format!(
        "{SQL} WHERE status = 'accepted' AND depicts = 'designer_work' AND party_id::text = $1 ORDER BY kind <> 'brochure', image_id LIMIT 12")))
        .bind(party_id).fetch_all(&mut *conn).await?;
    if rows.is_empty() { return Ok(String::new()) }
    let mut h = String::from(r#"<div style="display:grid;grid-template-columns:repeat(auto-fill,minmax(220px,1fr));gap:12px;margin:1em 0">"#);
    for r in &rows {
        let id: i64 = r.get("image_id");
        let page: Option<String> = r.get("page_url");
        let boat = page.as_deref().and_then(boat_from_commons).unwrap_or_default();
        let subj: String = r.get("subject");
        let cap = if boat.is_empty() { esc(&subj) } else { format!("{} · {}", esc(&boat), esc(&subj)) };
        h += &format!(r#"<figure style="margin:0"><a href="/img/{id}" target="_blank"><img src="/img/{id}" loading="lazy" alt="{cap}" style="width:100%;height:auto"></a><figcaption>{cap}<br><small>{}</small></figcaption></figure>"#, credit_line(r, esc));
    }
    Ok(h + "</div>")
}

/// "https://commons.wikimedia.org/wiki/File:Ballad_-_Sparkman-Stephens_Neglingevarvet_1950_-_detalj_01.jpg" -> "BALLAD (1950)"
fn boat_from_commons(url: &str) -> Option<String> {
    let f = url.split("File:").nth(1)?;
    let name = f.split("_-_").next()?.split("_by_").next()?.replace('_', " ");
    if name.is_empty() || name.contains('.') { return None }
    let year = f.split(|c: char| !c.is_ascii_digit()).find(|y| y.len() == 4 && (y.starts_with("18") || y.starts_with("19") || y.starts_with("20")));
    Some(match year { Some(y) => format!("{} ({y})", name.to_uppercase()), None => name.to_uppercase() })
}

#[cfg(test)]
mod designer_work_tests {
    #[test]
    fn names_from_commons() {
        assert_eq!(super::boat_from_commons("https://commons.wikimedia.org/wiki/File:Ballad_-_Sparkman-Stephens_Neglingevarvet_1950_-_detalj_01.jpg").as_deref(), Some("BALLAD (1950)"));
        assert_eq!(super::boat_from_commons("https://commons.wikimedia.org/wiki/File:Anitra_by_Sparkman-Stephens_Neglingevarvet_1959_at_Big_Boat_Race_2021.jpg").as_deref(), Some("ANITRA (1959)"));
        assert_eq!(super::boat_from_commons("https://example.com/x.jpg"), None);
    }
}
