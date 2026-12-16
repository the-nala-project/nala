//! Database layer (Claude's file): load saved listing pages into the dev database.
//!
//! For each saved page (newest copy per URL) that passes admission (PASS / EXEMPT / REVIEW):
//!   1. bronze.source  one row per saved page (url, hash, status, policy verdict, rights)
//!   2. listing        entity found by platform_listing_id 'YachtBroker:<id>'; claims: ids, url, ask_price, status, location
//!   3. hull           candidate hull linked `listing_of`; broker_claimed claims (name, year, LOA, beam, draft, ballast, displacement, material)
//!   4. design/parties design "<make> <model>" (instance_of_design); designer `designed` design; hull `hull_built_by` builder,
//!                     ONLY when the page name is CONFIRMED in ref.name_alias. Ambiguous/unknown names are reported, never guessed.
//! Everything is PROPOSED (curator decides). Re-running adds nothing twice.
//! Dry run by default: one transaction, rolled back. `--commit` writes for real.

use crate::admit::{self, Verdict};
use crate::classic::{self, Judgment};
use crate::listing::Listing;
use crate::sites::{self, Site};
use anyhow::{Context, Result};
use serde_json::{json, Value};
use sqlx::postgres::{PgConnection, PgPoolOptions};
use sqlx::Row;
use std::collections::BTreeMap;


