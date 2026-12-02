//! Class journal and member sign-in (migration 42; spec business/CLASS_JOURNAL.md).
//!
//! Public site:
//!   /signin              email (+ display name the first time) -> a one-time link, valid 30 minutes
//!   /signin/<token>      the link: proves the email, starts a 30-day session (cookie `nala_s`)
//!   /signout             ends the session
//!   /account             your display name and your posts with their review status
//!   /class/<id>/share    share an event, a story or a yard tip with that class (signed-in members)
//! Class pages show the approved posts; boat pages show the latest three of their class.
//! Curator console: /journal lists posts waiting for BJ; approve or reject each.
//!
//! Email: the link is sent by mail.rs once NALA_EMAIL_PROVIDER/KEY/FROM are set. Without them it can only be shown on the
//! page, and only when NALA_SIGNIN_SHOW_LINK=1 (staging); otherwise the public site says sign-in is not open yet.
//! Only hashes of links and session tokens are stored. Posters are shown by display name only, never with a boat.

use anyhow::Result;
use axum::http::HeaderMap;
use sqlx::{PgConnection, Row};

use crate::esc;

pub const COOKIE: &str = "nala_s";

pub struct Member { pub id: String, pub email: String, pub display_name: Option<String> }

fn show_link() -> bool { std::env::var("NALA_SIGNIN_SHOW_LINK").as_deref() == Ok("1") }
fn public_url() -> String { std::env::var("NALA_PUBLIC_URL").unwrap_or_else(|_| "http://localhost:8080".into()) }

/// The session token in the request's cookie, if any
fn cookie_token(headers: &HeaderMap) -> Option<String> {
    headers.get_all(axum::http::header::COOKIE).iter().filter_map(|v| v.to_str().ok())
        .flat_map(|v| v.split(';')).map(str::trim)
        .find_map(|kv| kv.strip_prefix(&format!("{COOKIE}=")).map(str::to_string))
        .filter(|t| t.len() == 64 && t.bytes().all(|b| b.is_ascii_hexdigit()))
}

