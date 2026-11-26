//! "USCG data" page (Claude's file; decision 53): walks BJ through the monthly MANUAL download of the
//! Coast Guard vessel file, shows what is loaded, and runs the collector's `uscg load` / `uscg match` for him.
//! The console never contacts the USCG site: BJ downloads in his own browser (the site blocks scripts).

use anyhow::{Result, bail};
use sqlx::{PgConnection, Row};

pub const MVUS_PAGE: &str = "https://www.dco.uscg.mil/Our-Organization/Assistant-Commandant-for-Prevention-Policy-CG-5P/Inspections-Compliance-CG-5PC-/Office-of-Investigations-Casualty-Analysis/Merchant-Vessels-of-the-United-States/";
/// Where BJ puts the downloaded file (relative to ~/nala-project, where the console runs)
pub const DIR: &str = "bronze_local/uscg";
/// The collector program, built by `cargo build -p collector`
const COLLECTOR: &str = "code/target/debug/collector";

/// Saved files in bronze_local/uscg: (file name, already loaded?)
async fn files(conn: &mut PgConnection, have_tables: bool) -> Result<Vec<(String, bool)>> {
    let loaded: Vec<String> = if have_tables {
        sqlx::query("SELECT file_name FROM bronze.uscg_snapshot").fetch_all(&mut *conn).await?
            .iter().map(|r| r.get(0)).collect()
    } else {
        vec![]
    };
    let mut out = vec![];
    if let Ok(rd) = std::fs::read_dir(DIR) {
        for e in rd.flatten() {
            let name = e.file_name().to_string_lossy().to_string();
            if name.ends_with(".txt") || name.ends_with(".zip") {
                let done = loaded.contains(&name);
                out.push((name, done));
            }
        }
    }
    out.sort();
    out.reverse();
    Ok(out)
}

/// The month after "2026-11" -> "2026-12"
fn next_month(s: &str) -> String {
    let (y, m) = s.split_once('-').map(|(y, m)| (y.parse::<i32>().unwrap_or(2026), m.parse::<u32>().unwrap_or(1))).unwrap_or((2026, 1));
    if m == 12 { format!("{}-01", y + 1) } else { format!("{y}-{:02}", m + 1) }
}

