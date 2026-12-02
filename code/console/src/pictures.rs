//! Pictures tab (BJ Dec 2): a curator adds, crops, replaces, reorders and hides a class's pictures with his own media files.
//! Cropping happens in the browser on a copy (which also drops the file's GPS and camera data); what is saved is a new picture.
//! A replaced or hidden picture stays on file (status rejected), so it can be shown again. A credit is never made up: left blank,
//! the licence is "Credit pending" and the public pages show no credit line.
use std::collections::HashMap;

use anyhow::{Result, anyhow, ensure};
use sqlx::{PgConnection, Row};

use crate::{curators::who, esc};

pub const MAX_BYTES: usize = crate::photos::MAX_BYTES;
const LICENCES: [&str; 8] = ["Credit pending", "Own work", "Used with permission", "Public domain", "CC0", "CC BY 4.0", "CC BY-SA 4.0", "CC BY-SA 3.0"];
const KINDS: [(&str, &str); 5] = [("photo", "Photo"), ("interior", "Interior"), ("line_drawing", "Line drawing"), ("sail_plan", "Sail plan"), ("brochure", "Brochure")];

pub async fn home(conn: &mut PgConnection) -> Result<String> {
    let rows = sqlx::query("SELECT d.entity_id::text, d.label, count(i.*) FILTER (WHERE i.status = 'accepted'), count(i.*) FILTER (WHERE i.status = 'accepted' AND i.license = 'Credit pending'),
            count(i.*) FILTER (WHERE i.status = 'proposed')
          FROM core.entity d JOIN bronze.image i ON i.design_id = d.entity_id AND i.depicts <> 'emblem' WHERE d.entity_type = 'design' AND d.merged_into IS NULL GROUP BY 1, 2 ORDER BY 2").fetch_all(&mut *conn).await?;
    let all: Vec<String> = sqlx::query_scalar("SELECT DISTINCT label FROM core.entity WHERE entity_type = 'design' AND merged_into IS NULL ORDER BY 1").fetch_all(&mut *conn).await?;
    let mut h = format!(r##"<h2>Pictures</h2><p class="hint">Pick a class to add, crop, replace, reorder or hide its pictures. Changes are live at once; a class page may take ten minutes to show them.</p>
<form class="card-box" hx-get="/pictures/open" hx-target="#detail"><input name="class" list="picclasses" size="36" placeholder="class, e.g. Morris M42" required> <button class="ok">Open</button>
<datalist id="picclasses">{}</datalist></form><h3>Classes with pictures</h3><table><tr><th>Class</th><th>Shown</th><th>No credit yet</th><th>Waiting or held back</th></tr>"##,
        all.iter().map(|l| format!(r#"<option value="{}">"#, esc(l))).collect::<String>());
    for r in rows {
        let (id, label, n, pend, wait): (String, String, i64, i64, i64) = (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4));
        h += &format!(r##"<tr><td><a href="/pictures/{id}" hx-get="/pictures/{id}" hx-target="#detail" hx-push-url="true">{}</a></td><td>{n}</td><td>{pend}</td><td>{wait}</td></tr>"##, esc(&label));
    }
    Ok(h + "</table>")
}

pub async fn find(conn: &mut PgConnection, label: &str) -> Result<String> {
    let id: Option<String> = sqlx::query_scalar("SELECT entity_id::text FROM core.entity WHERE entity_type = 'design' AND merged_into IS NULL AND lower(label) = lower($1) LIMIT 1")
        .bind(label.trim()).fetch_optional(&mut *conn).await?;
    match id { Some(id) => page(conn, &id, "").await, None => Ok(format!(r#"<p class="err">No class called "{}".</p>{}"#, esc(label), home(conn).await?)) }
}

fn options(list: &[(&str, &str)], now: &str) -> String {
    list.iter().map(|(v, t)| format!(r#"<option value="{v}"{}>{t}</option>"#, if *v == now { " selected" } else { "" })).collect()
}
fn licences(now: &str) -> String {
    let mut l: Vec<(&str, &str)> = LICENCES.iter().map(|x| (*x, *x)).collect();
    if !now.is_empty() && !LICENCES.contains(&now) { l.push((now, now)); }
    l.iter().map(|(v, t)| format!(r#"<option value="{}"{}>{}</option>"#, esc(v), if *v == now { " selected" } else { "" }, esc(t))).collect()
}

pub async fn page(conn: &mut PgConnection, design: &str, msg: &str) -> Result<String> {
    let label: String = sqlx::query_scalar("SELECT label FROM core.entity WHERE entity_id::text = $1 AND entity_type = 'design' AND merged_into IS NULL")
        .bind(design).fetch_optional(&mut *conn).await?.ok_or_else(|| anyhow!("that class is not on file"))?;
    let rows = sqlx::query("SELECT image_id, coalesce(caption, ''), coalesce(author, ''), license, kind, coalesce(role, 'gallery'), status, coalesce(page_url, '') FROM bronze.image
          WHERE design_id::text = $1 AND depicts <> 'emblem' ORDER BY status <> 'accepted', (role = 'header') IS NOT TRUE, sort, image_id").bind(design).fetch_all(&mut *conn).await?;
    let mut h = format!(r##"<p><a href="/pictures" hx-get="/pictures" hx-target="#detail" hx-push-url="true">← All classes</a></p><h2>{} <small class="muted">pictures</small></h2>{msg}<div id="pic-err"></div>
<p><a href="/class/{design}" target="_blank">Class page</a></p>
<div class="card-box" id="pic-editor"><h3 style="margin-top:0" id="pic-title">Add a picture</h3>
<p><input type="file" id="pic-file" accept="image/*"> <small class="muted">JPEG, PNG or WebP; iPhone HEIC works in Safari. Drag on the picture to crop.</small></p>
<canvas id="pic-canvas" style="display:none;max-width:100%;cursor:crosshair;touch-action:none;border:1px solid var(--line)"></canvas>
<p id="pic-tools" style="display:none"><button type="button" id="pic-rot">Rotate</button> <button type="button" id="pic-trim">Trim edges</button> <button type="button" id="pic-whole">Whole picture</button> <span class="muted" id="pic-size"></span></p>
<p>Caption <input id="pic-caption" size="40" maxlength="160"> Kind <select id="pic-kind">{}</select> <label><input type="checkbox" id="pic-header"> main picture at the top</label></p>
<p>Credit <input id="pic-author" size="28" maxlength="120" placeholder="photographer or owner of the picture"> Licence <select id="pic-license">{}</select></p>
<p><button type="button" class="ok" id="pic-save" disabled>Save picture</button> <button type="button" id="pic-cancel" style="display:none">Cancel</button> <span id="pic-busy" class="muted"></span></p></div>"##,
        esc(&label), options(&KINDS, "photo"), licences("Credit pending"));
    if rows.is_empty() { h += r#"<p class="muted">No pictures yet.</p>"#; }
    h += r#"<div style="display:grid;grid-template-columns:repeat(auto-fill,minmax(300px,1fr));gap:16px;align-items:start">"#;
    for r in &rows {
        let (id, cap, author, lic, kind, role, status, url): (i64, String, String, String, String, String, String, String) =
            (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4), r.get(5), r.get(6), r.get(7));
        let live = status == "accepted";
        let act = |a: &str, t: &str| format!(r##"<button hx-post="/pictures/image/{id}/{a}" hx-target="#detail">{t}</button> "##);
        h += &format!(r##"<div class="card-box" style="{}"><img src="/img/{id}" style="width:100%;height:auto;display:block" loading="lazy" alt="">
<p><b>{}</b></p><p>{}{}<button type="button" onclick="nalaPic.edit({id}, this)" data-caption="{}" data-author="{}" data-license="{}" data-kind="{kind}" data-header="{}">Crop or replace</button></p>
<form hx-post="/pictures/image/{id}/text" hx-target="#detail"><p><input name="caption" value="{}" size="30" maxlength="160" placeholder="caption"></p><p><input name="author" value="{}" size="22" maxlength="120" placeholder="credit">
<select name="license">{}</select></p><p><select name="kind">{}</select> <button>Save words</button></p></form>{}</div>"##,
            if live { "" } else { "opacity:.6" },
            match status.as_str() { "accepted" if role == "header" => "Main picture", "accepted" => "Shown", "proposed" => "Waiting or held back (not shown)", _ => "Hidden (not shown)" },
            if live { format!("{}{}{}{}", if role == "header" { String::new() } else { act("header", "Make main") }, act("up", "↑"), act("down", "↓"), act("hide", "Hide")) } else { act("show", "Show") },
            "", esc(&cap), esc(&author), esc(&lic), role == "header",
            esc(&cap), esc(&author), licences(&lic), options(&KINDS, &kind),
            if url.is_empty() { String::new() } else { format!(r#"<small><a href="{}" target="_blank" rel="noopener">source</a></small>"#, esc(&url)) });
    }
    h += "</div>";
    Ok(h + &SCRIPT.replace("@@DESIGN@@", design))
}

/// Crop, rotate, trim and upload, all in the browser
const SCRIPT: &str = r##"<script>
window.nalaPic = (function () {
  const $ = id => document.getElementById(id), design = "@@DESIGN@@", MAX = 2400;
  let img = null, box = null, drag = null, replace = 0, scale = 1;
  const cv = $("pic-canvas"), ctx = cv.getContext("2d");
  function draw() {
    if (!img) return;
    scale = Math.min(1, 900 / img.width, 620 / img.height);
    cv.width = Math.round(img.width * scale); cv.height = Math.round(img.height * scale);
    ctx.drawImage(img, 0, 0, cv.width, cv.height);
    if (box) { ctx.fillStyle = "rgba(0,0,0,.5)"; const x = box.x * scale, y = box.y * scale, w = box.w * scale, h = box.h * scale;
      ctx.fillRect(0, 0, cv.width, y); ctx.fillRect(0, y + h, cv.width, cv.height - y - h); ctx.fillRect(0, y, x, h); ctx.fillRect(x + w, y, cv.width - x - w, h);
      ctx.strokeStyle = "#fff"; ctx.lineWidth = 2; ctx.strokeRect(x, y, w, h); }
    const b = box || { w: img.width, h: img.height };
    $("pic-size").textContent = Math.round(b.w) + " × " + Math.round(b.h) + (b.w < 900 ? " (small: may look soft)" : "");
  }
  function use(c) { img = c; box = null; cv.style.display = "block"; $("pic-tools").style.display = ""; $("pic-save").disabled = false; draw(); }
  function load(src, done) { const i = new Image(); i.onload = () => { const c = document.createElement("canvas"); c.width = i.naturalWidth; c.height = i.naturalHeight;
      const k = c.getContext("2d"); k.fillStyle = "#fff"; k.fillRect(0, 0, c.width, c.height); k.drawImage(i, 0, 0); use(c); if (done) done(); };
    i.onerror = () => fail("That file cannot be opened as a picture here. Save it as JPEG or PNG and try again."); i.src = src; }
  function fail(t) { $("pic-err").innerHTML = ""; const p = document.createElement("p"); p.className = "err"; p.textContent = t; $("pic-err").append(p); $("pic-busy").textContent = ""; $("pic-save").disabled = !img; }
  function at(e) { const r = cv.getBoundingClientRect(); return { x: Math.max(0, Math.min(img.width, (e.clientX - r.left) / r.width * img.width)), y: Math.max(0, Math.min(img.height, (e.clientY - r.top) / r.height * img.height)) }; }
  cv.onpointerdown = e => { if (!img) return; cv.setPointerCapture(e.pointerId); drag = at(e); };
  cv.onpointermove = e => { if (!drag) return; const p = at(e); box = { x: Math.min(p.x, drag.x), y: Math.min(p.y, drag.y), w: Math.abs(p.x - drag.x), h: Math.abs(p.y - drag.y) }; draw(); };
  cv.onpointerup = () => { drag = null; if (box && (box.w < 20 || box.h < 20)) box = null; draw(); };
  $("pic-file").onchange = e => { const f = e.target.files[0]; if (!f) return; $("pic-err").innerHTML = ""; const u = URL.createObjectURL(f); load(u, () => URL.revokeObjectURL(u)); };
  $("pic-whole").onclick = () => { box = null; draw(); };
  $("pic-rot").onclick = () => { const c = document.createElement("canvas"); c.width = img.height; c.height = img.width; const k = c.getContext("2d"); k.translate(c.width, 0); k.rotate(Math.PI / 2); k.drawImage(img, 0, 0); use(c); };
  // a band of one flat colour along an edge (a screenshot's border) is left out
  $("pic-trim").onclick = () => { const k = img.getContext("2d"), W = img.width, H = img.height, d = k.getImageData(0, 0, W, H).data;
    const flat = (n, at) => { let a = [255, 255, 255], b = [0, 0, 0]; for (let i = 0; i < n; i += Math.max(1, n >> 8)) { const o = at(i) * 4; for (let j = 0; j < 3; j++) { a[j] = Math.min(a[j], d[o + j]); b[j] = Math.max(b[j], d[o + j]); } } return Math.max(b[0] - a[0], b[1] - a[1], b[2] - a[2]) < 18; };
    let l = 0, r = W - 1, t = 0, m = H - 1; const row = y => flat(W, x => y * W + x), col = x => flat(H, y => y * W + x);
    while (t < H / 3 && row(t)) t++; while (m > H * 2 / 3 && row(m)) m--; while (l < W / 3 && col(l)) l++; while (r > W * 2 / 3 && col(r)) r--;
    box = { x: l, y: t, w: r - l + 1, h: m - t + 1 }; draw(); };
  $("pic-cancel").onclick = () => htmx.ajax("GET", "/pictures/" + design, "#detail");
  $("pic-save").onclick = () => { if (!img) return; const b = box || { x: 0, y: 0, w: img.width, h: img.height }, f = Math.min(1, MAX / b.w, MAX / b.h), c = document.createElement("canvas");
    c.width = Math.max(1, Math.round(b.w * f)); c.height = Math.max(1, Math.round(b.h * f)); c.getContext("2d").drawImage(img, b.x, b.y, b.w, b.h, 0, 0, c.width, c.height);
    $("pic-save").disabled = true; $("pic-busy").textContent = "Saving…";
    c.toBlob(async blob => { const d = new FormData(); d.append("caption", $("pic-caption").value); d.append("author", $("pic-author").value); d.append("license", $("pic-license").value);
      d.append("kind", $("pic-kind").value); d.append("header", $("pic-header").checked ? "1" : ""); d.append("replace", replace || ""); d.append("width", c.width); d.append("height", c.height); d.append("photo", blob, "picture.jpg");
      try { const r = await fetch("/pictures/" + design + "/upload", { method: "POST", body: d }); const t = await r.text(); if (!r.ok) return fail(t || "Not saved.");
        htmx.ajax("GET", "/pictures/" + design, "#detail"); } catch (e) { fail("Not saved: no connection."); } }, "image/jpeg", .9); };
  return { edit(id, b) { replace = id; $("pic-title").textContent = "Crop or replace this picture"; $("pic-caption").value = b.dataset.caption; $("pic-author").value = b.dataset.author; $("pic-license").value = b.dataset.license;
      $("pic-kind").value = b.dataset.kind; $("pic-header").checked = b.dataset.header === "true"; $("pic-cancel").style.display = ""; $("pic-err").innerHTML = ""; load("/img/" + id); $("pic-editor").scrollIntoView({ behavior: "smooth" }); } };
})();
</script>"##;

fn clean(f: &HashMap<String, String>, k: &str, max: usize) -> Result<String> {
    let v = f.get(k).map(|s| s.split_whitespace().collect::<Vec<_>>().join(" ")).unwrap_or_default();
    ensure!(v.chars().count() <= max, "{k}: up to {max} characters");
    Ok(v)
}
/// caption, author, licence, kind, checked
fn words(f: &HashMap<String, String>) -> Result<(String, String, String, String)> {
    let lic = clean(f, "license", 60)?;
    let lic = if lic.is_empty() { "Credit pending".to_string() } else { lic };
    let kind = clean(f, "kind", 20)?;
    let kind = if kind.is_empty() { "photo".to_string() } else { kind };
    ensure!(KINDS.iter().any(|k| k.0 == kind), "unknown kind of picture");
    Ok((clean(f, "caption", 160)?, clean(f, "author", 120)?, lic, kind))
}
/// The stored credit: the real one, or the words that keep the public page silent
fn credit(author: &str, lic: &str) -> String { if author.is_empty() { lic.to_string() } else { format!("{author} / {lic}") } }

async fn only_header(conn: &mut PgConnection, design: &str) -> Result<()> {
    sqlx::query("UPDATE bronze.image SET role = 'gallery' WHERE design_id::text = $1 AND role = 'header' AND depicts <> 'emblem'").bind(design).execute(&mut *conn).await?;
    Ok(())
}

pub async fn upload(conn: &mut PgConnection, design: &str, f: &HashMap<String, String>, bytes: &[u8]) -> Result<()> {
    ensure!(!bytes.is_empty(), "Choose a picture first.");
    ensure!(bytes.len() <= MAX_BYTES, "That picture is over 8 MB.");
    let mime = crate::photos::sniff(bytes).ok_or_else(|| anyhow!("That is not a JPEG, PNG or WebP picture."))?;
    let (caption, author, lic, kind) = words(f)?;
    let label: String = sqlx::query_scalar("SELECT label FROM core.entity WHERE entity_id::text = $1 AND entity_type = 'design' AND merged_into IS NULL")
        .bind(design).fetch_optional(&mut *conn).await?.ok_or_else(|| anyhow!("That class is not on file."))?;
    let replace: Option<i64> = f.get("replace").and_then(|v| v.parse().ok());
    let old: Option<(Option<String>, i32, Option<String>, String, String)> = match replace {
        Some(id) => Some(sqlx::query_as("SELECT role, sort, page_url, depicts, status FROM bronze.image WHERE image_id = $1 AND design_id::text = $2").bind(id).bind(design)
            .fetch_optional(&mut *conn).await?.ok_or_else(|| anyhow!("The picture to replace is not on this class."))?),
        None => None,
    };
    let sha: String = sqlx::query_scalar("SELECT encode(sha256($1), 'hex')").bind(bytes).fetch_one(&mut *conn).await?;
    let dup: bool = sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM bronze.image WHERE sha256 = $1)").bind(&sha).fetch_one(&mut *conn).await?;
    ensure!(!dup, "We already have exactly this picture. If it is hidden, press Show on it.");
    let header = f.get("header").is_some_and(|v| v == "1");
    if let Some(id) = replace {
        sqlx::query("UPDATE bronze.image SET status = 'rejected', decided_by = $2, decided_at = now() WHERE image_id = $1").bind(id).bind(who()).execute(&mut *conn).await?;
    }
    if header { only_header(conn, design).await?; }
    let sort: i32 = match &old { Some(o) => o.1, None => sqlx::query_scalar("SELECT coalesce(max(sort), 0) + 10 FROM bronze.image WHERE design_id::text = $1 AND status = 'accepted'").bind(design).fetch_one(&mut *conn).await? };
    let num = |k: &str| f.get(k).and_then(|v| v.parse::<i32>().ok()).filter(|v| (1..=20_000).contains(v));
    let (page_url, depicts) = match &old { Some(o) => (o.2.clone(), o.3.clone()), None => (None, "sistership".into()) };
    sqlx::query("WITH i AS (INSERT INTO bronze.image (sha256, depicts, kind, subject, design_id, source, title, local_path, mime, width, height, license, author, credit, status, decided_by, decided_at, role, sort, caption, page_url)
          VALUES ($1, $2, $3, $4, $5::uuid, 'Curator', 'curator upload', 'db:curator', $6, $7, $8, $9, nullif($10, ''), $11, 'accepted', $12, now(), $13, $14, nullif($15, ''), $16) RETURNING image_id)
          INSERT INTO bronze.image_file (image_id, bytes) SELECT image_id, $17 FROM i")
        .bind(&sha).bind(&depicts).bind(&kind).bind(&label).bind(design).bind(mime).bind(num("width")).bind(num("height")).bind(&lic).bind(&author).bind(credit(&author, &lic))
        .bind(who()).bind(if header { "header" } else { "gallery" }).bind(sort).bind(&caption).bind(&page_url).bind(bytes).execute(&mut *conn).await?;
    Ok(())
}

pub async fn act(conn: &mut PgConnection, id: i64, action: &str, f: &HashMap<String, String>) -> Result<String> {
    let design: String = sqlx::query_scalar("SELECT design_id::text FROM bronze.image WHERE image_id = $1 AND design_id IS NOT NULL AND depicts <> 'emblem'").bind(id).fetch_optional(&mut *conn).await?.ok_or_else(|| anyhow!("that picture is not on a class"))?;
    let status = |s: &'static str| sqlx::query("UPDATE bronze.image SET status = $2, role = CASE WHEN $2 = 'accepted' AND role = 'header' THEN 'gallery' ELSE role END, decided_by = $3, decided_at = now() WHERE image_id = $1").bind(id).bind(s).bind(who());
    match action {
        "hide" => { status("rejected").execute(&mut *conn).await?; }
        "show" => { status("accepted").execute(&mut *conn).await?; }
        "header" => { only_header(conn, &design).await?; sqlx::query("UPDATE bronze.image SET role = 'header' WHERE image_id = $1 AND status = 'accepted'").bind(id).execute(&mut *conn).await?; }
        "up" | "down" => {
            let mut ids: Vec<i64> = sqlx::query_scalar("SELECT image_id FROM bronze.image WHERE design_id::text = $1 AND status = 'accepted' AND depicts <> 'emblem' ORDER BY (role = 'header') IS NOT TRUE, sort, image_id").bind(&design).fetch_all(&mut *conn).await?;
            if let Some(i) = ids.iter().position(|x| *x == id) {
                let j = if action == "up" { i.checked_sub(1) } else { Some(i + 1).filter(|j| *j < ids.len()) };
                if let Some(j) = j { ids.swap(i, j); }
            }
            for (n, x) in ids.iter().enumerate() { sqlx::query("UPDATE bronze.image SET sort = $2 WHERE image_id = $1").bind(x).bind((n as i32 + 1) * 10).execute(&mut *conn).await?; }
        }
        "text" => {
            let (caption, author, lic, kind) = words(f)?;
            sqlx::query("UPDATE bronze.image SET caption = nullif($2, ''), author = nullif($3, ''), license = $4, credit = $5, kind = $6 WHERE image_id = $1")
                .bind(id).bind(&caption).bind(&author).bind(&lic).bind(credit(&author, &lic)).bind(&kind).execute(&mut *conn).await?;
        }
        _ => return Err(anyhow!("unknown action")),
    }
    page(conn, &design, r#"<p class="ok-msg">Saved.</p>"#).await
}
