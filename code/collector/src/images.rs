//! Image loader (Claude's file; migration 26). Reads bronze_local/images/manifest.jsonl (written by
//! tools/commons_images.py) and records each image in bronze.image with its licence, author and credit.
//! Sister-ship images link to the model (design) by name; designer images link to the naval architect (party).
//! Every image starts as 'proposed': BJ approves it before it appears on a Pedigree Report. Dry run unless --commit.

use crate::uscg::{connect, finish};
use anyhow::{Context, Result};
use serde_json::Value;

pub async fn load(manifest: &str, commit: bool) -> Result<()> {
    let text = std::fs::read_to_string(manifest).with_context(|| format!("reading {manifest}"))?;
    let mut conn = connect().await?;
    let mut tx = sqlx::Connection::begin(&mut conn).await?;
    let (mut added, mut already, mut unlinked) = (0, 0, Vec::new());
    for line in text.lines().filter(|l| !l.trim().is_empty()) {
        let r: Value = serde_json::from_str(line)?;
        let s = |k: &str| r[k].as_str().map(str::to_string);
        let depicts = s("depicts").unwrap_or_else(|| "sistership".into());
        let subject = s("subject").or_else(|| s("model")).unwrap_or_default();
        let kind = match s("kind").as_deref() {
            Some(k @ ("photo" | "brochure" | "sail_plan" | "line_drawing" | "interior" | "portrait" | "logo")) => k.to_string(),
            _ => "photo".into(),
        };
        let kind = if s("title").map(|t| t.to_lowercase().contains("logo")).unwrap_or(false) { "logo".into() } else { kind };
        // link: model -> design entity; designer -> party entity (by name, case-insensitive)
        let (design, party): (Option<String>, Option<String>) = if depicts == "designer_work" {
            (None, sqlx::query_scalar("SELECT entity_id::text FROM core.entity WHERE entity_type = 'party' AND merged_into IS NULL AND lower(label) = lower($1) LIMIT 1")
                .bind(&subject).fetch_optional(&mut *tx).await?)
        } else {
            (sqlx::query_scalar("SELECT entity_id::text FROM core.entity WHERE entity_type = 'design' AND merged_into IS NULL AND lower(label) = lower($1) LIMIT 1")
                .bind(&subject).fetch_optional(&mut *tx).await?, None)
        };
        if design.is_none() && party.is_none() {
            unlinked.push(subject.clone());
        }
        let n = sqlx::query(
            "INSERT INTO bronze.image (sha256, depicts, kind, subject, design_id, party_id, source, title, page_url, file_url, local_path,
                                       mime, width, height, license, license_url, author, credit)
             VALUES ($1, $2, $3, $4, $5::uuid, $6::uuid, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17, $18)
             ON CONFLICT (sha256) DO NOTHING")
            .bind(s("sha256")).bind(&depicts).bind(&kind).bind(&subject).bind(&design).bind(&party)
            .bind(s("source").unwrap_or_else(|| "unknown".into())).bind(s("title")).bind(s("page_url")).bind(s("file_url"))
            .bind(s("local_path")).bind(s("mime")).bind(r["width"].as_i64().map(|v| v as i32)).bind(r["height"].as_i64().map(|v| v as i32))
            .bind(s("license")).bind(s("license_url")).bind(s("author")).bind(s("credit"))
            .execute(&mut *tx).await?.rows_affected();
        if n == 1 { added += 1 } else { already += 1 }
    }
    unlinked.sort();
    unlinked.dedup();
    println!("images: +{added} recorded, {already} already on file");
    if !unlinked.is_empty() {
        println!("not linked yet (no model/designer of that name on file): {}", unlinked.join(", "));
    }
    finish(tx, commit).await
}
