//! Member photo uploads (Claude's file; BJ, Nov 30 2026). A signed-in member adds a photo to a class page:
//!   GET/POST /class/<id>/photo   JPEG, PNG or WebP up to 8 MB, a caption, and a yes to "I took this photo and you may show it
//!                                credited to my display name". It is stored in the database (migration 45) as PROPOSED and
//!                                appears in the class gallery only after BJ approves it on the curator's Images tab.
//! Five uploads per member per day. The member's email is never shown; the credit is their display name.

use anyhow::Result;
use sqlx::PgConnection;

use crate::esc;
use crate::journal::{Member, article};

pub const MAX_BYTES: usize = 8 * 1024 * 1024;

/// The file type from its first bytes (never from the name or the browser's word)
pub fn sniff(b: &[u8]) -> Option<&'static str> {
    if b.starts_with(&[0xFF, 0xD8, 0xFF]) { Some("image/jpeg") }
    else if b.starts_with(&[0x89, b'P', b'N', b'G', 0x0D, 0x0A, 0x1A, 0x0A]) { Some("image/png") }
    else if b.len() > 12 && &b[0..4] == b"RIFF" && &b[8..12] == b"WEBP" { Some("image/webp") }
    else { None }
}

pub async fn form(conn: &mut PgConnection, design: &str, msg: &str) -> Result<Option<String>> {
    let label: Option<String> = sqlx::query_scalar("SELECT label FROM core.entity WHERE entity_id = $1::uuid AND entity_type = 'design' AND merged_into IS NULL")
        .bind(design).fetch_optional(&mut *conn).await?;
    let Some(label) = label else { return Ok(None) };
    Ok(Some(article(&format!(r#"<p class="kicker">Class journal</p><h1>Add a photo of a {l}</h1>{msg}
<p>A photo you took of a {l}: under sail, on the hard, a detail of her joinery. It appears in the class gallery, credited to your display name,
once our curator has approved it.</p>
<form method="post" action="/class/{design}/photo" enctype="multipart/form-data">
<p><input type="file" name="photo" accept="image/jpeg,image/png,image/webp" required> <small class="muted">JPEG, PNG or WebP, up to 8 MB</small></p>
<p><input name="caption" maxlength="160" size="60" placeholder="Caption, e.g. 'Off Castine, August 2019' (no owner names, please)"></p>
<p><label><input type="checkbox" name="consent" value="yes" required> I took this photo, and Pedigreed Yacht Guide may show it on this site credited to my display name.</label></p>
<p><button class="ok">Send for review</button> <a href="/class/{design}">Cancel</a></p></form>"#, l = esc(&label)))))
}

/// Store one upload as a proposed gallery picture; Err(message) for the member when it is refused
pub async fn save(conn: &mut PgConnection, m: &Member, design: &str, bytes: &[u8], caption: &str, consent: bool) -> Result<std::result::Result<(), String>> {
    if !consent { return Ok(Err("Please confirm that you took the photo and that we may show it.".into())); }
    if bytes.is_empty() { return Ok(Err("Please choose a photo.".into())); }
    if bytes.len() > MAX_BYTES { return Ok(Err("That file is over 8 MB. Please send a smaller copy.".into())); }
    let Some(mime) = sniff(bytes) else { return Ok(Err("That file is not a JPEG, PNG or WebP picture.".into())) };
    let caption = caption.trim();
    if caption.chars().count() > 160 || caption.contains(['<', '>']) { return Ok(Err("The caption is up to 160 characters, without &lt; or &gt;.".into())); }
    let today: i64 = sqlx::query_scalar("SELECT count(*) FROM bronze.image WHERE title = $1 AND loaded_at > now() - interval '1 day'")
        .bind(format!("member upload {}", m.id)).fetch_one(&mut *conn).await?;
    if today >= 5 { return Ok(Err("You have sent five photos today; please send more tomorrow.".into())); }
    let label: Option<String> = sqlx::query_scalar("SELECT label FROM core.entity WHERE entity_id = $1::uuid AND entity_type = 'design' AND merged_into IS NULL")
        .bind(design).fetch_optional(&mut *conn).await?;
    let Some(label) = label else { return Ok(Err("That class was not found.".into())) };
    let name = m.display_name.clone().unwrap_or_else(|| "a member".into());
    let sha: String = sqlx::query_scalar("SELECT encode(sha256($1), 'hex')").bind(bytes).fetch_one(&mut *conn).await?;
    let dup: bool = sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM bronze.image WHERE sha256 = $1)").bind(&sha).fetch_one(&mut *conn).await?;
    if dup { return Ok(Err("We already have this photo.".into())); }
    // one statement: the picture and its bytes are stored together or not at all
    sqlx::query("WITH i AS (INSERT INTO bronze.image (sha256, depicts, kind, subject, design_id, source, title, local_path, mime, license, author, credit,
                                  status, role, sort, caption)
         VALUES ($1, 'sistership', 'photo', $2, $3::uuid, 'Member of Pedigreed Yacht Guide', $4, 'db:member', $5, 'Own work', $6, $7, 'proposed', 'gallery', 50, nullif($8, ''))
         RETURNING image_id)
         INSERT INTO bronze.image_file (image_id, bytes) SELECT image_id, $9 FROM i")
        .bind(&sha).bind(&label).bind(design).bind(format!("member upload {}", m.id)).bind(mime).bind(&name)
        .bind(format!("Photo: {name}")).bind(caption).bind(bytes)
        .execute(&mut *conn).await?;
    Ok(Ok(()))
}
