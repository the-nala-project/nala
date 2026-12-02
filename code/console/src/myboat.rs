//! "This is my boat" and her MMSI (migration 49; AIS step 1, BACKLOG "Where is she?").
//!
//! Public site, signed-in members:
//!   /dossier/<hull>/mine   say the boat is yours (member.owned_boat, 'owner_says') and give her MMSI if you know it
//!   /account               lists your boats with their MMSI
//! The MMSI is PUBLIC (BJ Dec 1 2026: every AIS set broadcasts it with her name, call sign and position): the boat's page shows it.
//! The OWNER is private: who entered it is never shown (show_as_owner stays false). Migration 49's comment predates this.

use anyhow::Result;
use sqlx::{PgConnection, Row};

use crate::esc;
use crate::journal::{article, Member};

#[derive(serde::Deserialize, Default)]
pub struct MineForm {
    #[serde(default)] pub mmsi: String,
    #[serde(default)] pub confirm: String,
    #[serde(default)] pub remove: String,
}

/// The cleaned MMSI ("" = none given), or why it is not one
pub fn clean_mmsi(raw: &str) -> Result<String, &'static str> {
    let d: String = raw.chars().filter(|c| !c.is_whitespace() && *c != '-').collect();
    if d.is_empty() { return Ok(d); }
    if d.len() != 9 || !d.bytes().all(|b| b.is_ascii_digit()) {
        return Err("An MMSI is 9 digits. It is on your VHF radio's DSC setup screen, your AIS unit, or your FCC / BoatUS / Sea Tow MMSI paperwork.");
    }
    if !(b'2'..=b'7').contains(&d.as_bytes()[0]) {
        return Err("That number is not a boat's own MMSI (a boat's starts with 2 to 7; US boats with 338 or 366 to 369). \
                    Numbers starting 0, 1, 8 or 9 belong to groups, coast stations, aircraft, handhelds or rescue beacons.");
    }
    Ok(d)
}

async fn hull_label(conn: &mut PgConnection, hull: &str) -> Result<Option<String>> {
    Ok(sqlx::query_scalar("SELECT label FROM core.entity WHERE entity_id::text = $1 AND entity_type = 'hull' AND merged_into IS NULL")
        .bind(hull).fetch_optional(&mut *conn).await?)
}