/// The signed-in member, if the cookie holds a live session
pub async fn current(conn: &mut PgConnection, headers: &HeaderMap) -> Result<Option<Member>> {
    let Some(t) = cookie_token(headers) else { return Ok(None) };
    let row = sqlx::query("SELECT c.customer_id::text, c.email::text, c.display_name FROM member.web_session s
                             JOIN member.customer c USING (customer_id)
                            WHERE s.session_hash = sha256(convert_to($1, 'UTF8')) AND s.revoked_at IS NULL AND s.expires_at > now()
                              AND c.status = 'active'")
        .bind(&t).fetch_optional(&mut *conn).await?;
    Ok(row.map(|r| Member { id: r.get(0), email: r.get(1), display_name: r.get(2) }))
}

/// A POST must come from our own pages (the session cookie is SameSite=Lax as well)
pub fn same_origin(headers: &HeaderMap) -> bool {
    match headers.get(axum::http::header::ORIGIN).and_then(|v| v.to_str().ok()) {
        None => true,
        Some(o) => o == public_url().trim_end_matches('/') || o.starts_with("http://localhost:") || o.starts_with("http://127.0.0.1:"),
    }
}

/// A "next" path is only ever one of our own pages
fn safe_next(n: Option<&str>) -> Option<String> {
    n.filter(|p| p.starts_with('/') && !p.starts_with("//") && p.len() < 200
              && p.bytes().all(|b| b.is_ascii_alphanumeric() || b"/_.?=&%-".contains(&b))).map(str::to_string)
}

pub fn article(h: &str) -> String { format!(r#"<article class="report">{h}</article>"#) }

pub fn signin_form(next: Option<&str>, msg: &str) -> String {
    let next = safe_next(next).unwrap_or_default();
    article(&format!(r#"<p class="kicker">Members</p><h1>Sign in</h1>{msg}
<p>No password: we send a one-time sign-in link to your email. New here? Choose the name your posts will show; your email is never shown.</p>
<form method="post" action="/signin" class="buy"><input type="hidden" name="next" value="{}">
<p><input name="email" type="email" placeholder="your email" required autocomplete="email"></p>
<p><input name="display_name" placeholder="display name, new members only (e.g. Bermuda40Sailor)" maxlength="40"></p>
<p><button class="ok">Send me a sign-in link</button></p></form>
<p class="muted">Signing in means you accept the <a href="/legal/terms">terms</a>, including the journal rules.</p>"#, esc(&next)))
}

/// Step 1: record the member (if new) and issue a one-time link
pub async fn signin_request(conn: &mut PgConnection, email: &str, display_name: &str, next: Option<&str>) -> Result<String> {
    let email = email.trim();
    let name = display_name.trim();
    if !email.contains('@') || email.len() > 200 {
        return Ok(signin_form(next, r#"<p class="err">Please type a valid email address.</p>"#));
    }
    if !name.is_empty() && (name.chars().count() < 2 || name.chars().count() > 40 || name.contains(['<', '>', '@'])) {
        return Ok(signin_form(next, r#"<p class="err">A display name is 2 to 40 characters, without &lt; &gt; or @.</p>"#));
    }
    let id: String = sqlx::query_scalar("INSERT INTO member.customer (email) VALUES ($1) ON CONFLICT (email) DO UPDATE SET email = EXCLUDED.email
                                          RETURNING customer_id::text").bind(email).fetch_one(&mut *conn).await?;
    let recent: i64 = sqlx::query_scalar("SELECT count(*) FROM member.signin_link WHERE customer_id = $1::uuid AND created_at > now() - interval '1 hour'")
        .bind(&id).fetch_one(&mut *conn).await?;
    if recent >= 5 {
        return Ok(article(r#"<h1>Too many sign-in links</h1><p>Five links were sent to this address in the last hour. Please use one of those, or try again later.</p>"#));
    }
    if !show_link() && !crate::mail::configured() {
        // no mail service yet: never pretend a link was sent
        return Ok(article(r#"<h1>Sign-in opens soon</h1><p>Member sign-in is being switched on. Please check back shortly.</p>"#));
    }
    let token: String = sqlx::query_scalar(
        "WITH t AS (SELECT replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '') AS tok)
         INSERT INTO member.signin_link (token_hash, customer_id, next_path, display_name)
         SELECT sha256(convert_to(tok, 'UTF8')), $1::uuid, $2, nullif($3, '') FROM t RETURNING (SELECT tok FROM t)")
        .bind(&id).bind(safe_next(next)).bind(name).fetch_one(&mut *conn).await?;
    let link = format!("{}/signin/{token}", public_url().trim_end_matches('/'));
    if crate::mail::configured() && !show_link() {
        let text = format!("Your sign-in link for Pedigreed Yacht Guide (valid 30 minutes, one use):\n\n{link}\n\nIf you did not ask for it, ignore this email.");
        let html = format!(r#"<p>Your sign-in link for Pedigreed Yacht Guide (valid 30 minutes, one use):</p><p><a href="{link}">Sign in</a></p><p>If you did not ask for it, ignore this email.</p>"#);
        if let Err(e) = crate::mail::send(email, "Your sign-in link", &text, &html).await {
            eprintln!("sign-in email to a member failed: {e}");
            return Ok(article(r#"<h1>We could not send the email</h1><p>Something went wrong sending your sign-in link. Please try again in a few minutes.</p>"#));
        }
        return Ok(article(r#"<h1>Check your email</h1><p>We sent you a one-time sign-in link. It works once, for 30 minutes. If it does not arrive, look in your spam folder.</p>"#));
    }
    println!("STAGING sign-in link for {email}: {link}");
    Ok(article(&format!(r#"<h1>Check your email</h1><p>STAGING: no email is sent yet. Your one-time sign-in link (valid 30 minutes):</p>
<p><a class="btn" href="/signin/{token}">Sign in</a></p>"#)))
}

/// Step 2: the link. Returns (session token, where to go) when it is valid
pub async fn signin_use(conn: &mut PgConnection, token: &str) -> Result<Option<(String, String)>> {
    if token.len() != 64 || !token.bytes().all(|b| b.is_ascii_hexdigit()) { return Ok(None); }
    let row = sqlx::query("UPDATE member.signin_link SET used_at = now()
                            WHERE token_hash = sha256(convert_to($1, 'UTF8')) AND used_at IS NULL AND expires_at > now()
                            RETURNING customer_id::text, coalesce(next_path, '/account'), display_name")
        .bind(token).fetch_optional(&mut *conn).await?;
    let Some(r) = row else { return Ok(None) };
    let (id, next, name): (String, String, Option<String>) = (r.get(0), r.get(1), r.get(2));
    // the requested display name is applied only now, once the email is proved; a name already set is kept
    sqlx::query("UPDATE member.customer SET email_verified = true, has_account = true,
                        display_name = coalesce(display_name, $2) WHERE customer_id = $1::uuid")
        .bind(&id).bind(name).execute(&mut *conn).await?;
    let session: String = sqlx::query_scalar(
        "WITH t AS (SELECT replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '') AS tok)
         INSERT INTO member.web_session (session_hash, customer_id) SELECT sha256(convert_to(tok, 'UTF8')), $1::uuid FROM t
         RETURNING (SELECT tok FROM t)").bind(&id).fetch_one(&mut *conn).await?;
    Ok(Some((session, next)))
}

pub async fn signout(conn: &mut PgConnection, headers: &HeaderMap) -> Result<()> {
    if let Some(t) = cookie_token(headers) {
        sqlx::query("UPDATE member.web_session SET revoked_at = now() WHERE session_hash = sha256(convert_to($1, 'UTF8')) AND revoked_at IS NULL")
            .bind(&t).execute(&mut *conn).await?;
    }
    Ok(())
}

/// Set-Cookie values for a new session, and for signing out
pub fn session_cookie(token: &str) -> String {
    let secure = if public_url().starts_with("https://") { "; Secure" } else { "" };
    format!("{COOKIE}={token}; Path=/; HttpOnly; SameSite=Lax; Max-Age=2592000{secure}")
}
pub fn clear_cookie() -> String { format!("{COOKIE}=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0") }

const KINDS: &[(&str, &str)] = &[("event", "Regatta or event"), ("story", "Story or cruise"), ("yard_tip", "Yard or service tip")];
fn kind_label(k: &str) -> &'static str { KINDS.iter().find(|(a, _)| *a == k).map(|(_, b)| *b).unwrap_or("Post") }

fn status_label(s: &str) -> &'static str {
    match s { "pending" => "waiting for review", "approved" => "published", "rejected" => "not published", _ => "withdrawn" }
}

pub async fn account(conn: &mut PgConnection, m: &Member, msg: &str) -> Result<String> {
    let mut h = format!(r#"<p class="kicker">Members</p><h1>Your account</h1>{msg}
<p>Signed in as <b>{}</b>. Your posts appear as <b>{}</b>; your email is never shown.</p>
<form method="post" action="/account/name" class="buy"><input name="display_name" value="{}" maxlength="40" required>
<button>Change display name</button></form><h2>Your posts</h2>"#,
        esc(&m.email), esc(m.display_name.as_deref().unwrap_or("(no display name yet)")), esc(m.display_name.as_deref().unwrap_or("")));
    let rows = sqlx::query("SELECT p.kind, p.title, p.status, to_char(p.created_at, 'Mon DD, YYYY'), d.label, p.design_id::text, p.decision_note
                              FROM member.journal_post p JOIN core.entity d ON d.entity_id = p.design_id
                             WHERE p.customer_id = $1::uuid ORDER BY p.created_at DESC LIMIT 100")
        .bind(&m.id).fetch_all(&mut *conn).await?;
    if rows.is_empty() {
        h += r#"<p class="muted">None yet. Open any class from <a href="/#classes">the classes</a> and use "Share with this class".</p>"#;
    } else {
        h += "<table><tr><th>Class</th><th>Kind</th><th>Title</th><th>Sent</th><th>Status</th></tr>";
        for r in rows {
            let (kind, title, status, when, class, cid, note): (String, String, String, String, String, String, Option<String>) =
                (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4), r.get(5), r.get(6));
            h += &format!(r#"<tr><td><a href="/class/{cid}">{}</a></td><td>{}</td><td>{}</td><td>{when}</td><td>{}{}</td></tr>"#,
                esc(&class), kind_label(&kind), esc(&title), status_label(&status),
                note.map(|n| format!("<br><small class=\"muted\">{}</small>", esc(&n))).unwrap_or_default());
        }
        h += "</table>";
    }
    h += &crate::myboat::account_section(conn, m).await?;
    h += &crate::watch::account_list(conn, &m.id).await?;
    h += r#"<p><a href="/signout">Sign out</a></p>"#;
    Ok(article(&h))
}

pub async fn set_name(conn: &mut PgConnection, m: &Member, name: &str) -> Result<Option<&'static str>> {
    let name = name.trim();
    if name.chars().count() < 2 || name.chars().count() > 40 || name.contains(['<', '>', '@']) {
        return Ok(Some("A display name is 2 to 40 characters, without < > or @."));
    }
    sqlx::query("UPDATE member.customer SET display_name = $2 WHERE customer_id = $1::uuid").bind(&m.id).bind(name).execute(&mut *conn).await?;
    Ok(None)
}

async fn class_name(conn: &mut PgConnection, design: &str) -> Result<Option<String>> {
    Ok(sqlx::query_scalar("SELECT label FROM core.entity WHERE entity_id::text = $1 AND entity_type = 'design' AND merged_into IS NULL")
        .bind(design).fetch_optional(&mut *conn).await?)
}

#[derive(serde::Deserialize, Default)]
pub struct PostForm {
    pub kind: String, pub title: String, pub body: String,
    #[serde(default)] pub event_date: String, #[serde(default)] pub place: String, #[serde(default)] pub results: String,
    #[serde(default)] pub yard_name: String, #[serde(default)] pub yard_place: String, #[serde(default)] pub work: String,
    #[serde(default)] pub cost_low: String, #[serde(default)] pub cost_high: String, #[serde(default)] pub work_date: String,
}

/// The share form for one kind of post
pub async fn share_form(conn: &mut PgConnection, design: &str, kind: &str, f: &PostForm, msg: &str) -> Result<Option<String>> {
    let Some(class) = class_name(conn, design).await? else { return Ok(None) };
    let kind = if KINDS.iter().any(|(k, _)| *k == kind) { kind } else { "story" };
    let tabs: String = KINDS.iter().map(|(k, l)| if *k == kind { format!("<b>{l}</b>") }
        else { format!(r#"<a href="/class/{design}/share?kind={k}">{l}</a>"#) }).collect::<Vec<_>>().join(" · ");
    let v = |s: &str| esc(s);
    let extra = match kind {
        "event" => format!(r#"<p><label>Date <input type="date" name="event_date" value="{}" required></label>
<label>Where <input name="place" value="{}" maxlength="120" required placeholder="e.g. Newport, RI"></label></p>
<p><label>Results (optional)<br><textarea name="results" rows="3" maxlength="1000">{}</textarea></label></p>"#, v(&f.event_date), v(&f.place), v(&f.results)),
        "yard_tip" => format!(r#"<p class="muted">Facts only: who did the work, what it was, when, and roughly what it cost. Every tip is checked before it appears.</p>
<p><label>Yard or business <input name="yard_name" value="{}" maxlength="120" required></label>
<label>Where <input name="yard_place" value="{}" maxlength="120" placeholder="town, state"></label></p>
<p><label>Work done <input name="work" value="{}" maxlength="200" required placeholder="e.g. bottom paint and zincs; engine oil change"></label></p>
<p><label>Cost from $ <input name="cost_low" type="number" min="0" step="1" value="{}"></label>
<label>to $ <input name="cost_high" type="number" min="0" step="1" value="{}"></label>
<label>When <input type="date" name="work_date" value="{}"></label></p>"#,
            v(&f.yard_name), v(&f.yard_place), v(&f.work), v(&f.cost_low), v(&f.cost_high), v(&f.work_date)),
        _ => String::new(),
    };
    Ok(Some(article(&format!(r#"<p class="kicker">Class journal</p><h1>Share with the {} class</h1>{msg}<p>{tabs}</p>
<form method="post" action="/class/{design}/share" class="buy"><input type="hidden" name="kind" value="{kind}">
<p><label>Title<br><input name="title" value="{}" maxlength="120" required style="width:100%"></label></p>{extra}
<p><label>{}<br><textarea name="body" rows="8" maxlength="5000" required style="width:100%">{}</textarea></label></p>
<p class="muted">Posts appear under your display name after review. Please don't name other people's boats' owners.</p>
<p><button class="ok">Send for review</button> <a href="/class/{design}">Cancel</a></p></form>"#,
        esc(&class), v(&f.title), if kind == "yard_tip" { "Details: how it went, would you go back?" } else { "Your post" }, v(&f.body)))))
}

/// Save a post for review; Err(message) for the member when something needs fixing
pub async fn share_save(conn: &mut PgConnection, m: &Member, design: &str, f: &PostForm) -> Result<std::result::Result<(), String>> {
    if class_name(conn, design).await?.is_none() { return Ok(Err("That class was not found.".into())); }
    if m.display_name.is_none() { return Ok(Err("Choose a display name on your account page first.".into())); }
    let n = |s: &str| s.trim().chars().count();
    if !KINDS.iter().any(|(k, _)| *k == f.kind) { return Ok(Err("Pick what you are sharing.".into())); }
    if n(&f.title) < 3 || n(&f.title) > 120 { return Ok(Err("A title is 3 to 120 characters.".into())); }
    if n(&f.body) < 10 || n(&f.body) > 5000 { return Ok(Err("Please write at least a sentence (up to 5,000 characters).".into())); }
    if f.kind == "event" && (f.event_date.trim().is_empty() || f.place.trim().is_empty()) { return Ok(Err("An event needs a date and a place.".into())); }
    if f.kind == "yard_tip" && (f.yard_name.trim().is_empty() || f.work.trim().is_empty()) { return Ok(Err("A yard tip needs the yard and the work done.".into())); }
    let today: i64 = sqlx::query_scalar("SELECT count(*) FROM member.journal_post WHERE customer_id = $1::uuid AND created_at > now() - interval '1 day'")
        .bind(&m.id).fetch_one(&mut *conn).await?;
    if today >= 10 { return Ok(Err("That's ten posts today: please wait until tomorrow for more.".into())); }
    let r = sqlx::query(
        "INSERT INTO member.journal_post (design_id, customer_id, kind, title, body, event_date, place, results,
                                          yard_name, yard_place, work, cost_low, cost_high, work_date)
         VALUES ($1::uuid, $2::uuid, $3, btrim($4), btrim($5), nullif($6, '')::date, nullif(btrim($7), ''), nullif(btrim($8), ''),
                 nullif(btrim($9), ''), nullif(btrim($10), ''), nullif(btrim($11), ''), nullif($12, '')::numeric, nullif($13, '')::numeric,
                 nullif($14, '')::date)")
        .bind(design).bind(&m.id).bind(&f.kind).bind(&f.title).bind(&f.body).bind(f.event_date.trim()).bind(&f.place).bind(&f.results)
        .bind(&f.yard_name).bind(&f.yard_place).bind(&f.work).bind(f.cost_low.trim()).bind(f.cost_high.trim()).bind(f.work_date.trim())
        .execute(&mut *conn).await;
    match r {
        Ok(_) => Ok(Ok(())),
        Err(sqlx::Error::Database(e)) => {
            eprintln!("journal post refused: {e}");
            Ok(Err("Something in the form isn't accepted: check the dates, that costs are whole dollars (from ≤ to), and that no card numbers are included.".into()))
        }
        Err(e) => Err(e.into()),
    }
}

fn money(v: Option<f64>) -> String { v.map(|x| format!("${}", (x as i64).to_string().as_bytes().rchunks(3).rev()
    .map(|c| std::str::from_utf8(c).unwrap()).collect::<Vec<_>>().join(","))).unwrap_or_default() }

/// Approved posts of a class, newest first, as cards
async fn cards(conn: &mut PgConnection, design: &str, limit: i64) -> Result<(String, i64)> {
    let rows = sqlx::query(
        "SELECT p.kind, p.title, p.body, coalesce(c.display_name, 'A member'), to_char(p.created_at, 'Mon DD, YYYY'),
                to_char(p.event_date, 'Mon DD, YYYY'), p.place, p.results, p.yard_name, p.yard_place, p.work,
                p.cost_low::float8, p.cost_high::float8, to_char(p.work_date, 'Mon YYYY'), count(*) OVER ()
           FROM member.journal_post p JOIN member.customer c USING (customer_id)
          WHERE p.design_id::text = $1 AND p.status = 'approved' ORDER BY p.created_at DESC LIMIT $2")
        .bind(design).bind(limit).fetch_all(&mut *conn).await?;
    let total = rows.first().map(|r| r.get::<i64, _>(14)).unwrap_or(0);
    let mut h = String::new();
    for r in rows {
        let (kind, title, body, who, when): (String, String, String, String, String) = (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4));
        let mut facts = Vec::new();
        if let Some(d) = r.get::<Option<String>, _>(5) { facts.push(format!("<b>{}</b>", esc(&d))); }
        if let Some(p) = r.get::<Option<String>, _>(6) { facts.push(esc(&p)); }
        if let Some(y) = r.get::<Option<String>, _>(8) { facts.push(format!("<b>{}</b>", esc(&y))); }
        if let Some(p) = r.get::<Option<String>, _>(9) { facts.push(esc(&p)); }
        if let Some(w) = r.get::<Option<String>, _>(10) { facts.push(esc(&w)); }
        let (lo, hi): (Option<f64>, Option<f64>) = (r.get(11), r.get(12));
        match (lo, hi) { (Some(a), Some(b)) if a != b => facts.push(format!("{}–{}", money(Some(a)), money(Some(b)))),
                         (Some(a), _) | (None, Some(a)) => facts.push(money(Some(a))), _ => {} }
        if let Some(d) = r.get::<Option<String>, _>(13) { facts.push(esc(&d)); }
        let results = r.get::<Option<String>, _>(7).map(|x| format!("<p><i>Results:</i> {}</p>", esc(&x).replace('\n', "<br>"))).unwrap_or_default();
        h += &format!(r#"<div class="jpost"><p class="kicker">{}</p><h3>{}</h3>{}<p>{}</p>{results}<p class="muted">{} · {when}</p></div>"#,
            kind_label(&kind), esc(&title),
            if facts.is_empty() { String::new() } else { format!(r#"<p class="jfacts">{}</p>"#, facts.join(" · ")) },
            esc(&body).replace('\n', "<br>"), esc(&who));
    }
    Ok((h, total))
}

const CSS: &str = r#"<style>.jpost{background:var(--panel);border:1px solid var(--line);border-left:3px solid var(--brass);border-radius:4px;padding:10px 16px;margin:10px 0}
.jpost h3{margin:2px 0 6px;font-family:var(--serif)} .jfacts{color:var(--accent)} .journal .share a{margin-right:14px}</style>"#;

/// The journal section at the foot of a Class Profile
pub async fn class_section(conn: &mut PgConnection, design: &str, member: Option<&Member>) -> Result<String> {
    let (cards, total) = cards(conn, design, 50).await?;
    let share = match member {
        Some(_) => KINDS.iter().map(|(k, l)| format!(r#"<a class="btn" href="/class/{design}/share?kind={k}">{l}</a>"#)).collect::<String>()
            + &format!(r#"<a class="btn" href="/class/{design}/photo">Add a photo</a>"#),
        None => format!(r#"<a class="btn" href="/signin?next=/class/{design}">Sign in to share</a>"#),
    };
    Ok(format!(r#"{CSS}<section class="journal report" id="journal"><h2>Class journal</h2>
<p class="muted">Regattas, stories and cruises, and yard tips from owners and sailors of this class. Posts are reviewed before they appear.</p>
<p class="share">{share}</p>{}</section>"#,
        if total == 0 { r#"<p class="muted">Nothing shared yet: be the first.</p>"#.to_string() } else { cards }))
}

/// The latest three journal posts of a boat's class, under its dossier (the class is the first class link on the page)
pub async fn boat_teaser(conn: &mut PgConnection, page: &str) -> Result<String> {
    let Some(i) = page.find(r#"href="/class/"#) else { return Ok(String::new()) };
    let design: String = page[i + 13..].chars().take_while(|c| c.is_ascii_hexdigit() || *c == '-').collect();
    if design.len() != 36 { return Ok(String::new()); }
    let (cards, total) = cards(conn, &design, 3).await?;
    if total == 0 { return Ok(String::new()); }
    Ok(format!(r#"{CSS}<section class="journal report"><h2>From the class journal</h2>{cards}
<p><a href="/class/{design}#journal">All {total} posts for this class →</a></p></section>"#))
}

// ---------- curator console: the review queue ----------

pub async fn queue(conn: &mut PgConnection) -> Result<String> {
    let rows = sqlx::query(
        "SELECT p.post_id, p.kind, p.title, p.body, coalesce(c.display_name, '?'), c.email::text, d.label, to_char(p.created_at, 'Mon DD HH24:MI'),
                concat_ws(' · ', to_char(p.event_date, 'YYYY-MM-DD'), p.place, p.results, p.yard_name, p.yard_place, p.work,
                          CASE WHEN p.cost_low IS NOT NULL OR p.cost_high IS NOT NULL THEN '$' || coalesce(p.cost_low::text, '?') || '–' || coalesce(p.cost_high::text, '?') END,
                          to_char(p.work_date, 'YYYY-MM'))
           FROM member.journal_post p JOIN member.customer c USING (customer_id) JOIN core.entity d ON d.entity_id = p.design_id
          WHERE p.status = 'pending' ORDER BY p.created_at").fetch_all(&mut *conn).await?;
    let mut h = format!("<h2>Class journal: {} post(s) waiting</h2><p class=\"muted\">Approve what is factual and fair; reject anything naming owners, \
        attacking a business without facts, or off topic. The reason you give on a rejection is shown to the poster.</p>", rows.len());
    for r in rows {
        let (id, kind, title, body, who, email, class, when, facts): (i64, String, String, String, String, String, String, String, String) =
            (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4), r.get(5), r.get(6), r.get(7), r.get(8));
        h += &format!(r##"<div class="jpost" id="jp{id}"><p class="kicker">{} · {} · {when}</p><h3>{}</h3><p class="jfacts">{}</p><p>{}</p>
<p class="muted">by {} ({})</p>
<form hx-post="/journal/{id}/approve" hx-target="#detail" style="display:inline"><button class="ok">Approve</button></form>
<form hx-post="/journal/{id}/reject" hx-target="#detail" style="display:inline"><input name="note" placeholder="reason (shown to the poster)">
<button class="no">Reject</button></form></div>"##,
            esc(&class), kind_label(&kind), esc(&title), esc(&facts), esc(&body).replace('\n', "<br>"), esc(&who), esc(&email));
    }
    Ok(format!("{CSS}{h}"))
}

pub async fn decide(conn: &mut PgConnection, id: i64, decision: &str, note: &str, by: &str) -> Result<()> {
    let status = match decision { "approve" => "approved", "reject" => "rejected", _ => anyhow::bail!("unknown decision {decision}") };
    sqlx::query("UPDATE member.journal_post SET status = $2, decided_by = $3, decided_at = now(), decision_note = nullif(btrim($4), '')
                  WHERE post_id = $1 AND status = 'pending'")
        .bind(id).bind(status).bind(by).bind(note).execute(&mut *conn).await?;
    Ok(())
}