pub async fn page(conn: &mut PgConnection, dry_run: bool, esc: fn(&str) -> String) -> Result<String> {
    let have_tables: bool = sqlx::query("SELECT to_regclass('bronze.uscg_snapshot') IS NOT NULL")
        .fetch_one(&mut *conn).await?.get(0);
    let mut html = String::from(r#"<h2>US Coast Guard vessel data (monthly, by hand)</h2>"#);
    html += r##"<p class="hint">Jump to: <a href="#canada">Canada</a></p>"##;
    if !have_tables {
        html += r#"<p class="err">Migration 19 is not applied yet: run <code>db/apply_dev.sh run</code>, then reload this page.</p>"#;
    }

    // Status
    let snaps = if have_tables {
        sqlx::query("SELECT snapshot, file_name, rows_read, rows_kept, to_char(loaded_at, 'Mon DD, YYYY') FROM bronze.uscg_snapshot ORDER BY snapshot DESC")
            .fetch_all(&mut *conn).await?
    } else {
        vec![]
    };
    let waiting: i64 = sqlx::query("SELECT count(*) FROM core.claim WHERE asserted_by = 'extractor:uscg-v1' AND status = 'proposed' AND recorded_to IS NULL")
        .fetch_one(&mut *conn).await?.get(0);
    match snaps.first() {
        Some(r) => {
            let latest: String = r.get(0);
            html += &format!(
                "<p><b>Newest loaded: {latest}</b> ({} vessels kept of {}). <b>Next file due: {}</b> (USCG posts it early in the month). \
                 {waiting} USCG matches are waiting for you in the boat list.</p>",
                r.get::<i32, _>(3), r.get::<i32, _>(2), next_month(&latest));
        }
        None => html += "<p><b>No Coast Guard file loaded yet.</b></p>",
    }

    // Steps
    html += &format!(
        r#"<h3>Steps</h3><ol class="steps">
<li><a class="btn" href="{MVUS_PAGE}" target="_blank" rel="noopener">Open the Coast Guard page</a> in your browser.</li>
<li>In the table, find the newest month and click <b>Text (Tab)</b> (the last column). It is a zip of about 36 MB.</li>
<li>In Finder, move the zip from Downloads into <code>~/nala-project/{DIR}/</code> and double-click it to unzip.</li>
<li>Reload this page. The file shows below: press <b>Dry run</b>, then <b>Load</b>.</li>
<li>Press <b>Match boats</b>: Nala looks for each of our boats by name, year and builder and proposes the official number, HIN, hailing port and owner type.</li>
<li>Press <b>Update fleet register</b>: every documented boat of our designs (for sale or not) is added as a proposed boat, and every boat's "still documented" status is updated.</li>
<li>Decide the matches like any other claim (they show under each boat, source <b>USCG-yyyy-mm</b>).</li>
</ol>
<p class="hint">Never use a script or download tool on the Coast Guard site: it blocks them, and its policy forbids getting around that. Your browser only.</p>"#);

    // Files
    html += r#"<p id="uscg-busy" class="htmx-indicator busy">Working… (a load or match takes about 20 seconds)</p><div id="uscg-out"></div>"#;
    html += &format!("<h3>Files in {DIR}</h3>");
    let fs = files(conn, have_tables).await?;
    if fs.is_empty() {
        html += "<p>None yet.</p>";
    } else {
        html += "<table><tr><th>File</th><th>Status</th><th></th></tr>";
        for (name, done) in &fs {
            let n = esc(name);
            let action = if name.ends_with(".zip") {
                "double-click it in Finder to unzip".to_string()
            } else if *done && !dry_run {
                format!(r##"<button hx-post="/uscg/run/load/{n}/dry" hx-target="#uscg-out" hx-indicator="#uscg-busy" hx-disabled-elt="this">Dry run</button>
                    <button hx-post="/uscg/run/load/{n}/commit" hx-target="#uscg-out" hx-indicator="#uscg-busy" hx-disabled-elt="this" hx-confirm="Load {n} again? This month's staging rows are replaced.">Reload</button>"##)
            } else if dry_run {
                format!(r##"<button hx-post="/uscg/run/load/{n}/dry" hx-target="#uscg-out" hx-indicator="#uscg-busy" hx-disabled-elt="this">Dry run</button> (console is in dry-run mode: Load is off)"##)
            } else {
                format!(r##"<button hx-post="/uscg/run/load/{n}/dry" hx-target="#uscg-out" hx-indicator="#uscg-busy" hx-disabled-elt="this">Dry run</button>
                    <button class="ok" hx-post="/uscg/run/load/{n}/commit" hx-target="#uscg-out" hx-indicator="#uscg-busy" hx-disabled-elt="this" hx-confirm="Load {n} into the database?">Load</button>"##)
            };
            html += &format!("<tr><td><code>{n}</code></td><td>{}</td><td>{action}</td></tr>", if *done { "loaded" } else { "new" });
        }
        html += "</table>";
    }
    if !snaps.is_empty() {
        html += r##"<p><button hx-post="/uscg/run/match/-/dry" hx-target="#uscg-out" hx-indicator="#uscg-busy" hx-disabled-elt="this">Match boats (dry run)</button> "##;
        if !dry_run {
            html += r##"<button class="ok" hx-post="/uscg/run/match/-/commit" hx-target="#uscg-out" hx-indicator="#uscg-busy" hx-disabled-elt="this" hx-confirm="Propose the USCG matches for your review?">Match boats</button>"##;
        }
        html += "</p>";
        // Fleet register (decision 55): every documented boat of our designs, listed or not
        html += r##"<p><button hx-post="/uscg/run/fleet/-/dry" hx-target="#uscg-out" hx-indicator="#uscg-busy" hx-disabled-elt="this">Update fleet register (dry run)</button> "##;
        if !dry_run {
            html += r##"<button class="ok" hx-post="/uscg/run/fleet/-/commit" hx-target="#uscg-out" hx-indicator="#uscg-busy" hx-disabled-elt="this" hx-confirm="Add the documented boats of our designs as proposed hulls?">Update fleet register</button>"##;
        }
        html += "</p>";
    }

    if snaps.len() > 1 {
        html += "<h3>Loaded months</h3><table><tr><th>Month</th><th>File</th><th>Kept</th><th>Loaded</th></tr>";
        for r in &snaps {
            html += &format!("<tr><td>{}</td><td>{}</td><td>{}</td><td>{}</td></tr>",
                esc(&r.get::<String, _>(0)), esc(&r.get::<String, _>(1)), r.get::<i32, _>(3), esc(&r.get::<String, _>(4)));
        }
        html += "</table>";
    }

    // Canada (decision 56): open data, so no hand download is needed once the file is saved
    let have_ca: bool = sqlx::query_scalar("SELECT to_regclass('bronze.registry_snapshot') IS NOT NULL").fetch_one(&mut *conn).await?;
    html += r#"<h2 id="canada" style="margin-top:32px">Canada: Transport Canada register (open data)</h2>"#;
    if !have_ca {
        html += r#"<p class="err">Migrations 22–23 are not applied yet: run <code>db/apply_dev.sh run</code>, then reload this page.</p>"#;
    } else {
        let ca = sqlx::query("SELECT snapshot, rows_read, rows_kept FROM bronze.registry_snapshot WHERE registry = 'CA-TC' ORDER BY snapshot DESC LIMIT 1")
            .fetch_optional(&mut *conn).await?;
        let codes: i64 = sqlx::query_scalar("SELECT count(*) FROM ref.builder_mic WHERE status = 'confirmed'").fetch_one(&mut *conn).await?;
        html += &match ca {
            Some(r) => format!("<p><b>Newest loaded: {}</b> ({} pleasure craft kept of {} vessels). {codes} builder codes confirmed.</p>",
                               esc(&r.get::<String, _>(0)), r.get::<i32, _>(2), r.get::<i32, _>(1)),
            None => format!("<p><b>No Canadian file loaded yet.</b> {codes} builder codes confirmed.</p>"),
        };
        html += r#"<p class="hint">The file has no builder column: our boats are found by the HIN's first 3 letters (builder code) and their size. Boats built before 1972 have no HIN and are found only by name and year.</p>"#;
        let b = |label: &str, action: &str, mode: &str, ok: bool, confirm: &str| format!(
            r##"<button{} hx-post="/uscg/run/{action}/-/{mode}" hx-target="#ca-out" hx-indicator="#ca-busy" hx-disabled-elt="this"{}>{label}</button> "##,
            if ok { r#" class="ok""# } else { "" },
            if confirm.is_empty() { String::new() } else { format!(r#" hx-confirm="{confirm}""#) });
        html += "<p>";
        for (label, action, confirm) in [("Load", "ca-load", "Load the Canadian file into the database?"),
                                         ("Match boats", "ca-match", "Propose the Canadian matches for your review?"),
                                         ("Update fleet register", "ca-fleet", "Add Canadian sailboats of our designs as proposed boats?")] {
            html += &b(&format!("{label} (dry run)"), action, "dry", false, "");
            if !dry_run {
                html += &b(label, action, "commit", true, confirm);
            }
            html += "<br>";
        }
        html += r#"</p><p id="ca-busy" class="htmx-indicator busy">Working…</p><div id="ca-out"></div>"#;
    }
    Ok(html)
}

/// Run the collector for BJ and return its output. Only known actions, only files that are in bronze_local/uscg.
pub async fn run(action: &str, file: &str, commit: bool, dry_run: bool) -> Result<String> {
    let commit = commit && !dry_run;
    let mut args: Vec<String> = vec!["uscg".into()];
    match action {
        "load" => {
            let ok = std::fs::read_dir(DIR)?.flatten().any(|e| e.file_name().to_string_lossy() == file);
            if !ok || !file.ends_with(".txt") || file.contains('/') {
                bail!("'{file}' is not an unzipped .txt file in {DIR}");
            }
            // --replace: a month already loaded is loaded again (its staging rows only)
            args.extend(["load".into(), "--file".into(), format!("{DIR}/{file}"), "--replace".into()]);
        }
        "match" => args.push("match".into()),
        "fleet" => args.push("fleet".into()),
        // Design catalog refresh (recount groups, keeps BJ's decisions); always real, it only rewrites the catalog list
        "catalog" => { args = vec!["catalog".into()]; }
        // Canada: same collector, `canada` commands (the file path is fixed: bronze_local/canada/…xlsx)
        "ca-load" => { args = vec!["canada".into(), "load".into(), "--replace".into()]; }
        "ca-match" => { args = vec!["canada".into(), "match".into()]; }
        "ca-fleet" => { args = vec!["canada".into(), "fleet".into()]; }
        _ => bail!("unknown action"),
    }
    if commit {
        args.push("--commit".into());
    }
    if !std::path::Path::new(COLLECTOR).exists() {
        bail!("the collector isn't built yet: run `cargo build --manifest-path code/Cargo.toml -p collector`");
    }
    // Through db/with_dev_db.sh: a FRESH Entra token for every run (tokens expire after ~1 hour)
    let out = tokio::process::Command::new("db/with_dev_db.sh").arg(COLLECTOR).args(&args).output().await?;
    let text = format!("{}{}", String::from_utf8_lossy(&out.stdout), String::from_utf8_lossy(&out.stderr));
    Ok(text)
}
