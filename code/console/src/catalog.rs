//! "Design catalog" page (Claude's file; decision 57). Each row is a size cluster from the registries
//! (builder + registered length). BJ types the model name and marks it Sail, Power or Skip.
//! Sail: the name becomes a design (or joins the design of that name) built by that builder; the fleet registers
//! then use the cluster's size. Every decision is logged by the database (entity/relationship triggers).

use anyhow::{Result, bail};
use sqlx::{PgConnection, Row};

pub fn row_html(r: &sqlx::postgres::PgRow, esc: fn(&str) -> String) -> String {
    let id: i64 = r.get("cluster_id");
    let status: String = r.get("status");
    let builder: String = r.get("builder");
    let ft: i32 = r.get("length_ft");
    let existing: Option<String> = r.get("existing_designs");
    let chosen: Option<String> = r.get("model_name");
    let later = r.get::<Option<i32>, _>("year_min").unwrap_or(0) > 0;   // the newer half of a year split
    let name: String = chosen.clone().unwrap_or_else(|| if later { suggest_newer(&builder, ft) } else { suggest(&builder, ft, existing.as_deref()) });
    let years = format!("{}–{}", r.get::<Option<i32>, _>("year_from").unwrap_or(0), r.get::<Option<i32>, _>("year_to").unwrap_or(0));
    let beam = r.get::<Option<f64>, _>("beam").map(|b| crate::checks::ft_in(b, false)).unwrap_or_default();
    let length = r.get::<Option<f64>, _>("len").map(|l| crate::checks::ft_in(l, false)).unwrap_or_default();
    // BJ: the broker's listed length overall next to the Coast Guard's registered length (they differ for overhang classics:
    // a Bermuda 40 registers at about 33 ft); when they are far apart the class is probably named after the wrong length
    let broker = match (r.get::<Option<f64>, _>("broker_loa"), r.get::<i64, _>("broker_n")) {
        (Some(l), n) if n > 0 => {
            let far = (l - ft as f64).abs() >= 3.0;
            format!(r#"<small{}>brokers: LOA {} ({n} listing{})</small>"#, if far { r#" class="err""# } else { "" },
                crate::checks::ft_in(l, false), if n == 1 { "" } else { "s" })
        }
        _ => String::new(),
    };
    let note = if broker.contains("class=\"err\"") { crate::report::length_note() } else { "" };
    let hint = existing.map(|e| format!(r#"<small>on file: {}</small>"#, esc(&e))).unwrap_or_default()
        + if later && chosen.is_none() { r#"<small> newer model of this size: usually a 3- or 4-digit number (Sabre 36 → 362, Tartan 37 → 3700, Bristol 35 → 35.5): check the name</small>"# } else { "" };
    let examples = r.get::<Option<String>, _>("examples").map(|e| format!("<small>{}</small>", esc(&e))).unwrap_or_default();
    let act = if status == "new" {
        format!(
            r##"<input name="name" value="{}" placeholder="{} {ft}" size="18"{}>
            <button class="ok" hx-post="/catalog/{id}/sail" hx-include="closest tr" hx-target="closest tr" hx-swap="outerHTML">Sail</button>
            <button hx-post="/catalog/{id}/power" hx-include="closest tr" hx-target="closest tr" hx-swap="outerHTML">Power</button>
            <button hx-post="/catalog/{id}/skip" hx-include="closest tr" hx-target="closest tr" hx-swap="outerHTML">Skip</button>"##,
            esc(&name), esc(&builder),
            if chosen.is_none() { r#" title="suggested: check it, then press Sail or Power" class="suggested""# } else { "" })
    } else {
        format!(
            r##"<b>{}</b> {} <button hx-post="/catalog/{id}/new" hx-target="closest tr" hx-swap="outerHTML">Undo</button>"##,
            status.to_uppercase(), esc(&r.get::<Option<String>, _>("model_name").unwrap_or_default()))
    };
    let (ymin, ymax): (i32, i32) = (r.get("year_min"), r.get("year_max"));
    let era = match (ymin, ymax) {
        (0, 9999) => String::new(),
        (0, hi) => format!(", built before {}", hi + 1),
        (lo, 9999) => format!(", built {lo} on"),
        (lo, hi) => format!(", built {lo}–{hi}"),
    };
    // Split one group into two by build year (e.g. Hinckley 36 ft: sail before 1990, Picnic Boats after)
    let split = format!(
        r##"<br><small><input name="year" size="5" placeholder="year"> <button hx-post="/catalog/{id}/split" hx-include="closest td" hx-target="#detail"
            hx-confirm="Split this group at that year? Each half is named and decided on its own.">Split at year</button></small>"##);
    let cls = if status == "new" { "" } else { r#" class="done""# };
    format!(
        r#"<tr{cls}><td class="pickcol"><input type="checkbox" class="pick" value="{id}"></td><td><b>{}</b><small>{ft} ft class{era}</small></td><td>{length} <small class="muted">registered</small>{broker}{note}<small>beam {beam}</small></td><td>{years}</td><td>{}</td><td>{examples}{hint}</td><td class="act">{act}{split}</td></tr>"#,
        esc(&builder), r.get::<i32, _>("boats"))
}

const ROW_SQL: &str = "SELECT cluster_id, builder, length_ft, median_len::float8 AS len, median_beam::float8 AS beam, year_from, year_to,
       boats, examples, existing_designs, status, model_name, year_min, year_max,
       (SELECT percentile_cont(.5) WITHIN GROUP (ORDER BY c.value_num)::float8 FROM core.claim c
          JOIN core.relationship r ON r.from_entity = c.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
         WHERE r.to_entity = design_cluster.design_id AND c.attribute = 'loa_ft' AND c.basis = 'broker_claimed'
           AND c.recorded_to IS NULL AND c.status <> 'rejected') AS broker_loa,
       (SELECT count(*) FROM core.claim c
          JOIN core.relationship r ON r.from_entity = c.entity_id AND r.rel_type = 'instance_of_design' AND r.recorded_to IS NULL AND r.status <> 'rejected'
         WHERE r.to_entity = design_cluster.design_id AND c.attribute = 'loa_ft' AND c.basis = 'broker_claimed'
           AND c.recorded_to IS NULL AND c.status <> 'rejected') AS broker_n
  FROM ref.design_cluster";

/// `all`: false (the default) lists only groups still to decide; true lists every group.
pub async fn page(conn: &mut PgConnection, esc: fn(&str) -> String, all: bool) -> Result<String> {
    let have: bool = sqlx::query_scalar("SELECT to_regclass('ref.design_cluster') IS NOT NULL").fetch_one(&mut *conn).await?;
    if !have {
        return Ok(r#"<h2>Model catalog</h2><p class="err">Migration 24 is not applied yet: run <code>db/apply_dev.sh run</code>.</p>"#.into());
    }
    let rows = sqlx::query(sqlx::AssertSqlSafe(format!("{ROW_SQL} ORDER BY status <> 'new', builder, length_ft, year_min")))
        .fetch_all(&mut *conn).await?;
    let open = rows.iter().filter(|r| r.get::<String, _>("status") == "new").count();
    let mut html = format!(
        r##"<h2>Model catalog</h2>
<p>Boats of one model cluster at one size. Each row is a group of registered boats by one builder at one length
(from the Coast Guard file). <b>Name the model</b> and mark it <b>Sail</b>, <b>Power</b> or <b>Skip</b>.
The same name on two rows makes one design. Sail rows feed the fleet registers (Registries tab → Update fleet register).</p>
<p class="hint"><b>Power is out</b> (BJ's rule): Picnic Boat, WhisperJet, Salon Express, Talaria, Hunt, Grand Banks, Fleming, Palm Beach. Mark their groups <b>Power</b>.</p>
<p><button hx-post="/uscg/run/catalog/-/commit" hx-target="#cat-out" hx-indicator="#cat-busy" hx-disabled-elt="this">Refresh catalog (recount after a split)</button>
<span id="cat-busy" class="htmx-indicator busy">Working…</span></p><div id="cat-out"></div>
<p class="hint">{open} of {} groups to decide. Lengths are registered lengths (close to LOA). "on file" = a design we already have at that size.</p>"##,
        rows.len());
    if rows.is_empty() {
        html += r#"<p><b>No groups yet.</b> Run <code>db/with_dev_db.sh code/target/debug/collector catalog --commit</code> (or ask Claude).</p>"#;
        html += &power_list(conn, esc).await?;
        return Ok(html);
    }
    html += r#"<div id="cat" data-scope>"#;
    html += &crate::bulk_bar("cat", &[
        ("Sail", "/catalog-bulk/sail".into(), "ok", "Mark the selected groups Sail (each with its name or suggestion)?"),
        ("Power", "/catalog-bulk/power".into(), "", ""),
        ("Skip", "/catalog-bulk/skip".into(), "", ""),
        ("Undo", "/catalog-bulk/new".into(), "", "Put the selected groups back to undecided?"),
    ], "");
    html += &crate::show_all_link("/catalog", all, open, rows.len(), "groups");
    html += "<table><tr><th></th><th>Builder</th><th>Length</th><th>Years</th><th>Boats</th><th>Examples</th><th>Your call</th></tr>";
    for r in rows.iter().filter(|r| all || r.get::<String, _>("status") == "new") {
        html += &row_html(r, esc);
    }
    html += "</table></div>";
    html += &power_list(conn, esc).await?;
    Ok(html)
}

/// Record BJ's decision on one group. Sail: find or create the design and link its builder.
pub async fn decide(tx: &mut PgConnection, id: i64, decision: &str, name: Option<String>, by: &str) -> Result<sqlx::postgres::PgRow> {
    let name = name.map(|n| n.trim().to_string()).filter(|n| !n.is_empty());
    match decision {
        "new" => {
            sqlx::query("UPDATE ref.design_cluster SET status = 'new', decided_by = NULL, decided_at = NULL WHERE cluster_id = $1")
                .bind(id).execute(&mut *tx).await?;
        }
        // power without a name: the old "not ours" flag; power WITH a name is a power design, made like a sail one (migration 43)
        "power" if name.is_none() => {
            sqlx::query("UPDATE ref.design_cluster SET status = 'power', decided_by = $2, decided_at = now() WHERE cluster_id = $1")
                .bind(id).bind(by).execute(&mut *tx).await?;
        }
        "skip" => {
            sqlx::query("UPDATE ref.design_cluster SET status = $2, model_name = coalesce($3, model_name), decided_by = $4, decided_at = now() WHERE cluster_id = $1")
                .bind(id).bind(decision).bind(&name).bind(by).execute(&mut *tx).await?;
        }
        "sail" | "power" => {
            let Some(name) = name else { bail!("type the model name first (for example 'Sabre 34')") };
            // the 35 ft rule (Morris rule + BJ's exception list), migration 28
            let ok: bool = sqlx::query_scalar(
                "SELECT ref.size_admitted(builder, $2, coalesce(median_len, length_ft)) FROM ref.design_cluster WHERE cluster_id = $1")
                .bind(id).bind(&name).fetch_one(&mut *tx).await?;
            if !ok {
                bail!("{name} is under 35 ft and its builder is not Morris, Shannon or Hinckley: not admitted. \
                       To keep it anyway, add it to the exception list (ref.admission_exception).");
            }
            let builder: String = sqlx::query_scalar("SELECT builder FROM ref.design_cluster WHERE cluster_id = $1").bind(id).fetch_one(&mut *tx).await?;
            let design: String = match sqlx::query_scalar::<_, String>(
                "SELECT entity_id::text FROM core.entity WHERE entity_type = 'design' AND merged_into IS NULL AND lower(label) = lower($1) LIMIT 1")
                .bind(&name).fetch_optional(&mut *tx).await?
            {
                Some(d) => d,
                None => sqlx::query_scalar("INSERT INTO core.entity (entity_type, label, created_by) VALUES ('design', $1, $2) RETURNING entity_id::text")
                    .bind(&name).bind(by).fetch_one(&mut *tx).await?,
            };
            // the design is built by the group's builder (curator's decision, accepted)
            sqlx::query(
                "INSERT INTO core.relationship (from_entity, to_entity, rel_type, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, note)
                 SELECT $1::uuid, p.entity_id, 'built_by', $2, 'curator', 'curator_observed', 'accepted', $2, now(),
                        'design catalog (decision 57): named from registry size group'
                   FROM core.entity p
                  WHERE p.entity_type = 'party' AND p.label = $3 AND p.merged_into IS NULL
                    AND NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = $1::uuid AND r.to_entity = p.entity_id
                                       AND r.rel_type = 'built_by' AND r.recorded_to IS NULL AND r.status <> 'rejected')
                  LIMIT 1")
                .bind(&design).bind(by).bind(&builder).execute(&mut *tx).await?;
            sqlx::query("UPDATE ref.design_cluster SET status = $5, model_name = $2, design_id = $3::uuid, decided_by = $4, decided_at = now() WHERE cluster_id = $1")
                .bind(id).bind(&name).bind(&design).bind(by).bind(decision).execute(&mut *tx).await?;
            // the design says whether it is sail or power (the fleet matches registered sailboats to sail designs only)
            sqlx::query(
                "INSERT INTO core.claim (entity_id, attribute, value, basis, asserted_by, asserted_kind, confidence, status, decided_by, decided_at, accepted_at, note)
                 SELECT $1::uuid, 'vessel_type', to_jsonb($2::text), 'curator_observed', $3, 'curator', 'curator_observed', 'accepted', $3, now(), now(),
                        'design catalog: named as a ' || $2 || ' group'
                  WHERE to_regclass('ref.power_style') IS NOT NULL
                    AND NOT EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = $1::uuid AND c.attribute = 'vessel_type' AND c.recorded_to IS NULL AND c.status <> 'rejected')")
                .bind(&design).bind(decision).bind(by).execute(&mut *tx).await?;
        }
        _ => bail!("decision must be sail, power, skip or new"),
    }
    Ok(sqlx::query(sqlx::AssertSqlSafe(format!("{ROW_SQL} WHERE cluster_id = $1"))).bind(id).fetch_one(&mut *tx).await?)
}

/// BJ's power-boat list (ref.power_exclusion): skipped in all cases. Editable here.
pub async fn power_list(conn: &mut PgConnection, esc: fn(&str) -> String) -> Result<String> {
    let have: bool = sqlx::query_scalar("SELECT to_regclass('ref.power_exclusion') IS NOT NULL").fetch_one(&mut *conn).await?;
    if !have {
        return Ok(String::new());
    }
    let rows = sqlx::query("SELECT name::text, kind, coalesce(note, '') || coalesce(' · except when: ' || except_when, ''), to_char(added_on, 'Mon DD, YYYY') FROM ref.power_exclusion ORDER BY kind, name")
        .fetch_all(&mut *conn).await?;
    let mut h = String::from(r#"<div id="power-list" data-scope><h2 style="margin-top:32px">Power list: skipped everywhere</h2>
<p class="hint">Any builder, model or listing matching a name here (whole words) is skipped by every loader: brokers, Coast Guard, Canada and this catalog.</p>
"#);
    h += &crate::bulk_bar("power-list", &[("Remove selected", "/power-bulk/remove".into(), "no", "Take the selected names off the power list?")], "");
    h += r#"<table><tr><th></th><th>Name</th><th>Kind</th><th>Note</th><th>Added</th><th></th></tr>"#;
    for r in &rows {
        let name: String = r.get(0);
        h += &format!(
            r##"<tr><td class="pickcol"><input type="checkbox" class="pick" value="{}"></td><td><b>{}</b></td><td>{}</td><td>{}</td><td>{}</td><td><button class="no" hx-post="/power/remove" hx-vals='{{"name": "{}"}}' hx-target="#power-list" hx-swap="outerHTML" hx-confirm="Take {} off the power list?">Remove</button></td></tr>"##,
            esc(&name), esc(&name), esc(&r.get::<String, _>(1)), esc(&r.get::<String, _>(2)), esc(&r.get::<String, _>(3)),
            esc(&name).replace('\'', "&#39;"), esc(&name));
    }
    h += r##"<tr><td></td><td><input name="name" placeholder="e.g. Back Cove" size="16"></td>
<td><select name="kind"><option value="brand">brand</option><option value="model">model</option></select></td>
<td><input name="note" placeholder="why (optional)" size="24"></td><td></td>
<td><button class="ok" hx-post="/power/add" hx-include="closest tr" hx-target="#power-list" hx-swap="outerHTML">Add</button></td></tr></table></div>"##;
    Ok(h)
}

pub async fn power_add(tx: &mut PgConnection, name: &str, kind: &str, note: Option<String>) -> Result<()> {
    let name = name.trim();
    if name.len() < 3 {
        bail!("type a name of at least 3 letters");
    }
    if !matches!(kind, "brand" | "model") {
        bail!("kind must be brand or model");
    }
    sqlx::query("INSERT INTO ref.power_exclusion (name, kind, note) VALUES ($1, $2, $3)
                 ON CONFLICT (name) DO UPDATE SET kind = EXCLUDED.kind, note = coalesce(EXCLUDED.note, ref.power_exclusion.note)")
        .bind(name).bind(kind).bind(note.filter(|n| !n.trim().is_empty())).execute(&mut *tx).await?;
    Ok(())
}

pub async fn power_remove(tx: &mut PgConnection, name: &str) -> Result<()> {
    sqlx::query("DELETE FROM ref.power_exclusion WHERE name = $1").bind(name).execute(&mut *tx).await?;
    Ok(())
}

/// A starting name for BJ: the design already on file at this size (the base one when several versions fit),
/// else "<builder> <length>" (e.g. "Sabre 34"). BJ checks it and presses Sail or Power.
/// The newer half of a year-split group (BJ Nov 30): builders like Sabre, Tartan and Bristol give the newer model of the
/// same size a longer number (Sabre 36 -> 362, Tartan 37 -> 3700, Bristol 35 -> 35.5). A starting point only: BJ checks it.
pub fn suggest_newer(builder: &str, ft: i32) -> String {
    let short = builder.trim_end_matches(" Yachts").trim_end_matches(" Yacht");
    format!("{short} {ft}2")
}

pub fn suggest(builder: &str, ft: i32, existing: Option<&str>) -> String {
    if let Some(e) = existing {
        let names: Vec<&str> = e.split(" / ").map(str::trim).filter(|n| !n.is_empty()).collect();
        if let Some(base) = names.iter().find(|b| names.iter().all(|o| o.starts_with(**b))) {
            return base.to_string();
        }
        if let Some(first) = names.first() {
            return first.to_string();
        }
    }
    let short = builder.trim_end_matches(" Yachts").trim_end_matches(" Yacht");
    format!("{short} {ft}")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn suggestions() {
        assert_eq!(suggest("Sabre Yachts", 34, None), "Sabre 34");
        assert_eq!(suggest_newer("Sabre Yachts", 36), "Sabre 362");
        assert_eq!(suggest("Hinckley", 41, Some("Hinckley Bermuda 40 / Hinckley Bermuda 40 MKII / Hinckley Bermuda 40 MKIII")), "Hinckley Bermuda 40");
        assert_eq!(suggest("Morris Yachts", 36, Some("Morris 36 / Morris M36")), "Morris 36");
        assert_eq!(suggest("Hinckley", 59, Some("Hinckley Sou'wester 59")), "Hinckley Sou'wester 59");
    }
}

/// Split a group at a build year (migration 25); the next Refresh catalog recounts both halves
pub async fn split(tx: &mut PgConnection, id: i64, year: i32, by: &str) -> Result<()> {
    sqlx::query("SELECT ref.split_design_cluster($1, $2, $3)").bind(id).bind(year).bind(by).execute(&mut *tx).await?;
    Ok(())
}

/// Decide many groups at once (multi-select). Sail uses each group's own name, or its suggestion when unnamed.
pub async fn decide_many(tx: &mut PgConnection, ids: &[i64], decision: &str, by: &str) -> Result<usize> {
    let mut n = 0;
    for id in ids {
        let r = sqlx::query("SELECT builder, length_ft, existing_designs, model_name, status, year_min FROM ref.design_cluster WHERE cluster_id = $1")
            .bind(id).fetch_optional(&mut *tx).await?;
        let Some(r) = r else { continue };
        // the newer half of a year split is never named by a guess in bulk: its model number needs BJ's eye
        if r.get::<Option<i32>, _>("year_min").unwrap_or(0) > 0 && r.get::<Option<String>, _>("model_name").is_none() && decision != "skip" { continue; }
        let name: Option<String> = r.get::<Option<String>, _>("model_name").or_else(|| {
            Some(suggest(&r.get::<String, _>("builder"), r.get::<i32, _>("length_ft"), r.get::<Option<String>, _>("existing_designs").as_deref()))
        });
        if decision == "sail" {
            let ok: bool = sqlx::query_scalar("SELECT ref.size_admitted(builder, $2, coalesce(median_len, length_ft)) FROM ref.design_cluster WHERE cluster_id = $1")
                .bind(id).bind(&name).fetch_one(&mut *tx).await?;
            if !ok {
                continue; // under 35 ft and not exempt: left as it is (the page says how many)
            }
        }
        decide(tx, *id, decision, name, by).await?;
        n += 1;
    }
    Ok(n)
}