/// One saved page from manifest.jsonl, plus what the parser found in it
struct Saved {
    listing: Listing,
    sha: String,
    status: i32,
    verdict: String,
    rights: String,
    fetched_epoch: f64,
    /// dimensions whose units are unclear on the page: (attribute, raw text)
    ambiguous: Vec<(&'static str, String)>,
}

#[derive(Default)]
struct Stats {
    by: &'static str,
    publisher: &'static str,
    sources: u32,
    entities: u32,
    claims: u32,
    relationships: u32,
    skipped: Vec<String>,
    /// health check: listings read, and how many gave LOA / make / year / price
    seen: u32,
    got_loa: u32,
    got_make: u32,
    got_year: u32,
    got_price: u32,
    unlinked: BTreeMap<String, u32>,
}

pub async fn load(dir: &str, commit: bool) -> Result<()> {
    let url = std::env::var("DATABASE_URL").context("DATABASE_URL not set: run through db/with_dev_db.sh")?;
    let pool = PgPoolOptions::new().max_connections(1).connect(&url).await?;
    let host = dir.trim_end_matches('/').rsplit('/').next().unwrap_or("");
    let site = sites::site_for(host).with_context(|| format!("no site adapter for {host} (see sites.rs)"))?;
    let mut tx = pool.begin().await?;
    let mut st = Stats { by: site.by, publisher: site.publisher, ..Default::default() };
    let broker_id = brokerage(&mut tx, &site, &mut st).await?;
    // BJ's power-boat list (ref.power_exclusion, editable in the console): skipped in all cases
    let power: Vec<(String, Vec<String>)> = sqlx::query_as::<_, (String, Option<String>)>(
            "SELECT upper(name::text), upper(except_when) FROM ref.power_exclusion")
        .fetch_all(&mut *tx).await.unwrap_or_default()
        .into_iter()
        .map(|(n, e)| (n, e.unwrap_or_default().split(',').map(|w| w.trim().to_string()).filter(|w| !w.is_empty()).collect()))
        .collect();

    // Our builders only: the listing's make + model must pass the site's sail scope rules (the same rules used on page
    // addresses). Needed for sites whose addresses carry no make (Crusader: bare YachtBroker ids).
    let scope_rules = crate::scope::load("data/scope/sail_slugs.csv")?;
    for s in saved_pages(dir)? {
        let l = &s.listing;
        let pseudo: String = format!("{} {}", txt(&l.make), txt(&l.model)).to_lowercase().replace(['\'', '’'], "")
            .split(|c: char| !c.is_ascii_alphanumeric()).filter(|w| !w.is_empty()).collect::<Vec<_>>().join("-");
        let probe = url::Url::parse(&format!("https://{}/x/{pseudo}", site.host))?;
        let ours = crate::scope::filter(&scope_rules, &probe, vec![probe.clone()]).map(|v| !v.is_empty()).unwrap_or(true);
        let one_offs = !site.mode.is_empty(); // custom boats: classic.rs decides, not the builder list
        if !ours && !one_offs {
            let slug = l.source_url.trim_end_matches('/').rsplit('/').next().unwrap_or("").to_string();
            st.skipped.push(format!("{slug}: not one of our builders ({} {})", txt(&l.make), txt(&l.model)));
            continue;
        }
        st.seen += 1;
        st.got_loa += l.loa_ft.is_some() as u32;
        st.got_make += l.make.is_some() as u32;
        st.got_year += l.year.is_some() as u32;
        st.got_price += l.asking_price.is_some() as u32;
        let slug = l.source_url.trim_end_matches('/').rsplit('/').next().unwrap_or("").to_string();
        let mut review: Option<String> = None;
        if one_offs {
            match classic::judge(site.mode, l) {
                Judgment::Skip(why) => {
                    st.skipped.push(format!("{} {} ({slug}): {why}", txt(&l.boat_name), year(l)));
                    continue;
                }
                Judgment::Review(why) => review = Some(format!("review: {}", why.join("; "))),
                Judgment::Take => {}
            }
        } else if let Verdict::Fail(why) = admit::admit(l) {
            // BJ's exception list (ref.admission_exception, e.g. Sabre 34) overrides the 35 ft rule; admit.rs stays as BJ wrote it
            let model = format!("{} {}", txt(&l.make), txt(&l.model)).trim().to_string();
            let excepted = why.contains("under") && sqlx::query_scalar::<_, bool>(
                "SELECT EXISTS (SELECT 1 FROM ref.admission_exception e WHERE lower($1) LIKE '%' || lower(e.model::text) || '%')")
                .bind(&model).fetch_one(&mut *tx).await.unwrap_or(false);
            if !excepted {
                st.skipped.push(format!("{slug}: {why}"));
                continue;
            }
        }
        let words = format!("{} {} {} {}", txt(&l.make), txt(&l.model), txt(&l.builder), slug.replace('-', " ")).to_uppercase();
        let padded = format!(" {} ", words.split(|c: char| !c.is_ascii_alphanumeric()).filter(|w| !w.is_empty()).collect::<Vec<_>>().join(" "));
        // excluded unless an exception word is there (e.g. Nordhavn ... motorsailer)
        if let Some((p, _)) = power.iter().filter(|_| !one_offs).find(|(p, except)| {
            padded.contains(&format!(" {p} ")) && !except.iter().any(|w| words.contains(w.as_str()))
        }) {
            st.skipped.push(format!("{slug}: power boat ({p} is on the power list)"));
            continue;
        }
        // 2. listing (key: YachtBroker ID, or the site's own slug)
        let Some((pid, yb)) = sites::listing_key(&site, l) else {
            st.skipped.push(format!("{slug}: no listing ID"));
            continue;
        };
        let source_id = source(&mut tx, &s, &format!("{}-{yb}", site.tag), &mut st).await?;
        let short = site.short;
        let listing_id = match find_by_claim(&mut tx, "platform_listing_id", &pid).await? {
            Some(id) => id,
            None => entity(&mut tx, "listing", &format!("{} {} {} [{short} {yb}]", txt(&l.make), txt(&l.model), year(l)), &mut st).await?,
        };
        relationship(&mut tx, &listing_id, &broker_id, "listed_by", None, source_id, &mut st).await?;
        claim(&mut tx, &listing_id, "platform_listing_id", json!(pid), source_id, None, &mut st).await?;
        claim(&mut tx, &listing_id, "listing_url", json!(l.source_url), source_id, None, &mut st).await?;
        if let Some(p) = &l.asking_price {
            let price = json!({"amount": p.to_string(), "currency": l.price_currency.clone().unwrap_or("USD".into())});
            claim(&mut tx, &listing_id, "ask_price", price, source_id, Some(s.fetched_epoch), &mut st).await?;
        }
        if l.availability.as_deref() == Some("InStock") {
            claim(&mut tx, &listing_id, "listing_status", json!("active"), source_id, Some(s.fetched_epoch), &mut st).await?;
        }
        if let Some(v) = &l.location {
            claim(&mut tx, &listing_id, "location", json!(v), source_id, None, &mut st).await?;
        }

        // 3. candidate hull
        let hull_id = match related(&mut tx, &listing_id, "listing_of").await? {
            Some(id) => id,
            None => {
                let label = format!("{} ({} {} {}) [{short} {yb}]", txt(&l.boat_name), txt(&l.make), txt(&l.model), year(l));
                let id = entity(&mut tx, "hull", &label, &mut st).await?;
                relationship(&mut tx, &listing_id, &id, "listing_of", None, source_id, &mut st).await?;
                id
            }
        };
        let hull_facts: [(&str, Option<Value>); 8] = [
            ("name", l.boat_name.as_ref().map(|v| json!(v))),
            ("year_built", l.year.map(|v| json!(v))),
            ("loa_ft", l.loa_ft.map(|v| json!(v))),
            ("beam_ft", l.beam_ft.map(|v| json!(v))),
            ("draft_max_ft", l.draft_ft.map(|v| json!(v))),
            ("ballast_lb", l.ballast_lb.map(|v| json!(v))),
            ("displacement_lb", l.displacement_lb.map(|v| json!(v))),
            ("hull_material", l.hull_material.as_ref().map(|v| json!(v))),
        ];
        for (attr, v) in hull_facts {
            if let Some(v) = v {
                let note = review.take().or_else(|| s.ambiguous.iter().find(|(a, _)| *a == attr)
                    .map(|(_, raw)| format!("ambiguous units: page says '{raw}' with no unit (decimal feet, or feet.inches?)")));
                claim_noted(&mut tx, &hull_id, attr, v, source_id, None, note.as_deref(), &mut st).await?;
            }
        }

        // 4. design, designer, builder
        if let (Some(make), Some(model)) = (&l.make, &l.model) {
            let label = format!("{make} {model}");
            let known = find_entity(&mut tx, "design", &label).await?;
            if known.is_none() && one_offs { // a one-off is not a class: the boat keeps its facts and builder, no new model
                *st.unlinked.entry(format!("model '{label}'")).or_default() += 1;
            }
            let design_id = match known {
                Some(id) => Some(id),
                None if one_offs => None,
                None => {
                    let id = entity(&mut tx, "design", &label, &mut st).await?;
                    claim(&mut tx, &id, "design_name", json!(label), source_id, None, &mut st).await?;
                    claim(&mut tx, &id, "brand", json!(make), source_id, None, &mut st).await?;
                    Some(id)
                }
            };
            if let Some(design_id) = design_id {
            relationship(&mut tx, &hull_id, &design_id, "instance_of_design", None, source_id, &mut st).await?;
            if let Some(d) = &l.designer {
                for p in parties(&mut tx, "designer", d, source_id, &mut st).await? {
                    relationship(&mut tx, &p, &design_id, "designed", None, source_id, &mut st).await?;
                }
            }
            }
        }
        if let Some(b) = &l.builder {
            for p in parties(&mut tx, "builder", b, source_id, &mut st).await? {
                relationship(&mut tx, &hull_id, &p, "hull_built_by", None, source_id, &mut st).await?;
            }
        }
    }

    println!("sources +{}  entities +{}  claims +{}  relationships +{}", st.sources, st.entities, st.claims, st.relationships);
    // Health check: a site redesign shows up as fields suddenly missing; say so instead of quietly loading thin data
    if st.seen > 0 {
        let pct = |n: u32| 100 * n / st.seen;
        println!("health  {} pages read: LOA {}%  make {}%  year {}%  price {}%", st.seen, pct(st.got_loa), pct(st.got_make), pct(st.got_year), pct(st.got_price));
        // the wooden-boat sites often leave the length out, so there only a missing year or price means a broken reader
        let thin = if site.mode.is_empty() { pct(st.got_loa) < 70 || pct(st.got_make) < 70 } else { pct(st.got_make) < 50 || pct(st.got_year) < 50 };
        if thin {
            println!("WARNING  reader may be broken for {}: the site probably changed its page layout (check data/broker_sites.csv / the reader)", st.publisher);
        }
    }
    for s in &st.skipped {
        println!("skipped   {s}");
    }
    for (n, c) in &st.unlinked {
        println!("unlinked  {n} (x{c}): not on file or not confirmed in ref.name_alias");
    }
    if commit {
        tx.commit().await?;
        println!("COMMITTED");
    } else {
        tx.rollback().await?;
        println!("DRY RUN: rolled back (add --commit to write)");
    }
    Ok(())
}

/// Newest saved copy of each listing URL, parsed
fn saved_pages(dir: &str) -> Result<Vec<Saved>> {
    let manifest = std::fs::read_to_string(format!("{dir}/manifest.jsonl"))?;
    let mut latest: BTreeMap<String, Saved> = BTreeMap::new();
    for line in manifest.lines() {
        let m: Value = serde_json::from_str(line)?;
        let (Some(u), Some(sha)) = (m["url"].as_str(), m["sha256"].as_str()) else { continue };
        if m["status"].as_u64() != Some(200) || u.contains("/sold-inventory/") {
            continue;
        }
        let path = format!("{dir}/{sha}.html");
        let html = std::fs::read_to_string(&path)?;
        let fetched_epoch = std::fs::metadata(&path)?
            .modified()?
            .duration_since(std::time::UNIX_EPOCH)?
            .as_secs_f64();
        let url = url::Url::parse(u)?;
        let ambiguous = if url.host_str().unwrap_or("").ends_with("wellingtonyachts.com") {
            crate::wellington::ambiguous(&html)
        } else {
            vec![]
        };
        if let Some(listing) = sites::parse(&url, &html)? {
            latest.insert(u.to_string(), Saved {
                listing,
                sha: sha.to_string(),
                status: 200,
                verdict: m["policy_verdict"].as_str().unwrap_or("").to_string(),
                rights: m["rights_note"].as_str().unwrap_or("facts only").to_string(),
                fetched_epoch,
                ambiguous,
            });
        }
    }
    Ok(latest.into_values().collect())
}

async fn source(tx: &mut PgConnection, s: &Saved, tag: &str, st: &mut Stats) -> Result<i64> {
    let url = &s.listing.source_url;
    if let Some(r) = sqlx::query("SELECT source_id FROM bronze.source WHERE url = $1 AND content_hash = $2")
        .bind(url).bind(&s.sha).fetch_optional(&mut *tx).await?
    {
        return Ok(r.get(0));
    }
    let host = url::Url::parse(url)?.host_str().unwrap_or("").to_string();
    let r = sqlx::query(
        "INSERT INTO bronze.source (kind, url, title, publisher, fetched_at, content_hash, blob_path, http_status, policy_verdict, rights_note, tag)
         VALUES ('broker', $1, $2, $3, to_timestamp($4), $5, $6, $7, $8, $9, $10) RETURNING source_id")
        .bind(url)
        .bind(format!("{} {} {}", txt(&s.listing.make), txt(&s.listing.model), year(&s.listing)))
        .bind(st.publisher)
        .bind(s.fetched_epoch)
        .bind(&s.sha)
        .bind(format!("bronze_local/{host}/{}.html", s.sha))
        .bind(s.status)
        .bind(&s.verdict)
        .bind(&s.rights)
        .bind(tag)
        .fetch_one(&mut *tx).await?;
    st.sources += 1;
    Ok(r.get(0))
}

/// The brokerage itself: a party with role 'brokerage' (created once, then reused)
async fn brokerage(tx: &mut PgConnection, site: &Site, st: &mut Stats) -> Result<String> {
    if let Some(id) = find_entity(tx, "party", site.publisher).await? {
        return Ok(id);
    }
    let id = entity(tx, "party", site.publisher, st).await?;
    for (attr, v) in [("party_name", json!(site.publisher)), ("party_kind", json!("firm")),
                      ("party_role", json!("brokerage")), ("website", json!(site.website))] {
        let r = sqlx::query(
            "INSERT INTO core.claim (entity_id, attribute, value, asserted_by, asserted_kind, confidence)
             VALUES ($1::uuid, $2, $3, $4, 'agent', 'single_source')")
            .bind(&id).bind(attr).bind(&v).bind(st.by).execute(&mut *tx).await?;
        st.claims += r.rows_affected() as u32;
    }
    Ok(id)
}

async fn entity(tx: &mut PgConnection, kind: &str, label: &str, st: &mut Stats) -> Result<String> {
    let r = sqlx::query("INSERT INTO core.entity (entity_type, label, created_by) VALUES ($1, $2, $3) RETURNING entity_id::text")
        .bind(kind).bind(label).bind(st.by).fetch_one(&mut *tx).await?;
    st.entities += 1;
    Ok(r.get(0))
}

/// Find an entity by name. A merged one (e.g. the Sou'wester 52, merged into the 51 as one class) leads to the entity it
/// was merged into, so a re-load never re-creates a model the curator merged away.
async fn find_entity(tx: &mut PgConnection, kind: &str, label: &str) -> Result<Option<String>> {
    let r = sqlx::query(
        "WITH RECURSIVE m AS (
           SELECT entity_id, merged_into, 0 AS hop FROM core.entity WHERE entity_type = $1 AND label = $2
           UNION ALL
           SELECT e.entity_id, e.merged_into, m.hop + 1 FROM core.entity e JOIN m ON e.entity_id = m.merged_into WHERE m.hop < 5)
         SELECT entity_id::text FROM m WHERE merged_into IS NULL ORDER BY hop LIMIT 1")
        .bind(kind).bind(label).fetch_optional(&mut *tx).await?;
    Ok(r.map(|r| r.get(0)))
}

async fn find_by_claim(tx: &mut PgConnection, attr: &str, value: &str) -> Result<Option<String>> {
    let r = sqlx::query(
        "SELECT c.entity_id::text FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id AND e.merged_into IS NULL
          WHERE c.attribute = $1 AND c.value_text = $2 AND c.status <> 'rejected' LIMIT 1")
        .bind(attr).bind(value).fetch_optional(&mut *tx).await?;
    Ok(r.map(|r| r.get(0)))
}

async fn related(tx: &mut PgConnection, from: &str, rel: &str) -> Result<Option<String>> {
    let r = sqlx::query(
        "SELECT to_entity::text FROM core.relationship WHERE from_entity = $1::uuid AND rel_type = $2
            AND status <> 'rejected' AND recorded_to IS NULL LIMIT 1")
        .bind(from).bind(rel).fetch_optional(&mut *tx).await?;
    Ok(r.map(|r| r.get(0)))
}

/// Propose a claim unless the same value from the same source is already there.
/// `valid_from` (epoch seconds) starts the valid period on the fetch date (prices, status); None = timeless.
async fn claim(tx: &mut PgConnection, entity: &str, attr: &str, value: Value, source_id: i64,
               valid_from: Option<f64>, st: &mut Stats) -> Result<()> {
    claim_noted(tx, entity, attr, value, source_id, valid_from, None, st).await
}

/// Same as `claim`, with a note for the curator (e.g. unclear units)
#[allow(clippy::too_many_arguments)]
async fn claim_noted(tx: &mut PgConnection, entity: &str, attr: &str, value: Value, source_id: i64,
                     valid_from: Option<f64>, note: Option<&str>, st: &mut Stats) -> Result<()> {
    let exists = sqlx::query(
        "SELECT 1 FROM core.claim WHERE entity_id = $1::uuid AND attribute = $2 AND value = $3 AND source_id = $4 AND recorded_to IS NULL")
        .bind(entity).bind(attr).bind(&value).bind(source_id).fetch_optional(&mut *tx).await?;
    if exists.is_some() {
        return Ok(());
    }
    sqlx::query(
        "INSERT INTO core.claim (entity_id, attribute, value, valid_period, source_id, basis, asserted_by, asserted_kind, confidence, note)
         VALUES ($1::uuid, $2, $3,
                 CASE WHEN $4::float8 IS NULL THEN daterange(NULL, NULL) ELSE daterange(to_timestamp($4)::date, NULL) END,
                 $5, 'broker_claimed', $6, 'agent', 'broker_claimed', $7)")
        .bind(entity).bind(attr).bind(&value).bind(valid_from).bind(source_id).bind(st.by).bind(note)
        .execute(&mut *tx).await.with_context(|| format!("claim {attr} = {value}"))?;
    st.claims += 1;
    Ok(())
}

async fn relationship(tx: &mut PgConnection, from: &str, to: &str, rel: &str, role: Option<&str>,
                      source_id: i64, st: &mut Stats) -> Result<()> {
    let exists = sqlx::query(
        "SELECT 1 FROM core.relationship WHERE from_entity = $1::uuid AND to_entity = $2::uuid AND rel_type = $3 AND recorded_to IS NULL")
        .bind(from).bind(to).bind(rel).fetch_optional(&mut *tx).await?;
    if exists.is_some() {
        return Ok(());
    }
    sqlx::query(
        "INSERT INTO core.relationship (from_entity, to_entity, rel_type, role, source_id, asserted_by, confidence)
         VALUES ($1::uuid, $2::uuid, $3, $4, $5, $6, 'broker_claimed')")
        .bind(from).bind(to).bind(rel).bind(role).bind(source_id).bind(st.by)
        .execute(&mut *tx).await?;
    st.relationships += 1;
    Ok(())
}

/// Page name -> canonical parties, ONLY via a confirmed ref.name_alias row. Creates the party on first use.
async fn parties(tx: &mut PgConnection, kind: &str, name: &str, source_id: i64, st: &mut Stats) -> Result<Vec<String>> {
    let row = sqlx::query("SELECT canonical FROM ref.name_alias WHERE kind = $1 AND alias = $2::citext AND status = 'confirmed'")
        .bind(kind).bind(name).fetch_optional(&mut *tx).await?;
    let Some(row) = row else {
        *st.unlinked.entry(format!("{kind} '{name}'")).or_default() += 1;
        return Ok(vec![]);
    };
    let canonical: Vec<String> = row.get(0);
    let role = if kind == "designer" { "naval_architect" } else { "builder" };
    let mut ids = Vec::new();
    for c in canonical {
        let id = match find_entity(tx, "party", &c).await? {
            Some(id) => id,
            None => {
                let id = entity(tx, "party", &c, st).await?;
                claim(tx, &id, "party_name", json!(c), source_id, None, st).await?;
                id
            }
        };
        // one role claim per party (not one per listing that mentions it)
        let has_role = sqlx::query(
            "SELECT 1 FROM core.claim WHERE entity_id = $1::uuid AND attribute = 'party_role' AND value_text = $2
                AND status <> 'rejected' AND recorded_to IS NULL")
            .bind(&id).bind(role).fetch_optional(&mut *tx).await?;
        if has_role.is_none() {
            claim(tx, &id, "party_role", json!(role), source_id, None, st).await?;
        }
        ids.push(id);
    }
    Ok(ids)
}

fn txt(v: &Option<String>) -> &str {
    v.as_deref().unwrap_or("?")
}

fn year(l: &Listing) -> String {
    l.year.map(|y| y.to_string()).unwrap_or("?".into())
}
