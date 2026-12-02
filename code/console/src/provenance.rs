//! Provenance check (BACKLOG "PROVENANCE CHECK" and "CHARTER SIGNAL"), part of the paid Hull Dossier: what a seller's
//! story usually claims ("one family since new", "always Maine", "never chartered", "no accidents") set beside what the
//! record shows, each line with its source. Findings, never accusations; no owner names; silence proves little.

use anyhow::Result;
use sqlx::PgConnection;

use crate::esc;

fn row(claim: &str, shows: &str, source: &str) -> String {
    format!("<tr><td>{}</td><td>{shows}</td><td><small>{}</small></td></tr>", esc(claim), esc(source))
}

pub async fn section(conn: &mut PgConnection, hull: &str) -> Result<String> {
    let mut h = String::from(r#"<section class="report"><h2>Provenance check</h2>
<p class="muted">What a seller's story often says, beside what the public record shows. Read it with the listing in hand: each line is a finding with
its source, not an accusation. A record can be incomplete; nothing here replaces a survey.</p>
<table><tr><th>The story says</th><th>The record shows</th><th>Source</th></tr>"#);

    // accidents
    let acc: Vec<(Option<String>, Option<String>, Option<String>)> = if sqlx::query_scalar::<_, bool>("SELECT to_regclass('bronze.accident') IS NOT NULL").fetch_one(&mut *conn).await? {
        sqlx::query_as("SELECT to_char(accident_date, 'YYYY'), events, damage FROM gold.hull_accidents($1::uuid)").bind(hull).fetch_all(&mut *conn).await?
    } else { vec![] };
    let shows = if acc.is_empty() { "No reportable accident on record.".to_string() } else {
        format!("<b>{} reported accident{}</b>: {}", acc.len(), if acc.len() == 1 { "" } else { "s" },
            esc(&acc.iter().map(|(y, e, d)| format!("{} {}{}", y.clone().unwrap_or_default(), e.clone().unwrap_or_else(|| "accident".into()).to_lowercase(),
                d.as_ref().filter(|d| !d.is_empty()).map(|d| format!(" (damage {d})")).unwrap_or_default())).collect::<Vec<_>>().join("; ")))
    };
    h += &row("No accidents, never damaged", &shows, "U.S. Coast Guard Boating Accident Report Database, 2009-2023 (reportable accidents only)");

    // names and hailing ports over time (no owners)
    let names: Vec<String> = sqlx::query_scalar("SELECT DISTINCT upper(value_text) FROM core.claim WHERE entity_id = $1::uuid AND attribute = 'name' AND status <> 'rejected' AND value_text <> ''")
        .bind(hull).fetch_all(&mut *conn).await?;
    let ports: Vec<String> = sqlx::query_scalar("SELECT DISTINCT initcap(value_text) FROM core.claim WHERE entity_id = $1::uuid AND attribute = 'home_port' AND status <> 'rejected' AND value_text <> ''")
        .bind(hull).fetch_all(&mut *conn).await?;
    let shows = format!("{}; {}",
        if names.len() > 1 { format!("<b>{} names on record</b>: {}", names.len(), esc(&names.join(", "))) } else if names.len() == 1 { format!("one name on record ({})", esc(&names[0])) } else { "no name on record".into() },
        if ports.len() > 1 { format!("<b>{} hailing ports</b>: {}", ports.len(), esc(&ports.join(", "))) } else if ports.len() == 1 { format!("hailing port {}", esc(&ports[0])) } else { "no hailing port on record".into() });
    h += &row("Never renamed, always from the same home port", &shows, "USCG and Transport Canada documentation, broker listings (owners are never shown)");

    // waters
    let s = crate::voyages::seasons(conn, hull).await?;
    let mut regions: Vec<String> = s.iter().flat_map(|(_, r)| r.iter().map(|(n, _)| n.clone())).collect();
    regions.sort(); regions.dedup();
    let shows = if s.is_empty() { "No AIS history for her yet: nothing to set against the claim.".to_string() } else {
        format!("AIS saw her in {} season{}, in: {}", s.len(), if s.len() == 1 { "" } else { "s" }, esc(&regions.join(", ")))
    };
    h += &row("Always kept in these waters (e.g. New England only, fresh water)", &shows, crate::voyages::SOURCE);

    // charter
    let ch = crate::voyages::charter_findings(conn, hull).await?;
    let shows = if !ch.is_empty() { format!("<b>{}</b>", esc(&ch.join(" "))) }
        else if s.is_empty() { "No AIS history for her yet.".into() }
        else { "No charter pattern in the days we hold (based at a charter hub with repeated 3-10 day trips).".into() };
    h += &row("Never chartered", &shows, "AIS night positions at the main charter bases (BVI, USVI, St Martin, Abacos, Nassau); confirm against published charter fleet lists");

    Ok(h + "</table></section>")
}
