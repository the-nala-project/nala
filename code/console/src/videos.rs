//! "Featured on video" (migration 59): videos that toured one boat, linked from her dossier (free, in the preview).
//! BJ adds them on the console's Videos tab once he has confirmed it is her (the name on the transom).

use anyhow::Result;
use sqlx::{PgConnection, Row};

use crate::esc;

/// Our own play mark, a thin brass ring and triangle, in place of YouTube's red button and the phone's blue emoji (BJ Dec 12 2026)
const PLAY: &str = r##"<svg class="play" viewBox="0 0 24 24" width="22" height="22" aria-hidden="true" style="flex:none;vertical-align:-5px;margin-right:8px"><circle cx="12" cy="12" r="11" fill="none" stroke="var(--brass, #b08d57)" stroke-width="1.3"/><path d="M9.8 7.8v8.4l6.6-4.2z" fill="var(--brass, #b08d57)"/></svg>"##;
const FILM_CSS: &str = r#"<style>.films { margin:2px 0 12px; max-width:640px; } .film { border-top:1px solid var(--line, #e2d6c3); } .film:last-child { border-bottom:1px solid var(--line, #e2d6c3); }
.film summary { display:flex; align-items:center; gap:4px; padding:9px 2px; cursor:pointer; list-style:none; } .film summary::-webkit-details-marker { display:none; }
.film summary:hover span { text-decoration:underline; text-decoration-color:var(--brass, #b08d57); text-underline-offset:3px; } .film small { display:inline; }
.film iframe { display:block; width:100%; aspect-ratio:16/9; border:0; margin:2px 0 6px; } .film > small { display:block; padding-bottom:10px; }</style>"#;

/// The free block on a dossier
pub async fn dossier_block(conn: &mut PgConnection, hull: &str) -> Result<String> {
    let have: bool = sqlx::query_scalar("SELECT to_regclass('gold.hull_video') IS NOT NULL").fetch_one(&mut *conn).await?;
    if !have { return Ok(String::new()) }
    let rows = sqlx::query("SELECT url, channel, title, to_char(published, 'FMMonth YYYY') FROM gold.hull_video WHERE hull_id = $1::uuid AND status = 'accepted' ORDER BY published NULLS LAST")
        .bind(hull).fetch_all(&mut *conn).await?;
    if rows.is_empty() { return Ok(String::new()) }
    let items: String = rows.iter().map(|r| {
        let (url, ch, t, p): (String, String, String, Option<String>) = (r.get(0), r.get(1), r.get(2), r.get(3));
        format!(r#"<li style="list-style:none">{PLAY}<a href="{}" target="_blank" rel="noopener">{}</a> <small class="muted">on {}{}</small></li>"#, esc(&url), esc(&t), esc(&ch),
            p.map(|p| format!(", {p}")).unwrap_or_default())
    }).collect();
    Ok(format!(r#"<div class="buy"><p><b>Featured on video</b></p><ul>{items}</ul><p class="muted"><small>Opens on the creator's channel.</small></p></div>"#))
}

/// A builder's or class's page (migration 87): YouTube videos play on the page (privacy-enhanced player), other addresses are links
pub async fn entity_block(conn: &mut PgConnection, entity: &str) -> Result<String> {
    let have: bool = sqlx::query_scalar("SELECT to_regclass('gold.entity_video') IS NOT NULL").fetch_one(&mut *conn).await?;
    if !have { return Ok(String::new()) }
    let rows: Vec<(String, String, String)> = sqlx::query_as("SELECT url, channel, title FROM gold.entity_video WHERE entity_id = $1::uuid ORDER BY sort, title")
        .bind(entity).fetch_all(&mut *conn).await?;
    let (mut links, mut vids) = (String::new(), String::new());
    for (url, ch, t) in &rows {
        let (u, t, ch) = (esc(url), esc(t), esc(ch));
        match youtube_id(url) {
            // title with a brass play mark; YouTube's own preview box stays out of sight until she is clicked (BJ Dec 12). No script:
            // a lazy frame inside a closed <details> is not fetched, so nothing loads from YouTube before the click either
            Some(v) => vids += &format!(r#"<details class="film"><summary>{PLAY}<span>{t} <small class="muted">{ch}</small></span></summary>
<iframe src="https://www.youtube-nocookie.com/embed/{v}?autoplay=1&amp;rel=0" title="{t}" loading="lazy" referrerpolicy="strict-origin-when-cross-origin" allow="autoplay; encrypted-media; picture-in-picture; fullscreen" allowfullscreen></iframe>
<small><a href="{u}" target="_blank" rel="noopener">Open it on {ch}'s channel</a></small></details>"#),
            None => links += &format!(r#"{}<a href="{u}" target="_blank" rel="noopener">{t}</a>"#, if links.is_empty() { "" } else { " · " }),
        }
    }
    if !links.is_empty() { links = format!("<p><b>More:</b> {links}</p>") }
    if !vids.is_empty() { vids = format!(r#"{FILM_CSS}<p id="watch"><b>Watch</b></p><div class="films">{vids}</div>{OPEN_FILM}"#) }
    Ok(links + &vids)
}

/// One film inside a written page: same closed player as a class page. Put {FILM:id|title|channel} in the page's text
pub fn fill_films(page: &str) -> String {
    let (mut out, mut rest, mut first) = (String::new(), page, true);
    while let Some((before, tail)) = rest.split_once("{FILM:") {
        let Some((spec, after)) = tail.split_once('}') else { break };
        let mut f = spec.splitn(3, '|');
        let (v, t, ch) = (esc(f.next().unwrap_or("")), esc(f.next().unwrap_or("")), esc(f.next().unwrap_or("")));
        // "id@297": start at 297 seconds (BJ Dec 28 2026: the Spirit 54 tour from 4:57)
        let (v, at) = match v.split_once('@') { Some((i, s)) if s.chars().all(|c| c.is_ascii_digit()) => (i.to_string(), s.to_string()), _ => (v.clone(), String::new()) };
        let (start, tlink) = if at.is_empty() { (String::new(), String::new()) } else { (format!("start={at}&amp;"), format!("&amp;t={at}s")) };
        out += before;
        if first { out += FILM_CSS; first = false }
        out += &format!(r#"<div class="films"><details class="film"><summary>{PLAY}<span>{t} <small class="muted">{ch}</small></span></summary>
<iframe src="https://www.youtube-nocookie.com/embed/{v}?{start}autoplay=1&amp;rel=0" title="{t}" loading="lazy" referrerpolicy="strict-origin-when-cross-origin" allow="autoplay; encrypted-media; picture-in-picture; fullscreen" allowfullscreen></iframe>
<small><a href="https://www.youtube.com/watch?v={v}{tlink}" target="_blank" rel="noopener">Open it on {ch}'s channel</a></small></details></div>"#);
        rest = after;
    }
    out + rest
}

pub(crate) fn youtube_id(url: &str) -> Option<&str> {
    let v = url.strip_prefix("https://www.youtube.com/watch?v=")?;
    (v.len() == 11 && v.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-')).then_some(v)
}

/// Console: the list and an add form
pub async fn console_page(conn: &mut PgConnection, msg: &str) -> Result<String> {
    let rows = sqlx::query("SELECT v.hull_id::text, e.label, v.channel, v.title, v.url, v.note FROM gold.hull_video v JOIN core.entity e ON e.entity_id = v.hull_id
                             WHERE v.status = 'accepted' ORDER BY v.added_at DESC LIMIT 300").fetch_all(&mut *conn).await?;
    let mut h = format!(r##"<h2>Videos</h2>{msg}<p class="hint">A video that toured THIS boat (confirm the name on the transom). Shown free on her dossier as a link
to the creator's channel. No owner, no contact details from the description.</p>
<form hx-post="/videos/add" hx-target="#detail" class="card-box">
<p><input name="hull" placeholder="hull id (from her console page)" size="38" required> <input name="url" placeholder="https://www.youtube.com/watch?v=..." size="44" required></p>
<p><input name="channel" placeholder="channel, e.g. Yacht Hunters" size="24" required> <input name="title" placeholder="title, e.g. EP7: Around the world in a B-40" size="44" required>
<input name="published" type="date"></p><p><input name="note" placeholder="how we know it is her" size="60"> <button class="ok">Add</button></p></form>
<table><tr><th>Boat</th><th>Video</th><th>How we know</th></tr>"##);
    for r in rows {
        let (id, label, ch, t, url, note): (String, String, String, String, String, Option<String>) = (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4), r.get(5));
        h += &format!(r#"<tr><td><a href="/report/{id}">{}</a></td><td><a href="{}" target="_blank">{}</a><small>{}</small></td><td>{}</td></tr>"#,
            esc(&label), esc(&url), esc(&t), esc(&ch), esc(note.as_deref().unwrap_or("")));
    }
    Ok(h + "</table>")
}

#[derive(serde::Deserialize)]
pub struct Add { pub hull: String, pub url: String, pub channel: String, pub title: String, #[serde(default)] pub published: String, #[serde(default)] pub note: String }

pub async fn add(conn: &mut PgConnection, f: &Add) -> Result<String> {
    let url = f.url.trim().replace("http://", "https://").replace("https://youtube.com", "https://www.youtube.com");
    let url = url.split('&').next().unwrap_or(&url).to_string();   // drop &t=, &list= and the like
    let id_ok = |p: &str, n: usize| url.strip_prefix(p).map(|r| r.len() == n && r.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-')).unwrap_or(false);
    let vimeo = url.strip_prefix("https://vimeo.com/").map(|r| !r.is_empty() && r.bytes().all(|b| b.is_ascii_digit())).unwrap_or(false);
    if !(id_ok("https://www.youtube.com/watch?v=", 11) || id_ok("https://youtu.be/", 11) || vimeo) {
        return Ok(r#"<p class="err">That link isn't a YouTube watch link or a Vimeo link.</p>"#.into());
    }
    if f.channel.trim().is_empty() || f.title.trim().is_empty() { return Ok(r#"<p class="err">Give the channel and the title.</p>"#.into()) }
    let ok: bool = sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM core.entity WHERE entity_id::text = $1 AND entity_type = 'hull' AND merged_into IS NULL)")
        .bind(f.hull.trim()).fetch_one(&mut *conn).await?;
    if !ok { return Ok(r#"<p class="err">No such boat: paste the hull id from her console page.</p>"#.into()) }
    let r = sqlx::query("INSERT INTO gold.hull_video (hull_id, url, channel, title, published, note) VALUES ($1::uuid, $2, $3, $4, NULLIF($5, '')::date, NULLIF($6, ''))
                         ON CONFLICT (hull_id, url) DO UPDATE SET channel = EXCLUDED.channel, title = EXCLUDED.title, published = EXCLUDED.published, note = EXCLUDED.note, status = 'accepted'")
        .bind(f.hull.trim()).bind(&url).bind(f.channel.trim()).bind(f.title.trim()).bind(f.published.trim()).bind(f.note.trim()).execute(&mut *conn).await;
    r?;
    Ok(r#"<p class="ok-msg">Added: it shows on her dossier now.</p>"#.into())
}

/// "Watch the film" and the film picture at the top open the first film and start it, instead of only scrolling to a closed row
/// (BJ Dec 31 2026: "Watch the video doesn't work")
const OPEN_FILM: &str = r##"<script>document.querySelectorAll('a[href="#watch"]').forEach(function(a){a.addEventListener('click',function(){var d=document.querySelector('.films details.film');if(d){d.open=true;}});});</script>"##;