/// The form; None when there is no such boat
pub async fn form(conn: &mut PgConnection, hull: &str, m: &Member, f: Option<&MineForm>, msg: &str) -> Result<Option<String>> {
    let Some(name) = hull_label(conn, hull).await? else { return Ok(None) };
    let mine: Option<Option<String>> = sqlx::query_scalar(
        "SELECT mmsi FROM member.owned_boat WHERE customer_id = $1::uuid AND hull_id::text = $2 AND ended_at IS NULL")
        .bind(&m.id).bind(hull).fetch_optional(&mut *conn).await?;
    let mmsi = f.map(|f| f.mmsi.clone()).or_else(|| mine.clone().flatten()).unwrap_or_default();
    let name = esc(&name);
    let mut h = format!(r#"<p class="kicker">Members</p><h1>{name} is my boat</h1>{msg}"#);
    h += if mine.is_some() {
        r#"<p>You have told us this is your boat. Only you see that here; your name is never shown on her pages.</p>"#
    } else {
        r#"<p>Tell us she is yours. Nothing changes on her public pages and your name is never shown on them.</p>"#
    };
    h += &format!(r#"<form method="post" action="/dossier/{hull}/mine" class="buy">
<p><b>Add her MMSI and her full Hull Dossier is yours, free</b> <small class="muted">(one boat per member)</small>.</p>
<p><label>MMSI (optional) <input name="mmsi" value="{}" inputmode="numeric" maxlength="11" placeholder="9 digits, e.g. 3381xxxxx"></label></p>
<p class="muted">Her MMSI is the 9-digit radio identity her VHF (DSC) and AIS broadcast. Like on any AIS site, it is shown on
her page; we use it to link her AIS track and history. Your name and email are never shown.</p>
{}
<button>Save</button></form>"#,
        esc(&mmsi),
        if mine.is_some() { String::new() } else {
            r#"<p><label><input type="checkbox" name="confirm" value="1" required> I own this boat (or share in owning her)</label></p>"#.into() });
    if mine.is_some() {
        h += &format!(r#"<form method="post" action="/dossier/{hull}/mine"><input type="hidden" name="remove" value="1">
<button class="link">She is not my boat any more</button></form>"#);
    }
    h += &format!(r#"<p><a href="/dossier/{hull}">← Back to {name}</a> · <a href="/account">Your account</a></p>"#);
    Ok(Some(article(&h)))
}

/// Save or remove; Some(message) when the form has to be shown again
pub async fn save(conn: &mut PgConnection, hull: &str, m: &Member, f: &MineForm) -> Result<Option<String>> {
    if hull_label(conn, hull).await?.is_none() { return Ok(Some("No such boat.".into())); }
    if f.remove == "1" {
        sqlx::query("UPDATE member.owned_boat SET ended_at = now(), mmsi = NULL, mmsi_set_at = NULL
                      WHERE customer_id = $1::uuid AND hull_id::text = $2 AND ended_at IS NULL")
            .bind(&m.id).bind(hull).execute(&mut *conn).await?;
        return Ok(None);
    }
    let mmsi = match clean_mmsi(&f.mmsi) { Ok(d) => d, Err(e) => return Ok(Some(e.into())) };
    let mine: bool = sqlx::query_scalar(
        "SELECT EXISTS (SELECT 1 FROM member.owned_boat WHERE customer_id = $1::uuid AND hull_id::text = $2 AND ended_at IS NULL)")
        .bind(&m.id).bind(hull).fetch_one(&mut *conn).await?;
    if !mine && f.confirm != "1" { return Ok(Some("Tick \"I own this boat\" first.".into())); }
    sqlx::query("INSERT INTO member.owned_boat (customer_id, hull_id, mmsi, mmsi_set_at)
                 SELECT $1::uuid, entity_id, NULLIF($3, ''), CASE WHEN $3 <> '' THEN now() END FROM core.entity WHERE entity_id::text = $2
                 ON CONFLICT (customer_id, hull_id) DO UPDATE
                    SET ended_at = NULL, mmsi = EXCLUDED.mmsi,
                        mmsi_set_at = CASE WHEN member.owned_boat.mmsi IS DISTINCT FROM EXCLUDED.mmsi THEN EXCLUDED.mmsi_set_at
                                           ELSE member.owned_boat.mmsi_set_at END")
        .bind(&m.id).bind(hull).bind(&mmsi).execute(&mut *conn).await?;
    if !mmsi.is_empty() { reward(conn, hull, m, &mmsi).await?; }
    Ok(None)
}

/// An owner who adds her MMSI gets her full Hull Dossier free (BJ Dec 2 2026): one free dossier per member, and only for an
/// MMSI not already on file for another boat (so the offer cannot be used to open any boat's dossier)
async fn reward(conn: &mut PgConnection, hull: &str, m: &Member, mmsi: &str) -> Result<()> {
    let elsewhere: bool = sqlx::query_scalar(
        "SELECT EXISTS (SELECT 1 FROM member.owned_boat WHERE mmsi = $1 AND hull_id::text <> $2 AND ended_at IS NULL)
             OR EXISTS (SELECT 1 FROM core.claim WHERE attribute = 'mmsi' AND value_text = $1 AND entity_id::text <> $2
                          AND status = 'accepted' AND recorded_to IS NULL)")
        .bind(mmsi).bind(hull).fetch_one(&mut *conn).await?;
    if elsewhere { return Ok(()); }
    sqlx::query("INSERT INTO member.entitlement (customer_id, kind, source, hull_id)
                 SELECT $1::uuid, 'dossier_unlocked', 'reward', entity_id FROM core.entity WHERE entity_id::text = $2
                   AND NOT EXISTS (SELECT 1 FROM member.entitlement WHERE customer_id = $1::uuid AND kind = 'dossier_unlocked' AND source = 'reward')")
        .bind(&m.id).bind(hull).execute(&mut *conn).await?;
    Ok(())
}

/// "Your boats" on the account page
pub async fn account_section(conn: &mut PgConnection, m: &Member) -> Result<String> {
    let rows = sqlx::query("SELECT o.hull_id::text, e.label, o.mmsi FROM member.owned_boat o JOIN core.entity e ON e.entity_id = o.hull_id
                             WHERE o.customer_id = $1::uuid AND o.ended_at IS NULL ORDER BY o.added_at")
        .bind(&m.id).fetch_all(&mut *conn).await?;
    let mut h = String::from("<h2>Your boats</h2>");
    if rows.is_empty() {
        h += r#"<p class="muted">None yet. Open your boat's page and use "Is this your boat?".</p>"#;
        return Ok(h);
    }
    h += r#"<table><tr><th>Boat</th><th>MMSI</th><th></th></tr>"#;
    for r in rows {
        let (id, label, mmsi): (String, String, Option<String>) = (r.get(0), r.get(1), r.get(2));
        h += &format!(r#"<tr><td><a href="/dossier/{id}">{}</a></td><td>{}</td><td><a href="/dossier/{id}/mine">Edit</a></td></tr>"#,
            esc(&label), mmsi.map(|s| esc(&s)).unwrap_or_else(|| "<span class=\"muted\">not given</span>".into()));
    }
    h += "</table>";
    Ok(h)
}

/// Under a boat's dossier: her MMSI (public, from her owner; the owner is not named) and the owner invitation
pub async fn dossier_section(conn: &mut PgConnection, hull: &str) -> Result<String> {
    if hull.len() != 36 || !hull.bytes().all(|b| b.is_ascii_hexdigit() || b == b'-') { return Ok(String::new()); }
    let mmsi: Vec<String> = sqlx::query_scalar("SELECT mmsi FROM member.owned_boat WHERE hull_id::text = $1 AND ended_at IS NULL AND mmsi IS NOT NULL
                                                UNION SELECT value_text FROM core.claim WHERE entity_id::text = $1 AND attribute = 'mmsi'
                                                   AND status = 'accepted' AND recorded_to IS NULL ORDER BY 1")
        .bind(hull).fetch_all(&mut *conn).await?;
    let shown = if mmsi.is_empty() { String::new() } else {
        format!(r#"<p><b>MMSI</b> {} <small class="muted">(her AIS radio identity)</small></p>"#,
            mmsi.iter().map(|s| esc(s)).collect::<Vec<_>>().join(", "))
    };
    Ok(format!(r#"<section class="report">{shown}<p class="muted">Is this your boat? <a href="/dossier/{hull}/mine">Add her MMSI</a>
and her full Hull Dossier is yours, free.</p></section>"#))
}

#[cfg(test)]
mod tests {
    use super::clean_mmsi;
    #[test]
    fn mmsi() {
        assert_eq!(clean_mmsi(" 338 123-456 ").unwrap(), "338123456");
        assert_eq!(clean_mmsi("").unwrap(), "");
        assert!(clean_mmsi("33812345").is_err());
        assert!(clean_mmsi("038123456").is_err());
        assert!(clean_mmsi("970123456").is_err());
        assert!(clean_mmsi("36612345x").is_err());
    }
}
