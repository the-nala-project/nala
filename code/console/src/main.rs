//! The Nala Project: curator console (Claude's file). Local only: http://127.0.0.1:3000
//!
//! Left: every boat (candidate hull + its listings) and every design/person with items waiting.
//! Right: that boat's proposed claims and relationships, each with its source, and Accept / Reject buttons.
//! Accept uses core.decide_claim (which retires any older accepted value); every decision is logged by the database.
//!
//! Run (from ~/nala-project):  db/with_dev_db.sh cargo run -q --manifest-path code/Cargo.toml -p console
//! Try it without writing:      ... -p console -- --dry-run   (each click is rolled back)

mod tidy;
mod curators;
mod pagecache;
mod entry;
mod pictures;
mod permissions;
mod checks;
mod finder;
mod fleet;
mod market;
mod provenance;
mod races;
mod schedules;
mod videos;
mod estimate;
mod watch;
mod report;
mod class;
mod stock;
mod stripe;
mod public;
mod site;
mod catalog;
mod images;
mod uscg;
mod journal;
mod directory;
mod mail;
mod photos;
mod editorial;
mod traffic;
mod home;
mod services;
mod myboat;
mod ais;
mod voyages;
mod story;
mod order;

use anyhow::Result;
use axum::Router;
use axum::extract::{Path, State};
use axum::http::{HeaderMap, StatusCode};
use axum::response::{Html, IntoResponse, Response};
use axum::routing::{get, post};
use clap::Parser;
use sqlx::Row;
use sqlx::postgres::{PgPool, PgPoolOptions};


#[derive(Parser)]
struct Cli {
    /// Roll back every decision (look around safely)
    #[arg(long)]
    dry_run: bool,
    #[arg(long, default_value = "127.0.0.1:3000")]
    addr: String,
    /// Public web mode (Nala 1.0): read-only public pages + payments, listens on 0.0.0.0:$PORT. Also NALA_PUBLIC=1
    #[arg(long)]
    public: bool,
    /// Curator console on the web (curators.rs): signed-in members of the curators group only, 0.0.0.0:$PORT. Also NALA_CURATORS=1
    #[arg(long)]
    curators: bool,
    /// Send the weekly watchlist digests and exit (with --dry-run: print them, send nothing)
    #[arg(long)]
    digest: bool,
}

#[derive(Clone)]
struct App {
    pool: PgPool,
    dry_run: bool,
    /// public web mode: pages are wrapped in the public frame, never the curator console
    public: bool,
}

#[tokio::main]
async fn main() -> Result<()> {
    let mut cli = Cli::parse();
    cli.public |= std::env::var("NALA_PUBLIC").as_deref() == Ok("1");
    cli.curators |= std::env::var("NALA_CURATORS").as_deref() == Ok("1");
    anyhow::ensure!(!(cli.public && cli.curators), "public and curators are two separate apps");
    let gate = if cli.curators { Some(curators::Gate::from_env()?) } else { None };
    if cli.curators {
        cli.addr = format!("0.0.0.0:{}", std::env::var("PORT").unwrap_or_else(|_| "8080".into()));
    } else if cli.public {
        // the public site: every address, the port the host gives us; curator screens are never mounted
        cli.addr = format!("0.0.0.0:{}", std::env::var("PORT").unwrap_or_else(|_| "8080".into()));
        cli.dry_run = false;
    } else if !cli.addr.starts_with("127.0.0.1:") {
        anyhow::bail!("the curator console only listens on 127.0.0.1 (local only); use --public for the public site");
    }
    // DATABASE_URL (dev scripts), or in production PGHOST / PGDATABASE / PGUSER with a managed-identity token as the password
    let url = match std::env::var("DATABASE_URL") {
        Ok(u) => u,
        Err(_) => {
            let host = std::env::var("PGHOST").map_err(|_| anyhow::anyhow!("set DATABASE_URL, or PGHOST/PGDATABASE/PGUSER"))?;
            let db = std::env::var("PGDATABASE").unwrap_or_else(|_| "nala".into());
            let user = std::env::var("PGUSER")?;
            let token = db_token().await.map_err(|e| anyhow::anyhow!("could not get a database token for {user} (managed identity / az login): {e}"))?;
            let enc = |v: &str| v.bytes().map(|b| if b.is_ascii_alphanumeric() || b"-._~".contains(&b) { (b as char).to_string() } else { format!("%{b:02X}") }).collect::<String>();
            format!("postgres://{}:{}@{host}:5432/{db}?sslmode=require", enc(&user), enc(&token))
        }
    };
    // Entra tokens last about an hour: connections are recycled every 40 minutes and the token is renewed every
    // 45, so the console never needs a restart for "token expired".
    let pool = PgPoolOptions::new()
        .max_connections(std::env::var("NALA_DB_POOL").ok().and_then(|v| v.parse().ok()).unwrap_or(5))
        .max_lifetime(std::time::Duration::from_secs(40 * 60))
        .acquire_timeout(std::time::Duration::from_secs(10))
        // lazy: the web server starts and answers /healthz even if the database is unreachable;
        // each failed page logs the real database error instead of the container crash-looping
        .connect_lazy(&url)?;
    match sqlx::query_scalar::<_, i32>("SELECT 1").fetch_one(&pool).await {
        Ok(_) => println!("database connected"),
        Err(e) => eprintln!("database NOT reachable at startup (will keep retrying per request): {e}"),
    }
    // renew only when the password is an Entra token (dev/old prod). Live uses real passwords (nalaadmin, nala_web):
    // swapping in a token there breaks every new connection after 45 minutes (BJ's console, Nov 30 22:33)
    let pass = url.split("://").nth(1).and_then(|r| r.split('@').next()).and_then(|ui| ui.split_once(':')).map(|(_, p)| p).unwrap_or("");
    if pass.starts_with("eyJ") { tokio::spawn(renew_token(pool.clone(), url)); }
    if cli.digest {
        let mut conn = pool.acquire().await?;
        let (members, sent) = watch::send_digests(&mut conn, cli.dry_run).await?;
        println!("digest: {members} members watching, {sent} emails sent{}", if cli.dry_run { " (dry run: none sent)" } else { "" });
        return Ok(());
    }
    let pool_for_warm = pool.clone();
    let app = App { pool, dry_run: cli.dry_run, public: cli.public };
    if cli.public {
        let router = Router::new()
            .route("/", get(public_landing))
            .route("/healthz", get(|| async { "ok" }))
            .route("/find", get(public_find))
            .route("/story", get(|| async { Html(public::page("What's left of a great tradition", &home::story_page())) }))
            .route("/class/{id}", get(public_class))
            .route("/dossier/{id}", get(public_dossier))
            .route("/dossier/{id}/mine", get(mine_page).post(mine_post))
            .route("/dossier/{id}/voyages", get(voyages_page))
            .route("/voyages", get(voyages_index))
            .route("/report/{id}", get(public_dossier))
            .route("/thanks", get(|| async { Html(public::page("Thank you", &public::thanks())) }))
            .route("/img/{id}", get(image_file))
            .route("/stock/{name}", get(stock_file))
            .route("/map/land.json", get(map_land))
            .route("/buy/{product}", get(buy))
            .route("/stripe/webhook", axum::routing::post(stripe_webhook))
            .route("/pricing", get(public_pricing))
            .route("/sample", get(public_sample))
            .route("/finder", get(public_finder))
            .route("/watch/{id}", post(watch_post))
            .route("/costs/share", get(costs_page).post(costs_post))
            .route("/fleet", get(public_fleet))
            .route("/fleet/{year}", get(public_fleet_year))
            .route("/market/{key}", get(public_market))
            .route("/builders", get(public_builders))
            .route("/designers", get(public_designers))
            .route("/sail", get(public_sail))
            .route("/power", get(public_power))
            .route("/sail/motor-sailors", get(public_motor_sailors))
            .route("/motor-sailors", get(|| async { axum::response::Redirect::permanent("/sail/motor-sailors") }))
            .route("/sail/far-east-built", get(public_far_east))
            .route("/builders/great-lakes", get(public_great_lakes))
            .route("/luminaries", get(|| async { Html(public::page("Luminaries of American yachting", &site::luminaries())) }))
            .route("/tall-sea-tales", get(|| async { Html(public::page("Tall Sea Tales", &editorial::stories())) }))
            .route("/west", get(|| async { Html(public::page("WEST: the iceboat glue that changed boatbuilding", &site::west())) }))
            .route("/sail/vintage-customs", get(|| async { Html(public::page("Vintage customs and small runs", &site::vintage_customs())) }))
            .route("/power/{split}", get(public_power_split))
            .route("/legal/{page}", get(public_legal))
            .route("/guide/{page}", get(public_guide))
            .route("/ocean-races", get(public_races))
            .route("/about", get(|| async { Html(public::page("About the curator", &videos::fill_films(site::ABOUT))) }))
            .route("/kittery-point", get(|| async { Html(public::page("The Captain Nemo boat", &site::kittery_point())) }))
            .route("/kittery-point/celebrity", get(|| async { Html(public::page("Celebrity: the curator's dad's boat", site::KITTERY_CELEBRITY)) }))
            .route("/services", get(|| async { Html(public::page("Yard Services", &services::yards())) }))
            .route("/services/{page}", get(services_get).post(services_post))
            .route("/robots.txt", get(|| async { ([(axum::http::header::CONTENT_TYPE, "text/plain")], site::robots()) }))
            .route("/sitemap.xml", get(public_sitemap))
            .route("/signin", get(signin_page).post(signin_post))
            .route("/signin/{token}", get(signin_link))
            .route("/signout", get(signout))
            .route("/account", get(account_page))
            .route("/account/name", post(account_name))
            .route("/class/{id}/share", get(share_page).post(share_post))
            .route("/class/{id}/photo", get(photo_page).post(photo_post).layer(axum::extract::DefaultBodyLimit::max(photos::MAX_BYTES + 64 * 1024)))
            .fallback(|| async { (StatusCode::NOT_FOUND, Html(public::missing())) })
            .layer(axum::middleware::from_fn_with_state(app.clone(), traffic::record))
            .layer(axum::middleware::from_fn(fresh_pages))
            .layer(axum::middleware::from_fn(seo_pages))
            .layer(axum::middleware::from_fn(one_address))
            .with_state(app);
        let listener = tokio::net::TcpListener::bind(&cli.addr).await?;
        tokio::spawn(warm(pool_for_warm));
        println!("Nala public site on {} (public mode: read-only pages + payments)", cli.addr);
        axum::serve(listener, router).await?;
        return Ok(());
    }
    let mut router = Router::new()
        .route("/", get(home))
        .route("/nav", get(nav_route))
        .route("/group/{id}", get(group_route))
        .route("/claim/{id}/{decision}", post(decide_claim))
        .route("/rel/{id}/{decision}", post(decide_rel))
        .route("/group/{id}/accept-all", post(accept_all))
        .route("/check-load", get(check_route))
        .route("/flagged-bulk/accepted", post(flagged_bulk))
        .route("/report/{id}", get(report_page))
        .route("/class/{id}", get(class_page))
        .route("/accept-load/{by}", post(accept_load))
        .route("/merge/{dup}/{into}", post(merge))
        .route("/images", get(images_page))
        .route("/img/{id}", get(image_file))
        .route("/stock/{name}", get(stock_file))
        .route("/map/land.json", get(map_land))
        .route("/members", get(members_page))
        .route("/images-bulk/{decision}", post(images_bulk))
        .route("/catalog", get(catalog_page))
        .route("/catalog/{id}/{decision}", post(catalog_decide))
        .route("/catalog-bulk/{decision}", post(catalog_bulk))
        .route("/facts-bulk/{decision}", post(facts_bulk))
        .route("/power-bulk/remove", post(power_bulk_remove))
        .route("/power/add", post(power_add))
        .route("/power/remove", post(power_remove))
        .route("/uscg", get(uscg_page))
        .route("/journal", get(journal_queue))
        .route("/races", get(races_page))
        .route("/admin", get(admin_page)).route("/admin/schedule/add", post(admin_add)).route("/admin/schedule/{id}/{what}", post(admin_act))
        .route("/videos", get(videos_page))
        .route("/videos/add", post(videos_add))
        .route("/pictures", get(pictures_page))
        .route("/pictures/open", get(pictures_open))
        .route("/pictures/{design}", get(pictures_class))
        .route("/pictures/{design}/upload", post(pictures_upload).layer(axum::extract::DefaultBodyLimit::max(pictures::MAX_BYTES + 64 * 1024)))
        .route("/pictures/image/{id}/{action}", post(pictures_act))
        .route("/group/{id}/clear-rejected", post(clear_rejected))
        .route("/entry", get(entry_page))
        .route("/entry/find", get(entry_find))
        .route("/entry/new/{kind}", post(entry_new))
        .route("/entry/edit/{id}", get(entry_edit))
        .route("/entry/save/{id}", post(entry_save))
        .route("/entry/link/{id}", post(entry_link))
        .route("/entry/unlink/{id}/{rel}", post(entry_unlink))
        .route("/race/{hull}/{rid}/{decision}", post(race_decide))
        .route("/traffic", get(traffic_page))
        .route("/inquiries", get(inquiries_page))
        .route("/permissions", get(permissions_page).post(permissions_add))
        .route("/inquiry/{id}/{decision}", post(inquiry_decide))
        .route("/references", get(references_page))
        .route("/references-bulk/{decision}", post(references_bulk))
        .route("/ais", get(ais_page))
        .route("/ais-bulk/{decision}", post(ais_bulk))
        .route("/builders", get(public_builders))
        .route("/designers", get(public_designers))
        .route("/journal/{id}/{decision}", post(journal_decide));
    // loaders and one-click batch jobs stay on BJ's Mac
    if gate.is_none() {
        router = router
            .route("/auto-review/{mode}", post(auto_review))
            .route("/uscg/run/{action}/{file}/{mode}", post(uscg_run))
            .route("/buy/{product}", get(buy))
            .route("/stripe/webhook", axum::routing::post(stripe_webhook));
    }
    let mut router = router.with_state(app);
    if let Some(g) = gate { router = router.fallback(|| async { (StatusCode::NOT_FOUND, Html("<p>Not available here: loads and batch jobs run on BJ's Mac.</p>")) }).layer(axum::middleware::from_fn_with_state(g, curators::guard)); }
    let listener = tokio::net::TcpListener::bind(&cli.addr).await?;
    println!(
        "Curator console: http://{}{}",
        cli.addr,
        if cli.dry_run { "  (DRY RUN: nothing is saved)" } else { "" }
    );
    axum::serve(listener, router).await?;
    Ok(())
}

/// A database token: Azure's managed identity when running in Azure (IDENTITY_ENDPOINT is set there), else BJ's az CLI sign-in
async fn db_token() -> Result<String> {
    if let (Ok(ep), Ok(secret)) = (std::env::var("IDENTITY_ENDPOINT"), std::env::var("IDENTITY_HEADER")) {
        let mut q = vec![("resource", "https://ossrdbms-aad.database.windows.net".to_string()), ("api-version", "2019-08-01".into())];
        if let Ok(id) = std::env::var("AZURE_CLIENT_ID") { q.push(("client_id", id)); }
        let v: serde_json::Value = reqwest::Client::new().get(ep).query(&q).header("X-IDENTITY-HEADER", secret)
            .send().await?.error_for_status()?.json().await?;
        return v["access_token"].as_str().map(str::to_string).ok_or_else(|| anyhow::anyhow!("managed identity gave no token"));
    }
    let o = tokio::process::Command::new("az")
        .args(["account", "get-access-token", "--resource-type", "oss-rdbms", "--query", "accessToken", "-o", "tsv"]).output().await?;
    anyhow::ensure!(o.status.success(), "no database token: run `az login`");
    Ok(String::from_utf8_lossy(&o.stdout).trim().to_string())
}

/// Public landing page
async fn public_landing(State(app): State<App>) -> Result<Html<String>, AppError> {
    // the same for everyone: served from memory, rebuilt behind the visitor when over 10 minutes old (BJ Dec 30 2026: speed fix)
    let body = match pagecache::landing() {
        Some((true, x)) => x,
        Some((false, x)) => { refresh_landing(app.pool.clone()); x }
        None => { let mut conn = app.pool.acquire().await?; pagecache::put_landing(public::landing(&mut conn).await?) }
    };
    Ok(Html(public::page("Heirloom sailing and power yachts", &body)))
}

/// Build the home page in the background (one at a time); also run once at start so the first visitor after a deploy does not wait
fn refresh_landing(pool: sqlx::PgPool) {
    if !pagecache::claim(pagecache::LANDING_KEY) { return; }
    tokio::spawn(async move {
        if let Ok(mut c) = pool.acquire().await {
            match public::landing(&mut c).await { Ok(x) => { pagecache::put_landing(x); } Err(e) => eprintln!("home page: {e:#}") }
        }
        pagecache::done(pagecache::LANDING_KEY);
    });
}

#[derive(serde::Deserialize, Default)]
struct HomeFind { #[serde(default)] q: String }

/// /find?q= the home page's find-your-boat box (BJ Dec 28 2026)
async fn public_find(State(app): State<App>, axum::extract::Query(f): axum::extract::Query<HomeFind>) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    Ok(Html(public::page("Find a boat", &home::find_page(&mut conn, &f.q).await?)))
}

async fn public_class(State(app): State<App>, Path(key): Path<String>, headers: HeaderMap) -> Result<Response, AppError> {
    let mut conn = app.pool.acquire().await?;
    let Some(id) = public::class_id(&mut conn, &key).await? else {
        return Ok((StatusCode::NOT_FOUND, Html(public::missing())).into_response());
    };
    let member = journal::current(&mut conn, &headers).await?;
    let journal = journal::class_section(&mut conn, &id, member.as_ref()).await?;
    let watching = match &member { Some(m) => Some(watch::is_watching(&mut conn, &m.id, &id).await?), None => None };
    let parts = match pagecache::get(&id) {
        pagecache::Found::Fresh(p) => p,
        pagecache::Found::Old(p) => {
            if pagecache::claim(&id) {
                let (pool, id) = (app.pool.clone(), id.clone());
                tokio::spawn(async move {
                    if let Ok(mut c) = pool.acquire().await {
                        match class_parts(&mut c, &id).await { Ok(n) => { pagecache::put(&id, n); } Err(e) => eprintln!("class page {id}: {e:#}") }
                    }
                    pagecache::done(&id);
                });
            }
            p
        }
        pagecache::Found::None => pagecache::put(&id, class_parts(&mut conn, &id).await?),
    };
    let button = watch::button(&id, &format!("/class/{key}"), watching, "class");
    let videos = videos::entity_block(&mut conn, &id).await?;
    // Google step 2 (BJ Dec 15 2026): each class its own search title and summary, canonical address, and a dossier line
    let (desc, dossier) = class_search_text(&mut conn, &id, &parts.title).await.unwrap_or_default();
    let canonical = format!("{}/class/{key}", crate::stripe::public_url().trim_end_matches('/'));
    let title = format!("{}: history, hulls and prices", parts.title);
    Ok(Html(public::page_meta(&title, (!desc.is_empty()).then_some(desc.as_str()), Some(&canonical),
        &tidy::class_page(&(public::crumbs("") + &parts.profile + &dossier + &button + &videos + &parts.after + &parts.market + &journal)))).into_response())
}

/// The class page's search summary, and its line pointing buyers at the hull dossier (none when no hulls are on file)
async fn class_search_text(conn: &mut sqlx::PgConnection, id: &str, name: &str) -> anyhow::Result<(String, String)> {
    let row: Option<(i64, Option<i32>, Option<i32>)> = sqlx::query_as("SELECT hulls_on_file::bigint, first_year, last_year FROM gold.design_production WHERE design_id::text = $1")
        .bind(id).fetch_optional(&mut *conn).await?;
    let Some((n, first, last)) = row else { return Ok(Default::default()) };
    let years = match (first, last) { (Some(a), Some(b)) if a != b => format!(", built {a}-{b}"), (Some(a), _) => format!(", built {a}"), _ => String::new() };
    let price = site::dossier_price(conn).await.ok().flatten();
    let buy = match &price { Some(p) => format!("a {p} dossier"), None => "a full dossier".into() };
    let desc = if n > 0 {
        format!("{name}{years}: {n} hulls on file with their pedigree, survivors, specs and what the class sells for. Get {buy} on any one of them.")
    } else { format!("{name}{years}: pedigree, specs and what the class sells for.") };
    let dossier = if n > 0 {
        format!(r##"<p class="subcats"><b>Looking at one of these boats?</b> Get {buy} on her: pick her name in the <a href="#hulls">hulls on file</a>.</p>"##)
    } else { String::new() };
    Ok((desc, dossier))
}

/// After a start, build the pages people are most often shown, one at a time, so the first visitor does not wait
async fn warm(pool: PgPool) {
    if pagecache::landing().is_none() {   // the home page first: most visitors land there (BJ Dec 30 2026: speed fix)
        if let Ok(mut c) = pool.acquire().await { match public::landing(&mut c).await { Ok(x) => { pagecache::put_landing(x); } Err(e) => eprintln!("warming home page: {e:#}") } }
    }
    // not in the release check (NALA_NO_WARM=1, page_check.sh): its copy reads live, and this one read of the ship positions took 20+ minutes
    // there and starved live of disk reads (BJ Dec 30 2026 22:01, "pool timed out")
    if std::env::var("NALA_NO_WARM").as_deref() == Ok("1") { return }
    // the class lists next (Jan 1 2027: 1.1 to 1.9 seconds each live)
    let mut lists = vec!["sail".to_string(), "power".to_string()];
    lists.extend(public::POWER_SPLITS.iter().map(|p| format!("power/{}", p.0)));
    for key in lists {
        if pagecache::list(&key).is_some() { continue }
        let Ok(mut c) = pool.acquire().await else { return };
        match build_list(&mut c, &key).await { Ok(Some(x)) => { pagecache::put_list(&key, x); } Ok(None) => {} Err(e) => eprintln!("warming {key}: {e:#}") }
    }
    if let Err(e) = voyages::boats(&pool).await { eprintln!("warming voyages: {e:#}") }
    for key in ["hinckley-bermuda-40", "hinckley-sou-wester-42", "hinckley-sou-wester-51", "morris-m42", "sabre-38", "shannon-28", "hinckley-picnic-boat",
                "hinckley-talaria-40", "hatteras-53", "bertram-35"] {
        let Ok(mut c) = pool.acquire().await else { return };
        let Ok(Some(id)) = public::class_id(&mut c, key).await else { continue };
        if !matches!(pagecache::get(&id), pagecache::Found::None) { continue }
        match class_parts(&mut c, &id).await { Ok(p) => { pagecache::put(&id, p); } Err(e) => eprintln!("warming {key}: {e:#}") }
    }
    if pagecache::sitemap().is_none() { make_sitemap(pool); }
}

/// What every visitor sees alike on a class page (kept by pagecache)
async fn class_parts(conn: &mut sqlx::PgConnection, id: &str) -> Result<pagecache::Parts> {
    let label: String = sqlx::query_scalar("SELECT label FROM core.entity WHERE entity_id = $1::uuid").bind(id).fetch_one(&mut *conn).await?;
    let mut profile = class::render(conn, id).await?;
    let emblem = images::mark(conn, id, "emblem", "class sail emblem", 72).await?;
    if !emblem.is_empty() { if let Some(i) = profile.find("</h1>") { profile.insert_str(i, &format!(r#" <span class="emblem">{emblem}</span>"#)); } }
    let after = fleet::class_block(conn, id).await? + &races::class_line(conn, id).await?;
    let market = market::teaser(conn, id, &public::slug(&label)).await? + &finder::similar(conn, id).await?;
    Ok(pagecache::Parts { title: label, profile, after, market })
}

#[derive(serde::Deserialize)]
struct PaidLink { cs: Option<String> }

/// "SKIMMER, 1971 Hinckley Bermuda 40 · Hull Dossier" from the dossier's heading and class line, for the browser tab,
/// search results and a texted link (BJ Dec 9 2026: people search a boat by name and class)
fn dossier_title(body: &str) -> String {
    let name = body.split("<h1>").nth(1).and_then(|t| t.split("</h1>").next()).filter(|t| t.len() < 80 && !t.contains('<'))
        .map(|t| t.replace("&amp;", "&").replace("&#39;", "'"));
    match (name, dossier_sub(body)) {
        (Some(n), Some((class, year))) => format!("{n}, {year} {class} · Hull Dossier"),
        (Some(n), None) => format!("{n} · Hull Dossier"),
        _ => "Hull Dossier".into(),
    }
}
/// The class and year from the line under the heading ("Hinckley Bermuda 40", "1971"); None when either is not on file
fn dossier_sub(body: &str) -> Option<(String, String)> {
    let sub = body.split(r#"<p class="sub">"#).nth(1)?.split("</p>").next()?;
    let mut text = String::new(); let mut tag = false;
    for c in sub.chars() { match c { '<' => tag = true, '>' => tag = false, _ if !tag => text.push(c), _ => {} } }
    let text = text.replace("&amp;", "&").replace("&#39;", "'");
    let (class, year) = text.split_once(" · ")?;
    let (class, year) = (class.trim(), year.trim());
    if class.contains("not on file") || !year.chars().all(|c| c.is_ascii_digit()) || year.is_empty() { return None }
    Some((class.to_string(), year.to_string()))
}
/// The search-engine description of a boat page
fn dossier_description(body: &str) -> String {
    let t = dossier_title(body); let t = t.trim_end_matches(" · Hull Dossier");
    format!("{t}. Her sourced history and pedigree: lineage, registry record, sister ships, survival and market record. Free preview; full Hull Dossier for sale.")
}

async fn public_dossier(State(app): State<App>, Path(id): Path<String>, axum::extract::Query(q): axum::extract::Query<PaidLink>, headers: HeaderMap)
    -> Result<Response, AppError> {
    let mut conn = app.pool.acquire().await?;
    let real: bool = sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM core.entity WHERE entity_id::text = lower($1) AND entity_type = 'hull')").bind(&id).fetch_one(&mut *conn).await?;
    if !real { return Ok((StatusCode::NOT_FOUND, Html(public::missing())).into_response()) }
    let member = journal::current(&mut conn, &headers).await?;
    let body = public::dossier(&mut conn, &id, q.cs.as_deref(), member.as_ref().map(|m| m.id.as_str())).await?;
    let watching = match &member { Some(m) => Some(watch::is_watching(&mut conn, &m.id, &id).await?), None => None };
    let journal = videos::dossier_block(&mut conn, &id).await? + &watch::button(&id, &format!("/dossier/{id}"), watching, "boat")
        + &journal::boat_teaser(&mut conn, &body).await?;
    let canonical = format!("{}/dossier/{}", crate::stripe::public_url().trim_end_matches('/'), id.to_lowercase());
    Ok(Html(public::page_meta(&dossier_title(&body), Some(&dossier_description(&body)), Some(&canonical), &(public::crumbs(&body) + &voyages::dossier_link(&mut conn, &id).await? + &body + &journal
        + &myboat::dossier_section(&mut conn, &id).await?))).into_response())
}
/// 4.0 #1b world map of a boat's AIS stops, open to everyone (BJ Dec 3, decision 81)
async fn voyages_page(State(app): State<App>, Path(id): Path<String>, axum::extract::Query(ask): axum::extract::Query<voyages::Ask>) -> Result<Response, AppError> {
    let missing = || (StatusCode::NOT_FOUND, Html(public::page("Not found", r#"<article class="report"><h1>Page not found</h1></article>"#))).into_response();
    let mut conn = app.pool.acquire().await?;
    Ok(match voyages::page(&mut conn, &id, &ask).await? { Some(h) => Html(public::page("Where has she been", &h)).into_response(), None => missing() })
}
async fn voyages_index(State(app): State<App>, axum::extract::Query(ask): axum::extract::Query<voyages::Ask>) -> Result<Response, AppError> {
    if !ask.q.trim().is_empty() {
        return Ok(match voyages::find(&app.pool, &ask.q, &ask.craft).await? {
            voyages::Answer::Go(to) => see_other(&to, None),
            voyages::Answer::Page(h) => Html(public::page("Where have they been?", &h)).into_response(),
        });
    }
    Ok(Html(public::page("Where has she been?", &voyages::index(&app.pool, &ask).await?)).into_response())
}
async fn mine_page(State(app): State<App>, Path(id): Path<String>, headers: HeaderMap) -> Result<Response, AppError> {
    let mut conn = app.pool.acquire().await?;
    let Some(m) = journal::current(&mut conn, &headers).await? else { return Ok(see_other(&format!("/signin?next=/dossier/{id}/mine"), None)) };
    Ok(match myboat::form(&mut conn, &id, &m, None, "").await? {
        Some(h) => Html(public::page("My boat", &h)).into_response(),
        None => (StatusCode::NOT_FOUND, Html(public::page("Not found", r#"<article class="report"><h1>Boat not found</h1></article>"#))).into_response(),
    })
}
async fn mine_post(State(app): State<App>, Path(id): Path<String>, headers: HeaderMap, axum::Form(f): axum::Form<myboat::MineForm>)
    -> Result<Response, AppError> {
    if !journal::same_origin(&headers) { return Ok(forbidden()); }
    let mut conn = app.pool.acquire().await?;
    let Some(m) = journal::current(&mut conn, &headers).await? else { return Ok(see_other(&format!("/signin?next=/dossier/{id}/mine"), None)) };
    Ok(match myboat::save(&mut conn, &id, &m, &f).await? {
        // with her MMSI the owner's free dossier is unlocked: show it
        None if f.remove != "1" && public::unlocked(&mut conn, &m.id, &id).await? => see_other(&format!("/dossier/{id}"), None),
        None => see_other("/account", None),
        Some(e) => {
            let msg = format!("<p class=\"err\">{}</p>", esc(&e));
            match myboat::form(&mut conn, &id, &m, Some(&f), &msg).await? {
                Some(h) => Html(public::page("My boat", &h)).into_response(),
                None => (StatusCode::NOT_FOUND, Html(public::page("Not found", r#"<article class="report"><h1>Boat not found</h1></article>"#))).into_response(),
            }
        }
    })
}

// ---------- members and the class journal (journal.rs) ----------
#[derive(serde::Deserialize)]
struct Next { next: Option<String> }
#[derive(serde::Deserialize)]
struct SigninForm { email: String, #[serde(default)] display_name: String, next: Option<String> }
#[derive(serde::Deserialize)]
struct NameForm { display_name: String }
#[derive(serde::Deserialize)]
struct KindQ { kind: Option<String> }
#[derive(serde::Deserialize, Default)]
struct NoteForm { #[serde(default)] note: String }

fn see_other(to: &str, cookie: Option<String>) -> Response {
    let mut r = (StatusCode::SEE_OTHER, [(axum::http::header::LOCATION, to.to_string())]).into_response();
    if let Some(c) = cookie { r.headers_mut().insert(axum::http::header::SET_COOKIE, c.parse().expect("cookie")); }
    r
}
fn forbidden() -> Response { (StatusCode::FORBIDDEN, Html(public::page("Not allowed", "<article class=\"report\"><h1>Not allowed</h1></article>"))).into_response() }

async fn signin_page(axum::extract::Query(q): axum::extract::Query<Next>) -> Html<String> {
    Html(public::page("Sign in", &journal::signin_form(q.next.as_deref(), "")))
}
async fn signin_post(State(app): State<App>, headers: HeaderMap, axum::Form(f): axum::Form<SigninForm>) -> Result<Response, AppError> {
    if !journal::same_origin(&headers) { return Ok(forbidden()); }
    let mut conn = app.pool.acquire().await?;
    let h = journal::signin_request(&mut conn, &f.email, &f.display_name, f.next.as_deref()).await?;
    Ok(Html(public::page("Sign in", &h)).into_response())
}
async fn signin_link(State(app): State<App>, Path(token): Path<String>) -> Result<Response, AppError> {
    let mut conn = app.pool.acquire().await?;
    Ok(match journal::signin_use(&mut conn, &token).await? {
        Some((session, next)) => see_other(&next, Some(journal::session_cookie(&session))),
        None => Html(public::page("Sign in", &journal::signin_form(None,
            r#"<p class="err">That sign-in link has expired or was already used. Ask for a new one below.</p>"#))).into_response(),
    })
}
async fn signout(State(app): State<App>, headers: HeaderMap) -> Result<Response, AppError> {
    let mut conn = app.pool.acquire().await?;
    journal::signout(&mut conn, &headers).await?;
    Ok(see_other("/", Some(journal::clear_cookie())))
}
async fn account_page(State(app): State<App>, headers: HeaderMap) -> Result<Response, AppError> {
    let mut conn = app.pool.acquire().await?;
    Ok(match journal::current(&mut conn, &headers).await? {
        Some(m) => Html(public::page("Your account", &journal::account(&mut conn, &m, "").await?)).into_response(),
        None => see_other("/signin?next=/account", None),
    })
}
async fn costs_page(State(app): State<App>, headers: HeaderMap) -> Result<Response, AppError> {
    let mut conn = app.pool.acquire().await?;
    if journal::current(&mut conn, &headers).await?.is_none() { return Ok(see_other("/signin?next=/costs/share", None)) }
    Ok(Html(public::page("Restoration costs", &estimate::share_form(&mut conn, "").await?)).into_response())
}
async fn costs_post(State(app): State<App>, headers: HeaderMap, axum::Form(f): axum::Form<estimate::Share>) -> Result<Response, AppError> {
    if !journal::same_origin(&headers) { return Ok(forbidden()); }
    let mut conn = app.pool.acquire().await?;
    let Some(m) = journal::current(&mut conn, &headers).await? else { return Ok(see_other("/signin?next=/costs/share", None)) };
    let msg = match estimate::share_save(&mut conn, &m.id, &f).await? {
        Ok(()) => r#"<p class="ok-msg">Thank you: recorded anonymously. Add another below.</p>"#.to_string(),
        Err(e) => format!(r#"<p class="err">{}</p>"#, esc(e)),
    };
    Ok(Html(public::page("Restoration costs", &estimate::share_form(&mut conn, &msg).await?)).into_response())
}

#[derive(serde::Deserialize)]
struct BackForm { #[serde(default)] back: String }

/// Watch or unwatch a class or a boat, then back to where the member was
async fn watch_post(State(app): State<App>, Path(id): Path<String>, headers: HeaderMap, axum::Form(f): axum::Form<BackForm>) -> Result<Response, AppError> {
    if !journal::same_origin(&headers) { return Ok(forbidden()); }
    let back = if f.back.starts_with('/') && !f.back.starts_with("//") && f.back.len() < 200 { f.back } else { "/account".into() };
    let mut conn = app.pool.acquire().await?;
    let Some(m) = journal::current(&mut conn, &headers).await? else { return Ok(see_other(&format!("/signin?next={back}"), None)) };
    if id.len() == 36 && id.bytes().all(|b| b.is_ascii_hexdigit() || b == b'-') { watch::toggle(&mut conn, &m.id, &id).await?; }
    Ok(see_other(&back, None))
}

async fn account_name(State(app): State<App>, headers: HeaderMap, axum::Form(f): axum::Form<NameForm>) -> Result<Response, AppError> {
    if !journal::same_origin(&headers) { return Ok(forbidden()); }
    let mut conn = app.pool.acquire().await?;
    let Some(m) = journal::current(&mut conn, &headers).await? else { return Ok(see_other("/signin?next=/account", None)) };
    let msg = match journal::set_name(&mut conn, &m, &f.display_name).await? {
        Some(e) => format!("<p class=\"err\">{}</p>", esc(e)),
        None => return Ok(see_other("/account", None)),
    };
    Ok(Html(public::page("Your account", &journal::account(&mut conn, &m, &msg).await?)).into_response())
}
async fn photo_page(State(app): State<App>, Path(id): Path<String>, headers: HeaderMap) -> Result<Response, AppError> {
    let mut conn = app.pool.acquire().await?;
    let Some(m) = journal::current(&mut conn, &headers).await? else { return Ok(see_other(&format!("/signin?next=/class/{id}/photo"), None)) };
    if m.display_name.is_none() { return Ok(see_other("/account", None)); }
    Ok(match photos::form(&mut conn, &id, "").await? {
        Some(h) => Html(public::page("Add a photo", &h)).into_response(),
        None => (StatusCode::NOT_FOUND, Html(public::page("Not found", r#"<article class="report"><h1>Class not found</h1></article>"#))).into_response(),
    })
}

async fn photo_post(State(app): State<App>, Path(id): Path<String>, headers: HeaderMap, mut mp: axum::extract::Multipart) -> Result<Response, AppError> {
    if !journal::same_origin(&headers) { return Ok(forbidden()); }
    let mut conn = app.pool.acquire().await?;
    let Some(m) = journal::current(&mut conn, &headers).await? else { return Ok(see_other(&format!("/signin?next=/class/{id}/photo"), None)) };
    let (mut bytes, mut caption, mut consent) = (Vec::new(), String::new(), false);
    while let Some(field) = mp.next_field().await.map_err(|e| AppError(anyhow::anyhow!("upload failed: {e}")))? {
        match field.name().unwrap_or("") {
            "photo" => bytes = field.bytes().await.map_err(|e| AppError(anyhow::anyhow!("upload failed (over 8 MB?): {e}")))?.to_vec(),
            "caption" => caption = field.text().await.unwrap_or_default(),
            "consent" => consent = field.text().await.unwrap_or_default() == "yes",
            _ => {}
        }
    }
    match photos::save(&mut conn, &m, &id, &bytes, &caption, consent).await? {
        Ok(()) => Ok(Html(public::page("Thank you", &journal::account(&mut conn, &m,
            r#"<p class="ok">Thank you: your photo is waiting for review and will appear in the class gallery once approved.</p>"#).await?)).into_response()),
        Err(msg) => {
            let h = photos::form(&mut conn, &id, &format!("<p class=\"err\">{}</p>", esc(&msg))).await?.unwrap_or_default();
            Ok(Html(public::page("Add a photo", &h)).into_response())
        }
    }
}

async fn share_page(State(app): State<App>, Path(id): Path<String>, headers: HeaderMap, axum::extract::Query(q): axum::extract::Query<KindQ>)
    -> Result<Response, AppError> {
    let mut conn = app.pool.acquire().await?;
    let Some(m) = journal::current(&mut conn, &headers).await? else { return Ok(see_other(&format!("/signin?next=/class/{id}/share"), None)) };
    if m.display_name.is_none() { return Ok(see_other("/account", None)); }
    Ok(match journal::share_form(&mut conn, &id, q.kind.as_deref().unwrap_or("story"), &journal::PostForm::default(), "").await? {
        Some(h) => Html(public::page("Share", &h)).into_response(),
        None => (StatusCode::NOT_FOUND, Html(public::page("Not found", r#"<article class="report"><h1>Class not found</h1></article>"#))).into_response(),
    })
}
async fn share_post(State(app): State<App>, Path(id): Path<String>, headers: HeaderMap, axum::Form(f): axum::Form<journal::PostForm>)
    -> Result<Response, AppError> {
    if !journal::same_origin(&headers) { return Ok(forbidden()); }
    let mut conn = app.pool.acquire().await?;
    let Some(m) = journal::current(&mut conn, &headers).await? else { return Ok(see_other(&format!("/signin?next=/class/{id}/share"), None)) };
    match journal::share_save(&mut conn, &m, &id, &f).await? {
        Ok(()) => Ok(Html(public::page("Thank you", &journal::account(&mut conn, &m,
            r#"<p class="ok">Thank you: your post is waiting for review and will appear on the class page once approved.</p>"#).await?)).into_response()),
        Err(msg) => {
            let h = journal::share_form(&mut conn, &id, &f.kind, &f, &format!("<p class=\"err\">{}</p>", esc(&msg))).await?.unwrap_or_default();
            Ok(Html(public::page("Share", &h)).into_response())
        }
    }
}
async fn services_get(Path(page): Path<String>) -> Response {
    if page == "yards" { return Html(public::page("Yard and Refit Services", &services::yards())).into_response(); }
    if page == "resources" { return Html(public::page("Surveyors and insurance", &services::resources())).into_response(); }
    match services::offer(&page, &services::InquiryForm::default(), "") {
        Some((title, body)) => Html(public::page(title, &body)).into_response(),
        None => (StatusCode::NOT_FOUND, Html(public::page("Not found", r#"<article class="report"><h1>Not found</h1><p><a href="/services">Services</a></p></article>"#))).into_response(),
    }
}
async fn services_post(State(app): State<App>, Path(page): Path<String>, headers: HeaderMap, axum::Form(f): axum::Form<services::InquiryForm>)
    -> Result<Response, AppError> {
    if !journal::same_origin(&headers) { return Ok(forbidden()); }
    let mut conn = app.pool.acquire().await?;
    let (msg, form) = match services::save(&mut conn, &page, &f).await? {
        Ok(()) => (r#"<p class="ok">Thank you. We've got your message and will answer by email, usually within two days.</p>"#.to_string(), services::InquiryForm::default()),
        Err(m) => (format!(r#"<p class="err">{}</p>"#, esc(&m)), f),
    };
    match services::offer(&page, &form, &msg) {
        Some((title, body)) => Ok(Html(public::page(title, &body)).into_response()),
        None => Ok((StatusCode::NOT_FOUND, Html(public::page("Not found", "<article class=\"report\"><h1>Not found</h1></article>"))).into_response()),
    }
}
async fn inquiries_page(State(app): State<App>, headers: HeaderMap) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let body = services::console_page(&mut conn).await?;
    drop(conn);
    panel_or_page(&app, &headers, body).await
}
async fn inquiry_decide(State(app): State<App>, Path((id, decision)): Path<(i64, String)>, axum::Form(f): axum::Form<NoteForm>)
    -> Result<Html<String>, AppError> {
    let mut tx = app.pool.begin().await?;
    services::decide(&mut tx, id, &decision, &f.note).await?;
    let body = services::console_page(&mut tx).await?;
    finish(tx, app.dry_run).await?;
    Ok(Html(body))
}
async fn permissions_page(State(app): State<App>, headers: HeaderMap) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let body = permissions::page(&mut conn, "").await?;
    drop(conn);
    panel_or_page(&app, &headers, body).await
}
async fn permissions_add(State(app): State<App>, axum::Form(f): axum::Form<permissions::Form>) -> Result<Html<String>, AppError> {
    let mut tx = app.pool.begin().await?;
    let msg = match permissions::add(&mut tx, &f, &curators::who()).await? {
        Ok(()) => r#"<p class="ok">Added.</p>"#.to_string(),
        Err(m) => format!(r#"<p class="err">{}</p>"#, esc(&m)),
    };
    let body = permissions::page(&mut tx, &msg).await?;
    finish(tx, app.dry_run).await?;
    Ok(Html(body))
}
async fn traffic_page(State(app): State<App>, headers: HeaderMap) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let body = traffic::page(&mut conn).await?;
    drop(conn);
    panel_or_page(&app, &headers, body).await
}
async fn journal_queue(State(app): State<App>, headers: HeaderMap) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let body = journal::queue(&mut conn).await?;
    panel_or_page(&app, &headers, body).await
}
async fn journal_decide(State(app): State<App>, Path((id, decision)): Path<(i64, String)>, axum::Form(f): axum::Form<NoteForm>)
    -> Result<Html<String>, AppError> {
    let mut tx = app.pool.begin().await?;
    journal::decide(&mut tx, id, &decision, &f.note, &curators::who()).await?;
    let body = journal::queue(&mut tx).await?;
    finish(tx, app.dry_run).await?;
    Ok(Html(body))
}

#[derive(serde::Deserialize, Default)]
struct Cs { #[serde(default)] cs: String }

/// Class Market Report: the full report when this checkout paid for this class (or on staging), else the buy box
async fn public_market(State(app): State<App>, Path(key): Path<String>, axum::extract::Query(q): axum::extract::Query<Cs>) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let Some(id) = public::class_id(&mut conn, &key).await? else {
        return Ok(Html(public::page("Class not found", r#"<article class="report"><h1>Class not found</h1><p><a href="/sail">See all classes</a></p></article>"#)));
    };
    let label: String = sqlx::query_scalar("SELECT label FROM core.entity WHERE entity_id = $1::uuid").bind(&id).fetch_one(&mut *conn).await?;
    let cs = Some(q.cs.as_str()).filter(|c| !c.is_empty() && c.chars().all(|ch| ch.is_ascii_alphanumeric() || ch == '_'));
    let paid = match cs { Some(c) => stripe::paid_for(&mut conn, &id, c).await?, None => None };
    let body = match paid {
        _ if market::enabled() => market::report(&mut conn, &id, &label, None).await?,
        Some(true) => market::report(&mut conn, &id, &label, cs).await?,
        Some(false) => format!(r#"<article class="report"><h1>Payment received</h1><p>Stripe is confirming your payment. This page will show the
            report in a moment: <a href="/market/{id}?cs={}">refresh</a>.</p></article>"#, esc(cs.unwrap_or_default())),
        None => {
            // no Stripe price yet (BJ sets it): say "coming soon" rather than a checkout that cannot complete
            let priced: bool = sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM member.product WHERE product = 'market_1' AND active AND stripe_price_id IS NOT NULL)")
                .fetch_one(&mut *conn).await?;
            if priced { market::buy_box(&id, &label) } else { market::coming_soon(&label) }
        }
    };
    Ok(Html(public::page("Class Market Report", &(public::crumbs("") + &body))))
}

async fn public_fleet(State(app): State<App>) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    Ok(Html(public::page("State of the Fleet", &fleet::page(&mut conn, None).await?.unwrap_or_default())))
}
async fn public_fleet_year(State(app): State<App>, Path(year): Path<String>) -> Result<Response, AppError> {
    let mut conn = app.pool.acquire().await?;
    match year.parse::<i32>().ok() {
        Some(y) => if let Some(h) = fleet::page(&mut conn, Some(y)).await? { return Ok(Html(public::page("State of the Fleet", &h)).into_response()) },
        None => {}
    }
    Ok((StatusCode::NOT_FOUND, Html(public::page("Not found", r#"<article class="report"><h1>No such edition</h1><p><a href="/fleet">State of the Fleet</a></p></article>"#))).into_response())
}

async fn public_finder(State(app): State<App>, axum::extract::Query(ask): axum::extract::Query<finder::Ask>) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    Ok(Html(public::page("Classic Buyer's Guide", &finder::page(&mut conn, &ask).await?)))
}

/// One whole dossier, free, so a buyer sees what $29 buys (BJ Dec 9 2026); 404 until BJ picks the boat (public::SAMPLE_HULL)
async fn public_sample(State(app): State<App>) -> Result<Response, AppError> {
    let mut conn = app.pool.acquire().await?;
    Ok(match public::sample(&mut conn).await? {
        Some(h) => Html(public::page("Sample Hull Dossier", &h)).into_response(),
        None => (StatusCode::NOT_FOUND, Html(public::missing())).into_response(),
    })
}
async fn public_pricing(State(app): State<App>) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    Ok(Html(public::page("Pricing", &site::pricing(&mut conn).await?)))
}
async fn public_legal(Path(page): Path<String>) -> Response {
    match site::legal(&page) {
        Some((title, body)) => Html(public::page(title, &body)).into_response(),
        None => (StatusCode::NOT_FOUND, Html(public::page("Not found", r#"<article class="report"><h1>Not found</h1><p><a href="/">Home</a></p></article>"#))).into_response(),
    }
}
async fn public_guide(Path(page): Path<String>) -> Response {
    match editorial::guide(&page) {
        Some((title, body)) => Html(public::guide_shared(&page, &title, &body)).into_response(),
        None => (StatusCode::NOT_FOUND, Html(public::page("Not found", r#"<article class="report"><h1>Not found</h1><p><a href="/">Home</a></p></article>"#))).into_response(),
    }
}
async fn public_races(State(app): State<App>) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    Ok(Html(public::page("Ocean races", &races::public_page(&mut conn).await?)))
}

async fn public_sail(State(app): State<App>) -> Result<Response, AppError> { class_list_page(&app, "sail").await }
async fn public_power(State(app): State<App>) -> Result<Response, AppError> { class_list_page(&app, "power").await }
async fn public_power_split(State(app): State<App>, Path(split): Path<String>) -> Result<Response, AppError> {
    class_list_page(&app, &format!("power/{split}")).await
}

/// /sail, /power and /power/<style>, whole, from memory (pagecache::list): rebuilt behind the visitor when over 10 minutes old
async fn class_list_page(app: &App, key: &str) -> Result<Response, AppError> {
    let html = match pagecache::list(key) {
        Some((true, x)) => Some(x),
        Some((false, x)) => { refresh_list(app.pool.clone(), key.to_string()); Some(x) }
        None => { let mut conn = app.pool.acquire().await?; build_list(&mut conn, key).await?.map(|h| pagecache::put_list(key, h)) }
    };
    Ok(match html {
        Some(h) => Html(h.to_string()).into_response(),
        None => (StatusCode::NOT_FOUND, Html(public::missing())).into_response(),
    })
}

/// One class list page; None for a power style that does not exist (never kept)
async fn build_list(conn: &mut sqlx::PgConnection, key: &str) -> anyhow::Result<Option<String>> {
    Ok(match key {
        "sail" => Some(public::page("Sailing yachts", &public::class_list(conn, "sail").await?)),
        "power" => Some(public::page("Power yachts", &public::class_list(conn, "power").await?)),
        k => match k.strip_prefix("power/") {
            Some(split) => public::power_split(conn, split).await?.map(|(title, body)| public::page(title, &body)),
            None => None,
        },
    })
}

fn refresh_list(pool: PgPool, key: String) {
    if !pagecache::claim(&key) { return; }
    tokio::spawn(async move {
        if let Ok(mut c) = pool.acquire().await {
            match build_list(&mut c, &key).await { Ok(Some(x)) => { pagecache::put_list(&key, x); } Ok(None) => {} Err(e) => eprintln!("{key}: {e:#}") }
        }
        pagecache::done(&key);
    });
}
async fn public_motor_sailors(State(app): State<App>) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    Ok(Html(public::page("Classic Motor Sailors", &public::motor_sailors(&mut conn).await?)))
}

async fn public_great_lakes(State(app): State<App>) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    Ok(Html(public::page("The Sweet Water Seas: Great Lakes Yacht Builders", &public::great_lakes(&mut conn).await?)))
}

async fn public_far_east(State(app): State<App>) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    Ok(Html(public::page("New England Style, Far East Built", &public::far_east(&mut conn).await?)))
}

async fn public_builders(State(app): State<App>, axum::extract::Query(q): axum::extract::Query<KindQ>) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    Ok(Html(public::page("Builders", &(public::crumbs("") + &directory::builders(&mut conn, q.kind.as_deref().unwrap_or("sail")).await?))))
}

async fn public_designers(State(app): State<App>) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    Ok(Html(public::page("Designers", &(public::crumbs("") + &directory::designers(&mut conn).await?))))
}

/// Curator: References tab (builder/designer facts from load_refs.sh)
async fn references_page(State(app): State<App>, headers: HeaderMap) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let body = directory::review(&mut conn).await?;
    drop(conn);
    panel_or_page(&app, &headers, body).await
}

/// Curator: accept / reject the ticked reference facts ("claim:12", "rel:7"), then redraw the tab
async fn references_bulk(State(app): State<App>, Path(decision): Path<String>, axum::Form(f): axum::Form<BulkForm>) -> Result<Html<String>, AppError> {
    let decision = check_decision(&decision)?;
    let picks = id_list(&f.ids);
    if picks.is_empty() {
        return Err(AppError(anyhow::anyhow!("tick at least one fact first")));
    }
    let reason = if decision == "rejected" { "references: rejected with a multi-select" } else { "references: accepted with a multi-select" };
    let mut tx = app.pool.begin().await?;
    decide_many(&mut tx, &picks, &decision, reason).await?;
    let page = directory::review(&mut tx).await?;
    finish(tx, app.dry_run).await?;
    Ok(Html(format!(r#"<p class="ok-msg">{} facts {}{}.</p>{page}"#, picks.len(), friendly_status(&decision).to_lowercase(),
        if app.dry_run { " (dry run: rolled back)" } else { "" })))
}

/// Curator: AIS tab (MMSI / beam / draft proposed by load_ais.sh)
async fn ais_page(State(app): State<App>, headers: HeaderMap) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let body = ais::review(&mut conn).await?;
    drop(conn);
    panel_or_page(&app, &headers, body).await
}
async fn ais_bulk(State(app): State<App>, Path(decision): Path<String>, axum::Form(f): axum::Form<BulkForm>) -> Result<Html<String>, AppError> {
    let decision = check_decision(&decision)?;
    let picks = id_list(&f.ids);
    if picks.is_empty() { return Err(AppError(anyhow::anyhow!("tick at least one fact first"))); }
    let reason = if decision == "rejected" { "ais: rejected with a multi-select" } else { "ais: accepted with a multi-select" };
    let mut tx = app.pool.begin().await?;
    decide_many(&mut tx, &picks, &decision, reason).await?;
    let page = ais::review(&mut tx).await?;
    finish(tx, app.dry_run).await?;
    Ok(Html(format!(r#"<p class="ok-msg">{} facts {}{}.</p>{page}"#, picks.len(), friendly_status(&decision).to_lowercase(),
        if app.dry_run { " (dry run: rolled back)" } else { "" })))
}

async fn public_sitemap(State(app): State<App>) -> Result<Response, AppError> {
    let kept = pagecache::sitemap();
    if !matches!(kept, Some((true, _))) { make_sitemap(app.pool.clone()); }
    let xml = match kept {
        Some((_, x)) => x,
        // the first one since a start: wait for the one being made. It is finished even if this reader gives up, so the next finds it ready
        None => {
            let mut tries = 0;
            loop {
                tokio::time::sleep(std::time::Duration::from_millis(250)).await;
                if let Some((_, x)) = pagecache::sitemap() { break x }
                tries += 1;
                if tries >= 1200 { return Err(anyhow::anyhow!("the sitemap is not ready").into()) }
                if tries % 20 == 0 { make_sitemap(app.pool.clone()); }   // the last attempt failed: another; does nothing while one is under way
            }
        }
    };
    Ok(([(axum::http::header::CONTENT_TYPE, "application/xml")], xml.to_string()).into_response())
}
/// Makes a new sitemap in the background, one at a time (kept by pagecache)
fn make_sitemap(pool: PgPool) {
    if !pagecache::claim(pagecache::SITEMAP_KEY) { return }
    tokio::spawn(async move {
        let made = async { site::sitemap(&mut *pool.acquire().await?).await }.await;
        match made { Ok(x) => pagecache::put_sitemap(x), Err(e) => eprintln!("sitemap: {e:#}") }
        pagecache::done(pagecache::SITEMAP_KEY);
    });
}
/// Every 45 minutes: a fresh Entra token from the Azure CLI (BJ's own sign-in), given to the pool for new connections.
/// If `az` fails (signed out, offline), the old token stays and the console says so in its terminal.
async fn renew_token(pool: PgPool, url: String) {
    use std::str::FromStr;
    // NALA_TOKEN_RENEW_SECS shortens the interval for testing; normally 45 minutes
    let secs = std::env::var("NALA_TOKEN_RENEW_SECS").ok().and_then(|v| v.parse().ok()).unwrap_or(45 * 60);
    let mut every = tokio::time::interval(std::time::Duration::from_secs(secs));
    every.tick().await; // the first tick fires at once; the startup token is fresh
    loop {
        every.tick().await;
        let token = match db_token().await {
            Ok(t) => t,
            Err(e) => {
                eprintln!("token renewal failed ({e}); restart if pages start failing");
                continue;
            }
        };
        match sqlx::postgres::PgConnectOptions::from_str(&url) {
            Ok(opts) => {
                pool.set_connect_options(opts.password(&token));
                println!("database token renewed");
            }
            Err(e) => eprintln!("token renewal: could not read DATABASE_URL: {e}"),
        }
    }
}

// ---------------------------------------------------------------------------
// Pages
// ---------------------------------------------------------------------------

async fn home(State(app): State<App>, axum::extract::Query(q): axum::extract::Query<ShowAll>) -> Result<Html<String>, AppError> {
    home_page_with(&app, None, q.all.is_some()).await
}

/// `?all=1` on a console list: show finished items too. By default lists show only what needs BJ (BJ Dec 1:
/// "I just need exceptions and rejections listed to hand curate").
#[derive(serde::Deserialize)]
struct ShowAll { all: Option<String> }

/// The line above a list: how many need a decision, and a link to show everything (or back to exceptions only).
fn show_all_link(path: &str, all: bool, waiting: usize, total: usize, noun: &str) -> String {
    if all {
        format!(r##"<p class="muted">Showing all {total} {noun}. <a href="{path}" hx-get="{path}" hx-target="#detail" hx-push-url="true">Show only the {waiting} that need you</a></p>"##)
    } else {
        format!(r##"<p class="muted">Showing the {waiting} {noun} that need you. <a href="{path}?all=1" hx-get="{path}?all=1" hx-target="#detail" hx-push-url="true">Show all {total}</a></p>"##)
    }
}

/// A view clicked inside the console (htmx) gets just the panel; a browser refresh or typed URL gets the
/// whole page with that panel open. So every view survives a refresh (BJ Nov 26).
async fn panel_or_page(app: &App, headers: &HeaderMap, body: String) -> Result<Html<String>, AppError> {
    if headers.contains_key("HX-Request") {
        Ok(Html(body))
    } else {
        home_page(app, Some(body)).await
    }
}

async fn group_route(State(app): State<App>, Path(id): Path<String>, headers: HeaderMap) -> Result<Html<String>, AppError> {
    let body = group(State(app.clone()), Path(id)).await?.0;
    panel_or_page(&app, &headers, body).await
}

async fn check_route(State(app): State<App>, headers: HeaderMap) -> Result<Html<String>, AppError> {
    let body = stock::strip("teak-deck-rail.jpg", esc) + &check_load(State(app.clone())).await?.0;
    panel_or_page(&app, &headers, body).await
}

/// The executive overview: the numbers that matter and what needs a decision
async fn overview(app: &App) -> Result<String> {
    let n = |sql: &'static str| async move { sqlx::query_scalar::<_, i64>(sql).fetch_one(&app.pool).await.unwrap_or(0) };
    let boats = n("SELECT count(*) FROM core.entity WHERE entity_type = 'hull' AND merged_into IS NULL").await;
    let models = n("SELECT count(*) FROM core.entity WHERE entity_type = 'design' AND merged_into IS NULL").await;
    let facts = n("SELECT count(*) FROM core.claim WHERE status IN ('proposed','disputed') AND recorded_to IS NULL").await
        + n("SELECT count(*) FROM core.relationship WHERE status IN ('proposed','disputed') AND recorded_to IS NULL").await;
    let accepted = n("SELECT count(*) FROM core.claim WHERE status = 'accepted' AND recorded_to IS NULL").await;
    let to_name = n("SELECT count(*) FROM ref.design_cluster WHERE status = 'new'").await;
    let documented = n("SELECT count(DISTINCT entity_id) FROM core.claim WHERE attribute = 'uscg_status' AND value_text = 'documented' AND status <> 'rejected'").await;
    let usm: Option<String> = sqlx::query_scalar("SELECT max(snapshot) FROM bronze.uscg_snapshot").fetch_one(&app.pool).await.unwrap_or(None);
    let cam: Option<String> = sqlx::query_scalar("SELECT max(snapshot) FROM bronze.registry_snapshot WHERE registry = 'CA-TC'").fetch_one(&app.pool).await.unwrap_or(None);
    let card = |big: String, label: &str, link: &str| format!(
        r##"<a class="card" href="{link}" hx-get="{link}" hx-target="#detail" hx-push-url="true"><span class="big">{big}</span><span>{label}</span></a>"##);
    let mut h = stock::banner("overview", "banner", esc);
    h += r#"<h2>Overview</h2><div class="cards">"#;
    h += &card(boats.to_string(), "boats on file", "/");
    h += &card(models.to_string(), "models (designs)", "/catalog");
    h += &card(accepted.to_string(), "facts verified", "/check-load");
    h += &card(documented.to_string(), "boats still documented (USCG)", "/uscg");
    h += "</div><h3>Needs your decision</h3><ul class=\"todo\">";
    let mut todo = 0;
    if facts > 0 { todo += 1; h += &format!(r##"<li><b>{facts}</b> facts to review: open a boat on the left, or use <a href="/check-load" hx-get="/check-load" hx-target="#detail" hx-push-url="true">Review queue</a> to accept clean boats in bulk.</li>"##); }
    if to_name > 0 { todo += 1; h += &format!(r##"<li><b>{to_name}</b> catalog groups to name: <a href="/catalog" hx-get="/catalog" hx-target="#detail" hx-push-url="true">Model catalog</a>.</li>"##); }
    let failing = schedules::failing(&app.pool).await;
    if failing > 0 { todo += 1; h += &format!(r##"<li><b>{failing}</b> scrapers failed their last run: <a href="/admin" hx-get="/admin" hx-target="#detail" hx-push-url="true">Admin</a>.</li>"##); }
    if todo == 0 { h += "<li>Nothing waiting. Well done.</li>"; }
    h += &format!(r##"</ul><h3>Registries</h3><p class="muted">US Coast Guard: <b>{}</b> · Transport Canada: <b>{}</b> ·
        <a href="/uscg" hx-get="/uscg" hx-target="#detail" hx-push-url="true">Registries</a></p>"##,
        usm.unwrap_or("not loaded".into()), cam.unwrap_or("not loaded".into()));
    Ok(h)
}

/// The full page; `detail` pre-fills the right side (so a browser refresh of /uscg stays on the USCG page)
async fn home_page(app: &App, detail: Option<String>) -> Result<Html<String>, AppError> {
    home_page_with(app, detail, false).await
}

/// The left list on its own: the page re-reads it after every decision, so whatever BJ has finished leaves the
/// list at once (BJ Dec 2: curated broker exceptions stayed until a refresh; must hold for every kind)
async fn nav_route(State(app): State<App>, axum::extract::Query(q): axum::extract::Query<ShowAll>) -> Result<Html<String>, AppError> {
    let (left, total) = nav_list(&app, q.all.is_some()).await?;
    Ok(Html(nav_box(&left, total, q.all.is_some())))
}

fn nav_box(left: &str, total: i64, all: bool) -> String {
    format!(r#"<div id="navlist" data-total="{total}" data-all="{}">{left}</div>"#, if all { "1" } else { "" })
}

/// `all`: list every boat, model and person on the left, not only those that need BJ. Returns (html, items waiting)
async fn nav_list(app: &App, all: bool) -> Result<(String, i64)> {
    // Boats: each candidate hull plus the listings that point at it
    // AssertSqlSafe: built only from the constant MEMBERS, never from user input
    let boats = sqlx::query(sqlx::AssertSqlSafe(format!(
        "{MEMBERS},
         -- counted once per boat in one pass (per-boat subqueries over m took 45 s on live, Dec 1)
         pc AS (SELECT m.grp, count(*) AS n FROM core.claim c JOIN m ON m.member = c.entity_id
                 WHERE c.status IN ('proposed','disputed') AND c.recorded_to IS NULL GROUP BY m.grp),
         -- cur: when BJ last decided anything on the boat (Dec 2: a boat he has been through leaves the list)
         cur AS (SELECT m.grp, max(x.decided_at) AS t
                   FROM (SELECT entity_id AS e, decided_at FROM core.claim WHERE decided_by LIKE 'curator:%' AND decided_at IS NOT NULL
                         UNION ALL
                         SELECT from_entity, decided_at FROM core.relationship WHERE decided_by LIKE 'curator:%' AND decided_at IS NOT NULL) x
                   JOIN m ON m.member = x.e GROUP BY m.grp),
         -- rej: links the loader rejected by rule (not BJ) since BJ last looked: exceptions for him to look at by hand
         pr AS (SELECT m.grp,
                       count(*) FILTER (WHERE r.status IN ('proposed','disputed')) AS n,
                       count(*) FILTER (WHERE r.status = 'rejected' AND r.decided_by LIKE 'rule:%'
                                          AND (cur.t IS NULL OR r.decided_at > cur.t)
                                          -- a rejected copy of a link that was accepted is no exception (BJ Dec 2)
                                          AND NOT EXISTS (SELECT 1 FROM core.relationship k WHERE k.from_entity = r.from_entity
                                                AND k.to_entity = r.to_entity AND k.rel_type = r.rel_type
                                                AND k.status = 'accepted' AND k.recorded_to IS NULL)) AS rej
                  FROM core.relationship r JOIN m ON m.member = r.from_entity LEFT JOIN cur ON cur.grp = m.grp
                 WHERE r.recorded_to IS NULL
                   AND (r.status IN ('proposed','disputed') OR (r.status = 'rejected' AND r.decided_by LIKE 'rule:%'))
                 GROUP BY m.grp)
         SELECT * FROM (
         SELECT h.entity_id::text, h.label, COALESCE(pc.n, 0) + COALESCE(pr.n, 0) AS pending, COALESCE(pr.rej, 0) AS rule_rejected
           FROM core.entity h LEFT JOIN pc ON pc.grp = h.entity_id LEFT JOIN pr ON pr.grp = h.entity_id
          WHERE h.entity_type = 'hull' AND h.merged_into IS NULL) b
          WHERE {} OR pending > 0 OR rule_rejected > 0
          ORDER BY rule_rejected = 0, label", if all { "true" } else { "false" }
    )))
    .fetch_all(&app.pool)
    .await?;
    // Designs and people with items waiting
    let others = sqlx::query(
        "SELECT e.entity_id::text, e.entity_type, e.label,
                (SELECT count(*) FROM core.claim c WHERE c.entity_id = e.entity_id AND c.status IN ('proposed','disputed') AND c.recorded_to IS NULL
                   -- a broker's brand and design name may differ (BJ Dec 2: not an issue), so they are no exception by themselves;
                   -- a design name that is not the class's own name still is (Sou'wester 51 called 52). ?all=1 shows every class
                   AND NOT (e.entity_type = 'design' AND c.status = 'proposed' AND c.basis = 'broker_claimed'
                            AND (c.attribute = 'brand'
                                 OR (c.attribute = 'design_name' AND lower(c.value_text) = lower(regexp_replace(e.label, ' \\(2000 on\\)$', ''))))))
              + (SELECT count(*) FROM core.relationship r WHERE r.from_entity = e.entity_id AND r.status IN ('proposed','disputed') AND r.recorded_to IS NULL) AS pending
           FROM core.entity e
          WHERE e.entity_type IN ('design','party') AND e.merged_into IS NULL
          ORDER BY e.entity_type, e.label",
    )
    .fetch_all(&app.pool)
    .await?;

    // By default only what needs BJ: something waiting, or a link the loader rejected by rule (BJ Dec 1)
    let others: Vec<_> = others.into_iter().filter(|r| all || r.get::<i64, _>(3) > 0).collect();
    let toggle = if all { r#"<p class="muted"><a href="/">Show only what needs you</a></p>"# }
                 else { r#"<p class="muted">Only boats, models and people that need you. <a href="/?all=1">Show all</a></p>"# };
    let mut left = format!("{toggle}<h2>Boats ({})</h2><ul>", boats.len());
    let mut total = 0i64;
    for r in &boats {
        let (id, label, n, rej): (String, String, i64, i64) = (r.get(0), r.get(1), r.get(2), r.get(3));
        total += n;
        left += &nav_item(&id, &label, n, rej);
    }
    if boats.is_empty() { left += "<li>None waiting.</li>"; }
    left += &format!("</ul><h2>Models &amp; people ({})</h2><ul>", others.len());
    for r in &others {
        let (id, kind, label, n): (String, String, String, i64) = (r.get(0), r.get(1), r.get(2), r.get(3));
        total += n;
        left += &nav_item(&id, &format!("{label} ({kind})"), n, 0);
    }
    if others.is_empty() { left += "<li>None waiting.</li>"; }
    left += "</ul>";
    Ok((left, total))
}

async fn home_page_with(app: &App, detail: Option<String>, all: bool) -> Result<Html<String>, AppError> {
    let (left, total) = nav_list(app, all).await?;
    let left = nav_box(&left, total, all);
    let banner = if app.dry_run {
        r#"<div class="dry">DRY RUN: decisions are rolled back, nothing is saved</div>"#
    } else {
        ""
    };
    let detail = match detail {
        Some(d) => d,
        None => overview(app).await?,
    };
    Ok(Html(format!(
        r##"<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Nala curator</title>
<!-- Back button: always a fresh page, never a saved copy that still shows finished items -->
<meta name="htmx-config" content='{{"historyCacheSize":0,"refreshOnHistoryMiss":true}}'>
<script src="https://unpkg.com/htmx.org@1.9.12" integrity="sha384-ujb1lZYygJmzgSwoxRggbCHcjc0rB2XoQrxeTUQyRjrOnlCoYta87iKBWq3EsdM2" crossorigin="anonymous"></script>
<script>
// Multi-select: tick rows (input.pick), the bar sends their ids in one request
function nalaPicked(scope) {{ return [...document.querySelectorAll(scope + " input.pick:checked")].map(c => c.value).join(","); }}
function nalaAll(box, scope) {{ document.querySelectorAll(scope + " input.pick").forEach(c => {{
  const seen = c.offsetParent !== null; c.checked = box.checked && seen; }}); nalaCount(scope); }}
function nalaCount(scope) {{ const n = document.querySelectorAll(scope + " input.pick:checked").length;
  document.querySelectorAll(scope + " .selcount").forEach(e => e.textContent = n); }}
document.addEventListener("change", e => {{ if (e.target.classList && e.target.classList.contains("pick")) {{
  const box = e.target.closest("[data-scope]"); if (box) nalaCount("#" + box.id); }} }});
// Bulk actions: always confirm, with the number of ticked rows (a wrong "Select all" can't slip through)
document.addEventListener("htmx:confirm", function (e) {{
  const b = e.detail.elt; if (!b || !b.dataset || !b.dataset.bulk) return;
  e.preventDefault();
  const n = document.querySelectorAll(b.dataset.bulk + " input.pick:checked").length;
  if (n === 0) {{ alert("Tick at least one row first."); return; }}
  if (confirm(b.textContent.trim() + ": " + n + " row" + (n === 1 ? "" : "s") + ". Go ahead?")) e.detail.issueRequest(true);
}});
// Show error messages instead of silently doing nothing (htmx skips 4xx/5xx by default)
document.addEventListener("htmx:beforeSwap", function (e) {{
  if (e.detail.xhr.status >= 400) {{ e.detail.shouldSwap = true; e.detail.isError = false; }}
}});
</script>
<style>{CSS}</style></head><body>
{banner}<header><h1><a href="/" class="home">Nala <span>Pedigree</span></a></h1>
  <span class="tabs"><a class="tab" data-tab="/" href="/">Overview</a>
  <a class="tab" data-tab="/check-load" href="/check-load" hx-get="/check-load" hx-target="#detail" hx-push-url="true">Review queue</a>
  <a class="tab" data-tab="/catalog" href="/catalog" hx-get="/catalog" hx-target="#detail" hx-push-url="true">Model catalog</a>
  <a class="tab" data-tab="/images" href="/images" hx-get="/images" hx-target="#detail" hx-push-url="true">Images</a>
  <a class="tab" data-tab="/uscg" href="/uscg" hx-get="/uscg" hx-target="#detail" hx-push-url="true">Registries</a>
  <a class="tab" data-tab="/members" href="/members" hx-get="/members" hx-target="#detail" hx-push-url="true">Membership / Products</a>
  <a class="tab" data-tab="/journal" href="/journal" hx-get="/journal" hx-target="#detail" hx-push-url="true">Journal</a>
  <a class="tab" data-tab="/references" href="/references" hx-get="/references" hx-target="#detail" hx-push-url="true">References</a>
  <a class="tab" data-tab="/ais" href="/ais" hx-get="/ais" hx-target="#detail" hx-push-url="true">AIS</a>
  <a class="tab" data-tab="/races" href="/races" hx-get="/races" hx-target="#detail" hx-push-url="true">Races</a>
  <a class="tab" data-tab="/pictures" href="/pictures" hx-get="/pictures" hx-target="#detail" hx-push-url="true">Pictures</a>
  <a class="tab" data-tab="/entry" href="/entry" hx-get="/entry" hx-target="#detail" hx-push-url="true">Add / correct</a>
  <a class="tab" data-tab="/videos" href="/videos" hx-get="/videos" hx-target="#detail" hx-push-url="true">Videos</a>
  <a class="tab" data-tab="/inquiries" href="/inquiries" hx-get="/inquiries" hx-target="#detail" hx-push-url="true">Inquiries</a>
  <a class="tab" data-tab="/permissions" href="/permissions" hx-get="/permissions" hx-target="#detail" hx-push-url="true">Permissions</a>
  <a class="tab" data-tab="/traffic" href="/traffic" hx-get="/traffic" hx-target="#detail" hx-push-url="true">Traffic</a>
  <a class="tab" data-tab="/admin" href="/admin" hx-get="/admin" hx-target="#detail" hx-push-url="true">Admin</a></span>
  <span class="muted"><span id="waiting">{total}</span> waiting · <a href="" onclick="location.reload(); return false;">refresh</a></span></header>
<main><nav id="nav"><input class="find" placeholder="Find a boat or model…" oninput="nalaFind(this.value)">{left}</nav><section id="detail">{detail}</section></main>
<script>
// Highlight the current tab and boat; keep scroll positions across a refresh (per page address)
function markActive() {{
  var p = location.pathname;
  document.querySelectorAll(".tab").forEach(function (t) {{
    var k = t.dataset.tab; t.classList.toggle("active", k === "/" ? (p === "/" || p.indexOf("/group/") === 0) : p === k);
  }});
  document.querySelectorAll("#nav li").forEach(function (li) {{
    var a = li.querySelector("a"); li.classList.toggle("current", !!a && a.getAttribute("hx-get") === p);
  }});
}}
function key() {{ return "scroll:" + location.pathname; }}
// Filter the left list as you type
function nalaFind(q) {{ q = q.toLowerCase(); document.querySelectorAll("#nav li").forEach(li => {{
  li.style.display = li.textContent.toLowerCase().includes(q) ? "" : "none"; }}); }}
// After any decision (accept, reject, merge, bulk): re-read the left list. One read for a burst of clicks;
// an answer overtaken by a newer click is dropped.
var navTimer = null, navSeq = 0;
function nalaNav() {{
  clearTimeout(navTimer);
  var seq = ++navSeq;
  navTimer = setTimeout(function () {{
    var old = document.getElementById("navlist"); if (!old) return;
    fetch("/nav" + (old.dataset.all ? "?all=1" : "")).then(function (r) {{ if (!r.ok) throw 0; return r.text(); }}).then(function (t) {{
      if (seq !== navSeq) return;
      var nav = document.getElementById("nav"), top = nav.scrollTop;
      var box = document.createElement("div"); box.innerHTML = t;
      var fresh = box.firstElementChild; if (!fresh || fresh.id !== "navlist") return;
      document.getElementById("navlist").replaceWith(fresh); htmx.process(fresh);
      document.getElementById("waiting").textContent = fresh.dataset.total;
      nalaFind(nav.querySelector(".find").value); markActive(); nav.scrollTop = top;
    }}).catch(function () {{}});
  }}, 500);
}}
document.addEventListener("htmx:afterRequest", function (e) {{
  if (e.detail.xhr.status < 400 && e.detail.xhr.status >= 200 && e.detail.requestConfig.verb === "post") nalaNav();
}});
window.addEventListener("beforeunload", function () {{
  try {{ sessionStorage.setItem(key(), JSON.stringify({{
    d: document.getElementById("detail").scrollTop, n: document.getElementById("nav").scrollTop, w: window.scrollY }})); }} catch (e) {{}}
}});
document.addEventListener("DOMContentLoaded", function () {{
  markActive();
  try {{
    var s = JSON.parse(sessionStorage.getItem(key()) || "null");
    if (s) {{ document.getElementById("detail").scrollTop = s.d; document.getElementById("nav").scrollTop = s.n; window.scrollTo(0, s.w); }}
  }} catch (e) {{}}
}});
document.addEventListener("htmx:afterSettle", markActive);
document.addEventListener("htmx:pushedIntoHistory", markActive);
document.addEventListener("htmx:historyRestore", markActive);
// A new view in the panel starts at its top (results of buttons inside a view do not move you)
document.addEventListener("htmx:afterSwap", function (e) {{
  if (e.detail.target.id === "detail") {{ e.detail.target.scrollTop = 0; if (window.innerWidth < 700) window.scrollTo(0, 0); }}
}});
</script>
</body></html>"##
    )))
}

/// The action bar for a multi-select list. `scope` is the id of the element holding the rows;
/// each button is (label, url, css class, confirm text). Extra form values go in `extra` (JSON fields, no braces).
/// Accept / reject many ticked facts ("claim:12", "rel:7") in ONE round trip each for claims and relationships
/// (one call per fact took ~2 minutes for 800 facts to Azure). Accepting still goes through core.decide_claim.
async fn decide_many(tx: &mut sqlx::PgConnection, picks: &[String], decision: &str, reason: &str) -> anyhow::Result<()> {
    let ids = |want: &str| -> Vec<i64> { picks.iter().filter_map(|p| p.split_once(':'))
        .filter(|(k, _)| *k == want).filter_map(|(_, id)| id.parse().ok()).collect() };
    let (claims, rels) = (ids("claim"), ids("rel"));
    if !claims.is_empty() {
        sqlx::query("SELECT core.decide_claim(id, $2, $3, $4) FROM unnest($1::bigint[]) WITH ORDINALITY AS t(id, n) ORDER BY n")
            .bind(&claims).bind(decision).bind(curators::who()).bind(reason).execute(&mut *tx).await?;
    }
    if !rels.is_empty() {
        sqlx::query("UPDATE core.relationship SET status = $2, decided_by = $3, decided_at = clock_timestamp(), decision_reason = $4
                      WHERE rel_id = ANY($1) AND recorded_to IS NULL")
            .bind(&rels).bind(decision).bind(curators::who()).bind(reason).execute(&mut *tx).await?;
    }
    Ok(())
}

pub fn bulk_bar(scope: &str, buttons: &[(&str, String, &str, &str)], extra: &str) -> String {
    let mut h = format!(
        r##"<div class="bulkbar"><label><input type="checkbox" onclick="nalaAll(this, '#{scope}')"> Select all</label>
        <span class="muted"><b class="selcount">0</b> selected</span>"##);
    for (label, url, class, _confirm) in buttons {
        // data-bulk: the page script asks "<label>: N rows. Go ahead?" before anything is sent
        // while it runs: buttons greyed out and a bobbing boat with "Working…" (BJ: big accepts gave no feedback)
        h += &format!(
            r##" <button class="{class}" hx-post="{url}" hx-target="#detail" hx-vals='js:{{ids: nalaPicked("#{scope}"){extra}}}'
                 hx-confirm="bulk" data-bulk="#{scope}" hx-indicator="#{scope}-busy" hx-disabled-elt="this">{label}</button>"##);
    }
    h + &format!(r#" <span id="{scope}-busy" class="htmx-indicator busy-boat"><span class="boat">⛵</span> Working… saving your choices, big batches take a minute. Don't click again.</span></div>"#)
}

/// Fact names as people say them
pub fn friendly(attr: &str) -> String {
    if let Some(x) = report::SAIL_FIGURES.iter().find(|x| x.0 == attr) { return x.1.to_string() }
    let s = match attr {
        "loa_ft" => "Length overall", "lwl_ft" => "Waterline length", "beam_ft" => "Beam", "draft_max_ft" => "Draft",
        "draft_min_ft" => "Draft (board up)", "ballast_lb" => "Ballast", "displacement_lb" => "Displacement",
        "year_built" => "Year built", "name" => "Boat name", "former_name" => "Former name", "hull_material" => "Hull material",
        "official_number" => "USCG official number", "hin" => "HIN", "hull_no" => "Builder's hull number", "call_sign" => "Radio call sign",
        "home_port" => "Hailing port", "owner_type" => "Owner type", "uscg_status" => "Coast Guard status",
        "registration" => "Registration", "flag_state" => "Flag", "ask_price" => "Asking price", "listing_status" => "Listing status",
        "listing_url" => "Listing page", "location" => "Location", "platform_listing_id" => "Listing ID", "party_name" => "Name",
        "party_kind" => "Kind", "party_role" => "Role", "website" => "Website",
        "instance_of_design" => "Model", "hull_built_by" => "Builder", "listed_by" => "Listed by", "listing_of" => "Listing of",
        "designed" => "Designed", "built_by" => "Built by", "same_as_candidate" => "Possibly the same as",
        other => return other.replace('_', " "),
    };
    s.to_string()
}

/// Status words for people: proposed -> To review
pub fn friendly_status(s: &str) -> &'static str {
    match s {
        "proposed" => "To review", "accepted" => "Accepted", "rejected" => "Rejected", "disputed" => "Disputed",
        "superseded" => "Replaced", _ => "Other",
    }
}

/// One row of the left list: `n` facts waiting, `rej` links the loader rejected by rule (shown as "n rejected")
fn nav_item(id: &str, label: &str, n: i64, rej: i64) -> String {
    let cls = if n == 0 && rej == 0 { " class=\"done\"" } else { "" };
    let rej = if rej > 0 { format!(r#" <small class="err">{rej} rejected</small>"#) } else { String::new() };
    format!(
        r##"<li{cls}><a href="#" hx-get="/group/{id}" hx-target="#detail" hx-push-url="true">{}</a> <b>{n}</b>{rej}</li>"##,
        esc(label)
    )
}

const TABLE_HEAD: &str =
    "<table><tr><th></th><th>Fact</th><th>Value</th><th>About</th><th>Source</th><th>Status</th><th></th></tr>";

/// One boat (or design/person): every current claim and relationship, waiting ones first
async fn group(State(app): State<App>, Path(id): Path<String>) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let title: String = sqlx::query("SELECT label FROM core.entity WHERE entity_id = $1::uuid")
        .bind(&id)
        .fetch_one(&mut *conn)
        .await?
        .get(0);
    let is_hull: bool = sqlx::query_scalar("SELECT entity_type = 'hull' FROM core.entity WHERE entity_id = $1::uuid")
        .bind(&id).fetch_one(&mut *conn).await?;
    let report_link = if is_hull {
        format!(r#"<a class="btn" href="/report/{id}" target="_blank">Pedigree report</a> "#)
    } else {
        String::new()
    };
    let rows = items_in(&mut conn, &id).await?;
    let waiting = rows.iter().filter(|r| r.status == "proposed" || r.status == "disputed").count();
    let ruled = rows.iter().filter(|r| r.by_rule).count();
    let report_link = if ruled == 0 { report_link } else {
        format!(r##"{report_link}<button class="no" hx-post="/group/{id}/clear-rejected" hx-target="#detail">Clear {ruled} rejected: keep off her pages</button> "##) };
    let bar = bulk_bar("facts", &[
        ("Accept selected", "/facts-bulk/accepted".into(), "ok", ""),
        ("Reject selected", "/facts-bulk/rejected".into(), "no", "Reject the selected facts?"),
    ], &format!(r#", group: "{id}""#));
    let mut html = format!(
        r##"<h2>{}</h2><p class="muted">{waiting} facts to review · {} on file</p>
        <p>{report_link}<button class="ok" hx-post="/group/{id}/accept-all" hx-target="#detail"
            hx-confirm="Accept every waiting fact for this boat?">Accept all waiting</button></p>
        <div id="facts" data-scope>{bar}{TABLE_HEAD}"##,
        esc(&title), rows.len()
    );
    for r in rows {
        html += &r.render();
    }
    html += "</table></div>";
    Ok(Html(html))
}

// ---------------------------------------------------------------------------
// Decisions
// ---------------------------------------------------------------------------

async fn decide_claim(
    State(app): State<App>,
    Path((id, decision)): Path<(i64, String)>,
    headers: HeaderMap,
) -> Result<Html<String>, AppError> {
    let decision = check_decision(&decision)?;
    let reason = reason(&headers, &decision);
    let mut tx = app.pool.begin().await?;
    sqlx::query("SELECT core.decide_claim($1, $2, $3, $4)")
        .bind(id)
        .bind(&decision)
        .bind(curators::who())
        .bind(reason)
        .execute(&mut *tx)
        .await?;
    let row = one_item(&mut tx, "claim", id).await?;
    finish(tx, app.dry_run).await?;
    Ok(Html(row.render()))
}

async fn decide_rel(
    State(app): State<App>,
    Path((id, decision)): Path<(i64, String)>,
    headers: HeaderMap,
) -> Result<Html<String>, AppError> {
    let decision = check_decision(&decision)?;
    let reason = reason(&headers, &decision);
    let mut tx = app.pool.begin().await?;
    sqlx::query(
        "UPDATE core.relationship SET status = $2, decided_by = $3, decided_at = clock_timestamp(), decision_reason = $4
          WHERE rel_id = $1 AND recorded_to IS NULL",
    )
    .bind(id)
    .bind(&decision)
    .bind(curators::who())
    .bind(reason)
    .execute(&mut *tx)
    .await?;
    let row = one_item(&mut tx, "relationship", id).await?;
    finish(tx, app.dry_run).await?;
    Ok(Html(row.render()))
}

/// Confirm every rule rejection of a boat (and its listings): rejected by the curator now, so the boat leaves the list
async fn clear_rejected(State(app): State<App>, Path(id): Path<String>) -> Result<Html<String>, AppError> {
    let mut tx = app.pool.begin().await?;
    let picks: Vec<String> = items_in(&mut tx, &id).await?.iter().filter(|i| i.by_rule).map(|i| format!("rel:{}", i.id)).collect();
    decide_many(&mut tx, &picks, "rejected", "rule rejection confirmed in console").await?;
    finish(tx, app.dry_run).await?;
    let body = group(State(app.clone()), Path(id)).await?.0;
    Ok(Html(format!(r#"<p class="ok-msg">{} rejection{} cleared{}.</p>{body}"#, picks.len(), if picks.len() == 1 { "" } else { "s" },
        if app.dry_run { " (dry run: rolled back)" } else { "" })))
}

async fn accept_all(State(app): State<App>, Path(id): Path<String>) -> Result<Html<String>, AppError> {
    let mut tx = app.pool.begin().await?;
    let n = accept_boat(&mut tx, &id, "accepted with the whole boat").await?;
    let rows = items_in(&mut tx, &id).await?;
    finish(tx, app.dry_run).await?;
    let mut html = format!(
        "<h2>Accepted {n} items{}</h2>{TABLE_HEAD}",
        if app.dry_run { " (dry run: rolled back)" } else { "" }
    );
    for r in rows {
        html += &r.render();
    }
    html += "</table>";
    Ok(Html(html))
}

/// Accept every waiting fact and link of one boat (and its listings); returns how many
async fn accept_boat(tx: &mut sqlx::PgConnection, id: &str, reason: &str) -> Result<i64> {
    let mut n = 0;
    for it in items_in(&mut *tx, id).await? {
        if it.status != "proposed" && it.status != "disputed" {
            continue;
        }
        if it.kind == "claim" {
            sqlx::query("SELECT core.decide_claim($1, 'accepted', $2, $3)")
                .bind(it.id).bind(curators::who()).bind(reason)
                .execute(&mut *tx).await?;
        } else {
            sqlx::query(
                "UPDATE core.relationship SET status = 'accepted', decided_by = $2, decided_at = clock_timestamp(),
                        decision_reason = $3 WHERE rel_id = $1 AND recorded_to IS NULL",
            )
            .bind(it.id).bind(curators::who()).bind(reason)
            .execute(&mut *tx).await?;
        }
        n += 1;
    }
    Ok(n)
}

/// Review queue: accept everything waiting on the ticked flagged boats (BJ Dec 1: decide from the summary, tick, commit all ticked)
async fn flagged_bulk(State(app): State<App>, axum::Form(f): axum::Form<BulkForm>) -> Result<Html<String>, AppError> {
    let ids: Vec<&str> = f.ids.split(',').map(str::trim).filter(|s| uuid_like(s)).collect();
    let mut tx = app.pool.begin().await?;
    let mut n = 0;
    for id in &ids {
        n += accept_boat(&mut tx, id, "accepted from the review queue (flag reviewed)").await?;
    }
    finish(tx, app.dry_run).await?;
    let msg = format!(r#"<p class="ok-msg">Accepted {n} facts on {} boat{}{}.</p>"#, ids.len(), if ids.len() == 1 { "" } else { "s" }, if app.dry_run { " (dry run: rolled back)" } else { "" });
    Ok(Html(msg + &check_load(State(app)).await?.0))
}

fn uuid_like(s: &str) -> bool {
    s.len() == 36 && s.chars().all(|c| c.is_ascii_hexdigit() || c == '-')
}

/// Initial bulk loads that may be accepted in bulk after the consistency check (decision 50)
const LOADERS: [&str; 9] = ["extractor:hinckley-v1", "extractor:wellington-v1", "extractor:uscg-fleet-v1", "extractor:canada-v1", "extractor:curtisstokes-v1", "extractor:knot10-v1", "extractor:crusader-v1", "extractor:northpoint-v1", "extractor:norton-v1"];

/// Pedigree Report: a full page for one boat (decision 44 demo)
async fn report_page(State(app): State<App>, Path(id): Path<String>) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let body = report::render(&mut conn, &id).await? + &races::dossier_section(&mut conn, &id).await?;
    Ok(Html(format!(
        r#"<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Pedigree report</title><style>{CSS}{}</style></head><body><main style="display:block;padding:0 24px 40px">{body}</main></body></html>"#,
        report::REPORT_CSS
    )))
}

/// Class Profile: one model and its fleet, linking to each hull's dossier
async fn class_page(State(app): State<App>, Path(id): Path<String>) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let body = class::render(&mut conn, &id).await?;
    Ok(Html(format!(
        r#"<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Class profile</title><style>{CSS}{}</style></head><body><main style="display:block;padding:0 24px 40px">{body}</main></body></html>"#,
        report::REPORT_CSS
    )))
}

/// Merge a duplicate hull into the one BJ keeps (core.merge_entity, migration 20). Then show the check again.
async fn merge(State(app): State<App>, Path((dup, into)): Path<(String, String)>) -> Result<Html<String>, AppError> {
    let mut tx = app.pool.begin().await?;
    let r: sqlx::types::JsonValue = sqlx::query_scalar(
        "SELECT core.merge_entity($1::uuid, $2::uuid, $3, 'same boat listed by two brokers (console)')")
        .bind(&dup).bind(&into).bind(curators::who())
        .fetch_one(&mut *tx).await?;
    finish(tx, app.dry_run).await?;
    let done = format!(
        r#"<p class="ok-msg">{}Kept <b>{}</b>; merged <b>{}</b> into it: {} facts and {} links moved, {} already there{}.</p>"#,
        if app.dry_run { "DRY RUN (rolled back): " } else { "" },
        esc(r["kept"].as_str().unwrap_or("")), esc(r["merged"].as_str().unwrap_or("")),
        r["claims_moved"], r["relationships_moved"], r["already_there"],
        if r["to_review"].as_i64().unwrap_or(0) > 0 { format!(", {} to settle by hand", r["to_review"]) } else { String::new() });
    let rest = check_load(State(app)).await?;
    Ok(Html(done + &rest.0))
}

/// Design catalog (decision 57): name each registry size group and mark it sail / power / skip
async fn catalog_page(State(app): State<App>, axum::extract::Query(q): axum::extract::Query<ShowAll>, headers: HeaderMap) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let body = stock::strip("navahoe-emerald-1897-johnston.jpg", esc) + &catalog::page(&mut conn, esc, q.all.is_some()).await?;
    drop(conn);
    panel_or_page(&app, &headers, body).await
}

#[derive(serde::Deserialize)]
struct CatalogForm {
    name: Option<String>,
    year: Option<String>,
}

async fn catalog_decide(
    State(app): State<App>,
    Path((id, decision)): Path<(i64, String)>,
    axum::Form(form): axum::Form<CatalogForm>,
) -> Result<Html<String>, AppError> {
    let mut tx = app.pool.begin().await?;
    if decision == "split" {
        let year: i32 = form.year.as_deref().unwrap_or("").trim().parse()
            .map_err(|_| AppError(anyhow::anyhow!("type a build year to split at, e.g. 1990")))?;
        catalog::split(&mut tx, id, year, &curators::who()).await?;
        let mut page = catalog::page(&mut tx, esc, false).await?;
        finish(tx, app.dry_run).await?;
        page.insert_str(0, &format!(r#"<p class="ok-msg">Split at {year}. Press <b>Refresh catalog</b> to recount both halves.</p>"#));
        return Ok(Html(page));
    }
    let row = catalog::decide(&mut tx, id, &decision, form.name, &curators::who()).await?;
    let html = catalog::row_html(&row, esc);
    finish(tx, app.dry_run).await?;
    Ok(Html(html))
}

#[derive(serde::Deserialize)]
struct PowerForm {
    name: String,
    kind: Option<String>,
    note: Option<String>,
}

/// BJ edits the power list (skipped everywhere); answers with the refreshed list
async fn power_add(State(app): State<App>, axum::Form(f): axum::Form<PowerForm>) -> Result<Html<String>, AppError> {
    let mut tx = app.pool.begin().await?;
    catalog::power_add(&mut tx, &f.name, f.kind.as_deref().unwrap_or("brand"), f.note).await?;
    let html = catalog::power_list(&mut tx, esc).await?;
    finish(tx, app.dry_run).await?;
    Ok(Html(html))
}

async fn power_remove(State(app): State<App>, axum::Form(f): axum::Form<PowerForm>) -> Result<Html<String>, AppError> {
    let mut tx = app.pool.begin().await?;
    catalog::power_remove(&mut tx, &f.name).await?;
    let html = catalog::power_list(&mut tx, esc).await?;
    finish(tx, app.dry_run).await?;
    Ok(Html(html))
}

#[derive(serde::Deserialize)]
struct BulkForm {
    /// comma-separated ids of the ticked rows
    ids: String,
    /// the boat whose facts are shown (facts screen only), to redraw it afterwards
    group: Option<String>,
}

fn id_list(s: &str) -> Vec<String> {
    s.split(',').map(|x| x.trim().to_string()).filter(|x| !x.is_empty()).collect()
}

/// Multi-select on the Model catalog: Sail / Power / Skip / Undo for every ticked group
async fn catalog_bulk(State(app): State<App>, Path(decision): Path<String>, axum::Form(f): axum::Form<BulkForm>) -> Result<Html<String>, AppError> {
    let ids: Vec<i64> = id_list(&f.ids).iter().filter_map(|x| x.parse().ok()).collect();
    if ids.is_empty() {
        return Err(AppError(anyhow::anyhow!("tick at least one row first")));
    }
    let mut tx = app.pool.begin().await?;
    let n = catalog::decide_many(&mut tx, &ids, &decision, &curators::who()).await?;
    let held = ids.len() - n;
    let page = catalog::page(&mut tx, esc, false).await?;
    finish(tx, app.dry_run).await?;
    let word = match decision.as_str() { "sail" => "Sail", "power" => "Power", "skip" => "Skip", _ => "undecided" };
    let note = if held > 0 { format!(r#"<p class="err">{held} not marked: under 35 ft and not exempt (Morris rule / exception list).</p>"#) } else { String::new() };
    Ok(Html(format!(r#"<p class="ok-msg">{n} groups marked {word}{}.</p>{note}{page}"#, if app.dry_run { " (dry run: rolled back)" } else { "" })))
}

/// Multi-select on a boat's facts: Accept / Reject every ticked fact ("claim:12", "rel:7")
async fn facts_bulk(State(app): State<App>, Path(decision): Path<String>, axum::Form(f): axum::Form<BulkForm>) -> Result<Html<String>, AppError> {
    let decision = check_decision(&decision)?;
    let picks = id_list(&f.ids);
    if picks.is_empty() {
        return Err(AppError(anyhow::anyhow!("tick at least one fact first")));
    }
    let reason = if decision == "rejected" { "rejected with a multi-select" } else { "accepted with a multi-select" };
    let mut tx = app.pool.begin().await?;
    decide_many(&mut tx, &picks, &decision, reason).await?;
    finish(tx, app.dry_run).await?;
    match f.group {
        Some(g) => {
            let body = group(State(app.clone()), Path(g)).await?.0;
            Ok(Html(format!(r#"<p class="ok-msg">{} facts {}{}.</p>{body}"#, picks.len(), decision,
                if app.dry_run { " (dry run: rolled back)" } else { "" })))
        }
        None => Ok(Html(format!("<p class=\"ok-msg\">{} facts {decision}.</p>", picks.len()))),
    }
}

/// Multi-select on the power list: remove every ticked name
async fn power_bulk_remove(State(app): State<App>, axum::Form(f): axum::Form<BulkForm>) -> Result<Html<String>, AppError> {
    let mut tx = app.pool.begin().await?;
    for name in id_list(&f.ids) {
        catalog::power_remove(&mut tx, &name).await?;
    }
    let html = catalog::page(&mut tx, esc, false).await?;
    finish(tx, app.dry_run).await?;
    Ok(Html(html))
}

/// Images (migration 26): approve freely licensed sister-ship images
async fn images_page(State(app): State<App>, axum::extract::Query(q): axum::extract::Query<ShowAll>, headers: HeaderMap) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let body = stock::strip("moonbeam-of-fife-2009.jpg", esc) + &images::page(&mut conn, esc, q.all.is_some()).await?;
    drop(conn);
    panel_or_page(&app, &headers, body).await
}

/// Members tab (migration 34): products, Stripe connection, sales
async fn members_page(State(app): State<App>, headers: HeaderMap) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let body = stock::strip("skipper-crew-foredeck.jpg", esc) + &stripe::page(&mut conn).await?;
    drop(conn);
    panel_or_page(&app, &headers, body).await
}

#[derive(serde::Deserialize)]
struct BuyForm { email: String, hull: Option<String> }

/// Hand a buyer to Stripe Checkout (or show the stub while Stripe is not connected)
async fn buy(State(app): State<App>, Path(product): Path<String>, axum::extract::Query(f): axum::extract::Query<BuyForm>, headers: HeaderMap)
    -> Result<Response, AppError> {
    let hull = f.hull.as_deref().filter(|h| !h.is_empty());
    // Public site, before member sign-in (PLATFORM_REVIEW gap 4): only the listed products, and a dossier only for a chosen boat
    if app.public && (!site::PUBLIC_PRODUCTS.contains(&product.as_str()) || (site::needs_hull(&product) && hull.is_none())) {
        return Ok((StatusCode::NOT_FOUND, Html(public::page("Not available", &site::not_open()))).into_response());
    }
    let mut tx = app.pool.begin().await?;
    let out = stripe::checkout(&mut tx, &product, f.email.trim(), hull).await?;
    finish(tx, app.dry_run).await?;
    match out {
        stripe::Outcome::Redirect(url) => Ok(axum::response::Redirect::to(&url).into_response()),
        // the sparse-dossier message is meant for buyers; the "not connected" developer stub is not
        stripe::Outcome::Stub(html) if app.public && html.contains("Not enough on file") =>
            Ok(Html(public::page("Checkout", &format!(r#"<article class="report">{html}</article>"#))).into_response()),
        stripe::Outcome::Stub(_) if app.public => Ok(Html(public::page("Checkout", &site::not_open())).into_response()),
        stripe::Outcome::Stub(html) => Ok(panel_or_page(&app, &headers, html).await?.into_response()),
    }
}

/// Stripe's signed notice that a payment completed
async fn stripe_webhook(State(app): State<App>, headers: HeaderMap, body: axum::body::Bytes) -> Result<String, AppError> {
    let sig = headers.get("stripe-signature").and_then(|v| v.to_str().ok()).unwrap_or("");
    let mut tx = app.pool.begin().await?;
    let msg = stripe::webhook(&mut tx, sig, &body).await?;
    finish(tx, app.dry_run).await?;
    Ok(msg)
}

/// Background artwork from the credit list (decision 72)
/// The plain AIS map's sea and land (Natural Earth 1:10m land and big lakes, public domain), stored gzipped (BJ Dec 28 2026)
async fn map_land() -> Response {
    const GZ: &[u8] = include_bytes!("../static/map/land.json.gz");
    ([(axum::http::header::CONTENT_TYPE, "application/json"), (axum::http::header::CONTENT_ENCODING, "gzip"),
      (axum::http::header::CACHE_CONTROL, "public, max-age=604800")], GZ).into_response()
}

async fn stock_file(Path(name): Path<String>, headers: HeaderMap) -> Result<Response, AppError> {
    use axum::http::{header, StatusCode};
    let bytes = stock::file(&name)?;
    let mime = if name.ends_with(".mp4") { "video/mp4" } else if name.ends_with(".png") { "image/png" } else { "image/jpeg" };
    // films (BJ Dec 30 2026, MAME under sail): Safari and phones only play a video when the server answers byte ranges
    let range = headers.get(header::RANGE).and_then(|v| v.to_str().ok()).and_then(|r| r.strip_prefix("bytes="))
        .and_then(|r| r.split_once('-')).and_then(|(a, b)| {
            let n = bytes.len();
            let (start, end) = if a.is_empty() { let k: usize = b.parse().ok()?; (n.saturating_sub(k), n.checked_sub(1)?) }
                               else { let s: usize = a.parse().ok()?; (s, if b.is_empty() { n.checked_sub(1)? } else { b.parse::<usize>().ok()?.min(n.checked_sub(1)?) }) };
            (start <= end && end < n).then_some((start, end))
        });
    if let Some((start, end)) = range {
        let total = bytes.len();
        return Ok((StatusCode::PARTIAL_CONTENT, [(header::CONTENT_TYPE, mime.to_string()), (header::ACCEPT_RANGES, "bytes".to_string()),
            (header::CONTENT_RANGE, format!("bytes {start}-{end}/{total}")), (header::CACHE_CONTROL, "max-age=86400".to_string())],
            bytes[start..=end].to_vec()).into_response());
    }
    Ok(([(header::CONTENT_TYPE, mime), (header::ACCEPT_RANGES, "bytes"), (header::CACHE_CONTROL, "max-age=86400")], bytes).into_response())
}

async fn image_file(State(app): State<App>, Path(id): Path<i64>) -> Result<Response, AppError> {
    let mut conn = app.pool.acquire().await?;
    let (mime, bytes) = images::file(&mut conn, id, !app.public).await?;
    Ok(([(axum::http::header::CONTENT_TYPE, mime), (axum::http::header::CACHE_CONTROL, "public, max-age=86400".to_string())], bytes).into_response())
}

async fn images_bulk(State(app): State<App>, Path(decision): Path<String>, axum::Form(f): axum::Form<BulkForm>) -> Result<Html<String>, AppError> {
    let ids: Vec<i64> = id_list(&f.ids).iter().filter_map(|x| x.parse().ok()).collect();
    if ids.is_empty() {
        return Err(AppError(anyhow::anyhow!("tick at least one image first")));
    }
    let mut tx = app.pool.begin().await?;
    let n = images::decide(&mut tx, &ids, &decision, &curators::who()).await?;
    let page = images::page(&mut tx, esc, false).await?;
    finish(tx, app.dry_run).await?;
    Ok(Html(format!(r#"<p class="ok-msg">{n} images {}{}.</p>{page}"#, friendly_status(&decision).to_lowercase(),
        if app.dry_run { " (dry run: rolled back)" } else { "" })))
}

/// USCG monthly file: steps, status, and buttons that run the collector (decision 53)
async fn races_page(State(app): State<App>, headers: HeaderMap) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let body = races::console_page(&mut conn).await?;
    drop(conn);
    panel_or_page(&app, &headers, body).await
}
/// A problem with a hand entry: shown above the form, which keeps what was typed; nothing is saved
fn entry_problem(e: &anyhow::Error) -> Response {
    ([("HX-Retarget", "#entry-err"), ("HX-Reswap", "innerHTML show:window:top")],
     Html(format!(r#"<p class="err">Not saved: {}</p>"#, esc(&e.to_string())))).into_response()
}
async fn pictures_page(State(app): State<App>, headers: HeaderMap) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let body = pictures::home(&mut conn).await?;
    drop(conn);
    panel_or_page(&app, &headers, body).await
}
#[derive(serde::Deserialize)]
struct PicClass { #[serde(default)] class: String }
async fn pictures_open(State(app): State<App>, headers: HeaderMap, axum::extract::Query(q): axum::extract::Query<PicClass>) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let body = pictures::find(&mut conn, &q.class).await?;
    drop(conn);
    panel_or_page(&app, &headers, body).await
}
async fn pictures_class(State(app): State<App>, Path(design): Path<String>, headers: HeaderMap) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let body = pictures::page(&mut conn, &design, "").await?;
    drop(conn);
    panel_or_page(&app, &headers, body).await
}
async fn pictures_upload(State(app): State<App>, Path(design): Path<String>, mut form: axum::extract::Multipart) -> Result<Response, AppError> {
    let (mut f, mut bytes) = (entry::Form::new(), Vec::new());
    let refuse = |m: String| (StatusCode::UNPROCESSABLE_ENTITY, m).into_response();
    loop {
        let field = match form.next_field().await { Ok(Some(x)) => x, Ok(None) => break, Err(_) => return Ok(refuse("That picture is too big (8 MB at most).".into())) };
        let name = field.name().unwrap_or("").to_string();
        if name == "photo" { match field.bytes().await { Ok(b) => bytes = b.to_vec(), Err(_) => return Ok(refuse("That picture is too big (8 MB at most).".into())) } }
        else { f.insert(name, field.text().await.unwrap_or_default()); }
    }
    let mut tx = app.pool.begin().await?;
    if let Err(e) = pictures::upload(&mut tx, &design, &f, &bytes).await { return Ok(refuse(format!("Not saved: {e}"))) }
    finish(tx, app.dry_run).await?;
    Ok("saved".into_response())
}
async fn pictures_act(State(app): State<App>, Path((id, action)): Path<(i64, String)>, axum::Form(f): axum::Form<entry::Form>) -> Result<Response, AppError> {
    let mut tx = app.pool.begin().await?;
    let h = match pictures::act(&mut tx, id, &action, &f).await { Ok(h) => h, Err(e) => return Ok(([("HX-Retarget", "#pic-err"), ("HX-Reswap", "innerHTML show:window:top")],
        Html(format!(r#"<p class="err">Not saved: {}</p>"#, esc(&e.to_string())))).into_response()) };
    finish(tx, app.dry_run).await?;
    Ok(Html(h).into_response())
}
async fn entry_page(State(app): State<App>, headers: HeaderMap) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let body = entry::home(&mut conn, "").await?;
    drop(conn);
    panel_or_page(&app, &headers, body).await
}
#[derive(serde::Deserialize)]
struct FindQ { #[serde(default)] q: String }
async fn entry_find(State(app): State<App>, axum::extract::Query(f): axum::extract::Query<FindQ>) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    Ok(Html(entry::find(&mut conn, &f.q).await?))
}
async fn entry_edit(State(app): State<App>, Path(id): Path<String>, headers: HeaderMap) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let body = entry::edit(&mut conn, &id, "").await?;
    drop(conn);
    panel_or_page(&app, &headers, body).await
}
async fn entry_new(State(app): State<App>, Path(kind): Path<String>, axum::Form(f): axum::Form<entry::Form>) -> Result<Response, AppError> {
    let mut tx = app.pool.begin().await?;
    let h = match entry::create(&mut tx, &kind, &f).await { Ok(h) => h, Err(e) => return Ok(entry_problem(&e)) };
    finish(tx, app.dry_run).await?;
    Ok(Html(h).into_response())
}
async fn entry_save(State(app): State<App>, Path(id): Path<String>, axum::Form(f): axum::Form<entry::Form>) -> Result<Response, AppError> {
    let mut tx = app.pool.begin().await?;
    let h = match entry::save(&mut tx, &id, &f).await { Ok(h) => h, Err(e) => return Ok(entry_problem(&e)) };
    finish(tx, app.dry_run).await?;
    Ok(Html(h).into_response())
}
async fn entry_link(State(app): State<App>, Path(id): Path<String>, axum::Form(f): axum::Form<entry::Form>) -> Result<Response, AppError> {
    let mut tx = app.pool.begin().await?;
    let h = match entry::add_link(&mut tx, &id, &f).await { Ok(h) => h, Err(e) => return Ok(entry_problem(&e)) };
    finish(tx, app.dry_run).await?;
    Ok(Html(h).into_response())
}
async fn entry_unlink(State(app): State<App>, Path((id, rel)): Path<(String, i64)>) -> Result<Response, AppError> {
    let mut tx = app.pool.begin().await?;
    let h = match entry::unlink(&mut tx, &id, rel).await { Ok(h) => h, Err(e) => return Ok(entry_problem(&e)) };
    finish(tx, app.dry_run).await?;
    Ok(Html(h).into_response())
}
/// Pages are asked for again each visit, never shown from an old browser copy after a release (BJ, Dec 3). Pictures keep theirs.
/// Public pages on the way out: their canonical address and structured data (public::seo_head). Only finished HTML pages of the
/// public site that answered 200 to a GET; everything else passes through untouched.
async fn seo_pages(req: axum::extract::Request, next: axum::middleware::Next) -> Response {
    use axum::http::header::{CONTENT_LENGTH, CONTENT_TYPE};
    let get = req.method() == axum::http::Method::GET;
    let (path, query) = (req.uri().path().to_string(), req.uri().query().map(str::to_string));
    let res = next.run(req).await;
    let html = res.headers().get(CONTENT_TYPE).and_then(|v| v.to_str().ok()).is_some_and(|v| v.starts_with("text/html"));
    if !get || !html || res.status() != StatusCode::OK { return res }
    let (mut parts, body) = res.into_parts();
    let Ok(bytes) = axum::body::to_bytes(body, 64 * 1024 * 1024).await else { return (StatusCode::INTERNAL_SERVER_ERROR, "page too large").into_response() };
    let out = match std::str::from_utf8(&bytes) { Ok(s) => public::seo_head(s, &path, query.as_deref()).into_bytes(), Err(_) => bytes.to_vec() };
    parts.headers.remove(CONTENT_LENGTH);
    Response::from_parts(parts, axum::body::Body::from(out))
}

/// BJ Jan 2 2027: www.yachtpedigree.com answered every page as well as yachtpedigree.com, so Google saw the site twice.
/// www now sends a permanent redirect to the same page at the one address the canonical tags already name.
async fn one_address(req: axum::extract::Request, next: axum::middleware::Next) -> Response {
    let host = req.headers().get(axum::http::header::HOST).and_then(|v| v.to_str().ok()).unwrap_or("").to_ascii_lowercase();
    let base = crate::stripe::public_url();
    let page = matches!(*req.method(), axum::http::Method::GET | axum::http::Method::HEAD);   // never a POST: a Stripe notice sent to www still arrives
    if let Some(bare) = host.strip_prefix("www.").filter(|_| page) {
        if base.trim_end_matches('/').ends_with(&format!("//{bare}")) {
            let rest = req.uri().path_and_query().map(|p| p.as_str().to_string()).unwrap_or_else(|| "/".into());
            return (StatusCode::MOVED_PERMANENTLY, [(axum::http::header::LOCATION, format!("{}{rest}", base.trim_end_matches('/')))]).into_response();
        }
    }
    next.run(req).await
}

async fn fresh_pages(req: axum::extract::Request, next: axum::middleware::Next) -> Response {
    use axum::http::header::{CACHE_CONTROL, CONTENT_TYPE, HeaderValue};
    let mut res = next.run(req).await;
    let html = res.headers().get(CONTENT_TYPE).and_then(|v| v.to_str().ok()).is_some_and(|v| v.starts_with("text/html"));
    if (html || !res.status().is_success()) && !res.headers().contains_key(CACHE_CONTROL) { res.headers_mut().insert(CACHE_CONTROL, HeaderValue::from_static("no-cache")); }
    res
}

async fn admin_page(State(app): State<App>, headers: HeaderMap) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let body = schedules::page(&mut conn, "").await?;
    drop(conn);
    panel_or_page(&app, &headers, body).await
}

async fn admin_add(State(app): State<App>, axum::Form(f): axum::Form<schedules::Form>) -> Result<Html<String>, AppError> {
    let mut tx = app.pool.begin().await?;
    let msg = schedules::add(&mut tx, &f).await?;
    let page = schedules::page(&mut tx, &msg).await?;
    finish(tx, app.dry_run).await?;
    Ok(Html(page))
}

async fn admin_act(State(app): State<App>, Path((id, what)): Path<(i64, String)>, axum::Form(f): axum::Form<schedules::Form>) -> Result<Html<String>, AppError> {
    let mut tx = app.pool.begin().await?;
    let msg = schedules::act(&mut tx, id, &what, &f).await?;
    let page = schedules::page(&mut tx, &msg).await?;
    finish(tx, app.dry_run).await?;
    Ok(Html(page))
}

async fn videos_page(State(app): State<App>, headers: HeaderMap) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let body = videos::console_page(&mut conn, "").await?;
    drop(conn);
    panel_or_page(&app, &headers, body).await
}
async fn videos_add(State(app): State<App>, axum::Form(f): axum::Form<videos::Add>) -> Result<Html<String>, AppError> {
    let mut tx = app.pool.begin().await?;
    let msg = videos::add(&mut tx, &f).await?;
    let page = videos::console_page(&mut tx, &msg).await?;
    finish(tx, app.dry_run).await?;
    Ok(Html(page))
}
async fn race_decide(State(app): State<App>, Path((hull, rid, decision)): Path<(String, i64, String)>) -> Result<Html<String>, AppError> {
    let mut tx = app.pool.begin().await?;
    let h = races::decide(&mut tx, &hull, rid, &decision).await?;
    finish(tx, app.dry_run).await?;
    Ok(Html(h))
}

async fn uscg_page(State(app): State<App>, headers: HeaderMap) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let body = stock::strip("colonia-1895-johnston.jpg", esc) + &uscg::page(&mut conn, app.dry_run, esc).await?;
    drop(conn);
    panel_or_page(&app, &headers, body).await
}

async fn uscg_run(State(app): State<App>, Path((action, file, mode)): Path<(String, String, String)>) -> Result<Html<String>, AppError> {
    let out = uscg::run(&action, &file, mode == "commit", app.dry_run).await?;
    Ok(Html(format!(
        r##"<h3>Result</h3><pre>{}</pre><p><button class="ok" hx-get="/uscg" hx-target="#detail">Refresh this page</button></p>"##,
        esc(&out))))
}

/// Step 1: consistency report. Nothing changes until BJ presses the button.
async fn check_load(State(app): State<App>) -> Result<Html<String>, AppError> {
    let mut conn = app.pool.acquire().await?;
    let boats = checks::check_all(&mut conn).await?;
    let (flagged, clean): (Vec<_>, Vec<_>) = boats.iter().partition(|b| !b.flags.is_empty());
    // Only flagged boats with something still waiting: once BJ accepts a boat it leaves the list (BJ Dec 1)
    let waiting: std::collections::HashSet<String> = sqlx::query_scalar::<_, String>(sqlx::AssertSqlSafe(format!(
        "{MEMBERS}
         SELECT DISTINCT m.grp::text FROM m
          WHERE EXISTS (SELECT 1 FROM core.claim c WHERE c.entity_id = m.member AND c.status IN ('proposed','disputed') AND c.recorded_to IS NULL)
             OR EXISTS (SELECT 1 FROM core.relationship r WHERE r.from_entity = m.member AND r.status IN ('proposed','disputed') AND r.recorded_to IS NULL)")))
        .fetch_all(&mut *conn).await?.into_iter().collect();
    let settled = flagged.iter().filter(|b| !waiting.contains(&b.hull_id)).count();
    let flagged: Vec<_> = flagged.into_iter().filter(|b| waiting.contains(&b.hull_id)).collect();
    let buttons: String = LOADERS.iter().map(|by| format!(
        r##"<button class="ok" hx-post="/accept-load/{by}" hx-target="#detail"
             hx-confirm="Accept the clean boats from {by}? Flagged boats and other sources are not touched.">Accept clean boats from {by}</button> "##)).collect();
    let auto = r##"<div class="card-box"><h3 style="margin-top:0">Auto-review (initial-load policy v1)</h3>
        <p class="muted">Accepts facts that meet a clear standard: <b>R1</b> government registry facts, <b>R2</b> a boat's model and builder when
        there is only one candidate model, <b>R3</b> Coast Guard matches by name + year + builder. Never automatic: two candidate models,
        "VERIFY" matches, anything that contradicts a value you accepted. Every automatic decision is logged with its rule.</p>
        <p><button hx-post="/auto-review/preview" hx-target="#auto-out" hx-indicator="#auto-busy" hx-disabled-elt="this">Preview (nothing saved)</button>
        <button class="ok" hx-post="/auto-review/apply" hx-target="#auto-out" hx-indicator="#auto-busy" hx-disabled-elt="this"
          hx-confirm="Apply the auto-review rules now? Every decision is logged as rule:initial-load-v1 and can be reversed.">Apply</button>
        <span id="auto-busy" class="htmx-indicator busy">Working… (about 15 seconds)</span></p><div id="auto-out"></div></div>"##;
    let mut html = format!(
        r##"{auto}<h2>Consistency check: {} clean, {} flagged and waiting</h2>
        <p>Each boat is compared with its sister ships (same design). <b>Flagged boats are NOT bulk-accepted</b>: decide them by hand.</p>
        <p>{buttons}</p>
        <h3>Flagged, waiting for you ({})</h3><p class="muted">{settled} other flagged boats are already decided and hidden. Read the reason; if it is fine, tick the boat. When you are done, <b>Accept ticked</b> accepts
        everything waiting on those boats in one go. Open a boat only when the reason isn't enough.</p>
        <div id="flagged" data-scope>{}<table><tr><th></th><th>Boat</th><th>Why</th></tr>"##,
        clean.len(), flagged.len(), flagged.len(),
        bulk_bar("flagged", &[("Accept ticked", "/flagged-bulk/accepted".into(), "ok", "")], ""));
    for b in &flagged {
        // Same boat at two brokers: keep THIS one and merge the other into it (decision 54)
        let merge: String = b.dups.iter().map(|(other, olabel)| format!(
            r##"<br><button hx-post="/merge/{other}/{}" hx-target="#detail"
                 hx-confirm="Same boat? Keep {} and merge {} into it. Its listings and facts move here; nothing is deleted.">Keep this one, merge the other into it</button>"##,
            b.hull_id, esc(&b.label), esc(olabel))).collect();
        html += &format!(
            r##"<tr><td><input type="checkbox" class="pick" value="{}"></td><td><a href="#" hx-get="/group/{}" hx-target="#detail" hx-push-url="true">{}</a><small>{}</small></td><td>{}{merge}</td></tr>"##,
            b.hull_id, b.hull_id, esc(&b.label), esc(b.design.as_deref().unwrap_or("no design")),
            b.flags.iter().map(|f| esc(f)).collect::<Vec<_>>().join("<br>"));
    }
    html += &format!("</table></div><h3>Clean ({})</h3><ul>", clean.len());
    for b in &clean {
        let adv = if b.advisories.is_empty() {
            String::new()
        } else {
            format!(r#"<br><span class="hint">note (does not block): {}</span>"#, b.advisories.iter().map(|a| esc(a)).collect::<Vec<_>>().join("; "))
        };
        html += &format!("<li>{} <small>{}</small>{adv}</li>", esc(&b.label), esc(b.design.as_deref().unwrap_or("")));
    }
    html += "</ul>";
    Ok(Html(html))
}

/// Auto-review (migration 29, decision 60): preview = run and roll back; apply = commit (unless the console is a dry run)
async fn auto_review(State(app): State<App>, Path(mode): Path<String>) -> Result<Html<String>, AppError> {
    let mut tx = app.pool.begin().await?;
    let rows = sqlx::query("SELECT rule, accepted FROM core.auto_review('rule:initial-load-v1')").fetch_all(&mut *tx).await?;
    let left: i64 = sqlx::query_scalar(
        "SELECT (SELECT count(*) FROM core.claim WHERE status IN ('proposed','disputed') AND recorded_to IS NULL)
              + (SELECT count(*) FROM core.relationship WHERE status IN ('proposed','disputed') AND recorded_to IS NULL)")
        .fetch_one(&mut *tx).await?;
    let saved = mode == "apply" && !app.dry_run;
    if saved { tx.commit().await? } else { tx.rollback().await? }
    let mut h = format!(r#"<p class="{}"><b>{}</b></p><table><tr><th>Rule</th><th>Decisions</th></tr>"#,
        if saved { "ok-msg" } else { "muted" },
        if saved { "Applied." } else { "Preview only: nothing was saved." });
    for r in &rows {
        h += &format!("<tr><td>{}</td><td>{}</td></tr>", esc(&r.get::<String, _>(0)), r.get::<i64, _>(1));
    }
    h += &format!("</table><p>Left for you to review: <b>{left}</b> facts and links.</p>");
    Ok(Html(h))
}

/// Step 2: accept every waiting item of the CLEAN boats (hull + its listings), then their designs and people.
/// Re-runs the checks inside the same transaction, so nothing that became inconsistent slips through.
async fn accept_load(State(app): State<App>, Path(by): Path<String>) -> Result<Html<String>, AppError> {
    if !LOADERS.contains(&by.as_str()) {
        return Err(AppError(anyhow::anyhow!("only a known initial load ({}) can be accepted in bulk", LOADERS.join(", "))));
    }
    let reason = "accepted in bulk: initial load, consistency check passed";
    let mut tx = app.pool.begin().await?;
    let boats = checks::check_all(&mut tx).await?;
    let clean: Vec<String> = boats.iter().filter(|b| b.flags.is_empty()).map(|b| b.hull_id.clone()).collect();
    let flagged = boats.len() - clean.len();

    // members of clean boats: the hull + every listing that is listing_of it
    let members: Vec<String> = sqlx::query_scalar(
        "SELECT h::text FROM unnest($1::text[]::uuid[]) h
         UNION SELECT r.from_entity::text FROM core.relationship r
          WHERE r.rel_type = 'listing_of' AND r.recorded_to IS NULL AND r.status <> 'rejected'
            AND r.to_entity = ANY ($1::text[]::uuid[])")
        .bind(&clean).fetch_all(&mut *tx).await?;
    let mut claims = accept_claims(&mut tx, "c.entity_id = ANY ($2::text[]::uuid[])", &by, &members, reason).await?;
    let mut rels = accept_rels(&mut tx, "r.from_entity = ANY ($2::text[]::uuid[])", &by, &members, reason).await?;

    // designs whose every hull is clean: their claims and their `designed` links
    let designs: Vec<String> = sqlx::query_scalar(
        "SELECT d.entity_id::text FROM core.entity d
          WHERE d.entity_type = 'design' AND d.merged_into IS NULL
            AND EXISTS (SELECT 1 FROM core.relationship r WHERE r.to_entity = d.entity_id AND r.rel_type = 'instance_of_design'
                         AND r.recorded_to IS NULL AND r.status <> 'rejected')
            AND NOT EXISTS (SELECT 1 FROM core.relationship r WHERE r.to_entity = d.entity_id AND r.rel_type = 'instance_of_design'
                         AND r.recorded_to IS NULL AND r.status <> 'rejected' AND NOT (r.from_entity = ANY ($1::text[]::uuid[])))")
        .bind(&clean).fetch_all(&mut *tx).await?;
    claims += accept_claims(&mut tx, "c.entity_id = ANY ($2::text[]::uuid[])", &by, &designs, reason).await?;
    rels += accept_rels(&mut tx, "r.rel_type = 'designed' AND r.to_entity = ANY ($2::text[]::uuid[])", &by, &designs, reason).await?;

    // people/firms now linked by an accepted relationship: their name and role claims
    let parties: Vec<String> = sqlx::query_scalar(
        "SELECT DISTINCT p.entity_id::text FROM core.entity p JOIN core.relationship r
             ON (r.to_entity = p.entity_id OR r.from_entity = p.entity_id) AND r.status = 'accepted' AND r.recorded_to IS NULL
          WHERE p.entity_type = 'party'")
        .fetch_all(&mut *tx).await?;
    claims += accept_claims(&mut tx, "c.entity_id = ANY ($2::text[]::uuid[])", &by, &parties, reason).await?;

    finish(tx, app.dry_run).await?;
    Ok(Html(format!(
        r#"<h2>Accepted {claims} claims and {rels} relationships for {} clean boats{}</h2>
           <p>{flagged} flagged boats were left for you to decide. <a href="/">Refresh</a> to see the counts.</p>"#,
        clean.len(),
        if app.dry_run { " (dry run: rolled back)" } else { "" }
    )))
}

/// Accept waiting claims from loader $1 matching `filter` (which uses $2); returns how many
async fn accept_claims(tx: &mut sqlx::PgConnection, filter: &str, by: &str, ids: &[String], reason: &str) -> Result<u64> {
    // AssertSqlSafe: `filter` is always one of the constant strings above, never user input
    let sql = format!("SELECT c.claim_id FROM core.claim c WHERE c.asserted_by = $1 AND c.status IN ('proposed','disputed')
                        AND c.recorded_to IS NULL AND {filter} ORDER BY c.claim_id");
    let claim_ids: Vec<i64> = sqlx::query_scalar(sqlx::AssertSqlSafe(sql)).bind(by).bind(ids).fetch_all(&mut *tx).await?;
    for id in &claim_ids {
        sqlx::query("SELECT core.decide_claim($1, 'accepted', $2, $3)")
            .bind(id).bind(curators::who()).bind(reason).execute(&mut *tx).await?;
    }
    Ok(claim_ids.len() as u64)
}

async fn accept_rels(tx: &mut sqlx::PgConnection, filter: &str, by: &str, ids: &[String], reason: &str) -> Result<u64> {
    let sql = format!("UPDATE core.relationship r SET status = 'accepted', decided_by = $3, decided_at = clock_timestamp(), decision_reason = $4
                        WHERE r.asserted_by = $1 AND r.status IN ('proposed','disputed') AND r.recorded_to IS NULL AND {filter}");
    let n = sqlx::query(sqlx::AssertSqlSafe(sql)).bind(by).bind(ids).bind(curators::who()).bind(reason)
        .execute(&mut *tx).await?.rows_affected();
    Ok(n)
}

fn check_decision(d: &str) -> Result<String, AppError> {
    match d {
        "accepted" | "rejected" => Ok(d.to_string()),
        _ => Err(AppError(anyhow::anyhow!("decision must be accepted or rejected"))),
    }
}

/// htmx sends what BJ typed in the "why reject?" prompt in the HX-Prompt header
fn reason(headers: &HeaderMap, decision: &str) -> Option<String> {
    let typed = headers
        .get("HX-Prompt")
        .and_then(|v| v.to_str().ok())
        .map(str::trim)
        .filter(|s| !s.is_empty());
    match (typed, decision) {
        (Some(t), _) => Some(t.to_string()),
        (None, "rejected") => Some("rejected in console".to_string()),
        _ => None,
    }
}

async fn finish(tx: sqlx::Transaction<'_, sqlx::Postgres>, dry_run: bool) -> Result<()> {
    if dry_run {
        tx.rollback().await?
    } else {
        tx.commit().await?
    }
    Ok(())
}

// ---------------------------------------------------------------------------
// Items (claims + relationships) for a group
// ---------------------------------------------------------------------------

/// Group members: a hull plus every listing that is `listing_of` it; any other entity is its own group
const MEMBERS: &str = "WITH m AS (
    SELECT e.entity_id AS grp, e.entity_id AS member FROM core.entity e
    UNION
    SELECT r.to_entity, r.from_entity FROM core.relationship r
     WHERE r.rel_type = 'listing_of' AND r.recorded_to IS NULL AND r.status <> 'rejected')";

const ITEM_SQL: &str = "
    SELECT 'claim' AS kind, c.claim_id AS id, e.label, c.attribute AS what, c.value_text AS value, c.status,
           s.url, to_char(s.fetched_at, 'YYYY-MM-DD') AS fetched, c.basis AS note, e.entity_type, false AS by_rule
      FROM core.claim c JOIN core.entity e ON e.entity_id = c.entity_id LEFT JOIN bronze.source s ON s.source_id = c.source_id
     WHERE c.recorded_to IS NULL AND {CLAIM_FILTER}
    UNION ALL
    SELECT 'relationship', r.rel_id, fe.label, r.rel_type, te.label, r.status,
           s.url, to_char(s.fetched_at, 'YYYY-MM-DD'), r.confidence, fe.entity_type,
           (r.status = 'rejected' AND r.decided_by LIKE 'rule:%')
      FROM core.relationship r JOIN core.entity fe ON fe.entity_id = r.from_entity
      JOIN core.entity te ON te.entity_id = r.to_entity LEFT JOIN bronze.source s ON s.source_id = r.source_id
     WHERE r.recorded_to IS NULL AND {REL_FILTER}";

struct Item {
    kind: String,
    id: i64,
    label: String,
    what: String,
    value: String,
    status: String,
    url: Option<String>,
    fetched: Option<String>,
    note: Option<String>,
    entity_type: String,
    /// a link the loader rejected, not a curator: it holds the boat on the list until someone settles it (BJ Dec 2)
    by_rule: bool,
}

fn to_item(r: &sqlx::postgres::PgRow) -> Item {
    Item {
        kind: r.get(0),
        id: r.get(1),
        label: r.get(2),
        what: r.get(3),
        value: r.get::<Option<String>, _>(4).unwrap_or_default(),
        status: r.get(5),
        url: r.get(6),
        fetched: r.get(7),
        note: r.get(8),
        entity_type: r.get(9),
        by_rule: r.get::<Option<bool>, _>(10).unwrap_or(false),
    }
}

async fn items_in(conn: &mut sqlx::PgConnection, grp: &str) -> Result<Vec<Item>> {
    let filter_c = "c.entity_id IN (SELECT member FROM m WHERE grp = $1::uuid)";
    let filter_r = "r.from_entity IN (SELECT member FROM m WHERE grp = $1::uuid)";
    let sql = format!(
        "{MEMBERS} SELECT * FROM ({}) x ORDER BY (status NOT IN ('proposed','disputed') AND NOT by_rule), entity_type, kind, what",
        ITEM_SQL.replace("{CLAIM_FILTER}", filter_c).replace("{REL_FILTER}", filter_r)
    );
    let rows = sqlx::query(sqlx::AssertSqlSafe(sql)).bind(grp).fetch_all(&mut *conn).await?;
    Ok(rows.iter().map(to_item).collect())
}

async fn one_item(conn: &mut sqlx::PgConnection, kind: &str, id: i64) -> Result<Item> {
    let (fc, fr) = if kind == "claim" { ("c.claim_id = $1", "false") } else { ("false", "r.rel_id = $1") };
    let sql = ITEM_SQL.replace("{CLAIM_FILTER}", fc).replace("{REL_FILTER}", fr);
    let row = sqlx::query(sqlx::AssertSqlSafe(sql)).bind(id).fetch_one(&mut *conn).await?;
    Ok(to_item(&row))
}

impl Item {
    fn render(&self) -> String {
        let path = if self.kind == "claim" { "claim" } else { "rel" };
        let site = self.url.as_deref().and_then(|u| u.split('/').nth(2)).map(|h| h.trim_start_matches("www.").to_string());
        let src = match &self.url {
            Some(u) => format!(
                r#"<a href="{}" target="_blank" rel="noopener">{}</a><small>{}</small>"#,
                esc(u),
                esc(site.as_deref().unwrap_or("source")),
                esc(self.fetched.as_deref().unwrap_or(""))
            ),
            None => "—".to_string(),
        };
        let waiting = self.status == "proposed" || self.status == "disputed";
        let pick = if waiting || self.by_rule {
            format!(r#"<input type="checkbox" class="pick" value="{}:{}">"#, if self.kind == "claim" { "claim" } else { "rel" }, self.id)
        } else {
            String::new()
        };
        let buttons = if waiting {
            format!(
                r#"<button class="ok" hx-post="/{path}/{id}/accepted">Accept</button>
                   <button class="no" hx-post="/{path}/{id}/rejected" hx-prompt="Why reject? (optional)">Reject</button>"#,
                id = self.id
            )
        } else if self.by_rule {
            format!(
                r#"<button class="ok" hx-post="/{path}/{id}/accepted">Accept</button>
                   <button class="no" hx-post="/{path}/{id}/rejected">Keep rejected</button>"#,
                id = self.id
            )
        } else {
            String::new()
        };
        format!(
            r#"<tr hx-target="this" hx-swap="outerHTML" class="{status}"><td class="pickcol">{pick}</td><td><b>{what}</b><small>{note}</small></td>
               <td>{value}</td><td><small>{etype}</small>{label}</td><td>{src}</td><td><span class="badge">{shown}</span></td><td class="act">{buttons}</td></tr>"#,
            status = esc(&self.status),
            shown = if self.by_rule { "Rejected by rule: yours to settle" } else { friendly_status(&self.status) },
            label = esc(&self.label),
            etype = esc(&self.entity_type),
            what = esc(&friendly(&self.what)),
            note = esc(match self.note.as_deref().unwrap_or("") { "broker_claimed" => "from the broker", "registry" => "from a registry", "curator_observed" => "curator", n => n }),
            value = esc(&self.value)
        )
    }
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

pub(crate) fn esc(s: &str) -> String {
    s.replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
        .replace('"', "&quot;")
        .replace('\'', "&#39;")
}

struct AppError(anyhow::Error);

impl<E: Into<anyhow::Error>> From<E> for AppError {
    fn from(e: E) -> Self {
        AppError(e.into())
    }
}

impl IntoResponse for AppError {
    fn into_response(self) -> Response {
        eprintln!("error: {:#}", self.0);
        let msg = format!("<p class=\"err\">Error: {}</p>", esc(&format!("{:#}", self.0)));
        (StatusCode::INTERNAL_SERVER_ERROR, Html(msg)).into_response()
    }
}

pub(crate) const CSS: &str = r#"
@import url('https://fonts.googleapis.com/css2?family=Cormorant+Garamond:wght@500;600;700&family=Source+Sans+3:wght@400;500;600;700&display=swap');
/* Nala boardroom look (curator Nov 27): mahogany, brass and ivory; serif for titles, clean sans + tabular figures for data. Light and dark. */
:root { --bg:#f4eee3; --panel:#fbf8f2; --fg:#2a1d16; --muted:#7a6858; --line:#e2d6c3; --navy:#3a1c12; --navy2:#55291a; --brass:#b08d57;
        --brass-ink:#8a6a37; --ok:#2f5d3a; --no:#8b2e24; --accent:#7a3b1e; --chip:#efe6d6; --shadow:0 1px 2px rgba(58,28,18,.06), 0 2px 8px rgba(58,28,18,.06);
        --serif:"Cormorant Garamond", Georgia, "Times New Roman", serif; --sans:"Source Sans 3", -apple-system, "Helvetica Neue", Arial, sans-serif; }
@media (prefers-color-scheme: dark) { :root { --bg:#15100c; --panel:#1e1611; --fg:#efe6d8; --muted:#a8988a; --line:#3a2c22; --navy:#120b08; --navy2:#2a160e;
        --brass:#c9a46b; --brass-ink:#d8b984; --ok:#7fb38a; --no:#e08a7c; --accent:#e0b18a; --chip:#2a2019; --shadow:none; } }
* { box-sizing:border-box; }
body { margin:0; background:var(--bg); color:var(--fg); font:17px/1.5 -apple-system, "Helvetica Neue", "Segoe UI", Arial, sans-serif;
       height:100vh; display:flex; flex-direction:column; }
header { display:flex; flex-wrap:wrap; gap:10px 24px; align-items:center; padding:12px 24px; background:var(--navy); color:#fff; }
header .muted { margin-left:auto; color:#c8d1dc; font-size:14px; } header .muted a { color:#fff; }
h1 { font-size:22px; margin:0; letter-spacing:.2px; } a.home { color:#fff; text-decoration:none; } a.home span { color:var(--brass); font-weight:500; }
h2 { font-size:22px; margin:20px 0 6px; } h3 { font-size:17px; margin:22px 0 8px; color:var(--muted); text-transform:uppercase; letter-spacing:.06em; }
a { color:var(--accent); }
.tabs { display:flex; gap:4px; }
a.tab { padding:7px 14px; border-radius:8px; text-decoration:none; font-size:15px; color:#dbe3ec; }
a.tab:hover { background:rgba(255,255,255,.08); } a.tab.active { background:#fff; color:var(--navy); font-weight:600; }
main { flex:1; min-height:0; display:grid; grid-template-columns:minmax(240px, 28%) 1fr; }
nav { background:var(--panel); border-right:1px solid var(--line); padding:12px 14px 24px; overflow-y:auto; min-height:0; }
nav h2 { font-size:13px; text-transform:uppercase; letter-spacing:.08em; color:var(--muted); margin:16px 0 6px; }
nav ul { list-style:none; padding:0; margin:0; } nav li { padding:5px 8px; display:flex; justify-content:space-between; gap:8px; font-size:15px; border-radius:6px; }
nav li a { text-decoration:none; color:var(--fg); } nav li:hover { background:var(--chip); }
nav li b { color:var(--muted); font-weight:600; font-size:13px; } nav li.done a { color:var(--muted); }
nav li.current { background:var(--chip); box-shadow:inset 3px 0 0 var(--brass); } nav li.current a { font-weight:600; }
input.find { width:100%; padding:8px 10px; border:1px solid var(--line); border-radius:8px; background:var(--bg); color:var(--fg); font-size:15px; }
section { padding:4px 28px 32px; overflow:auto; min-height:0; }
.cards { display:grid; grid-template-columns:repeat(auto-fill, minmax(190px, 1fr)); gap:14px; margin:12px 0 6px; }
a.card { display:flex; flex-direction:column; gap:2px; padding:16px 18px; background:var(--panel); border:1px solid var(--line); border-radius:12px;
         box-shadow:var(--shadow); text-decoration:none; color:var(--muted); font-size:14px; }
a.card:hover { border-color:var(--brass); } a.card .big { font-size:32px; font-weight:650; color:var(--fg); line-height:1.1; }
ul.todo { padding-left:20px; } ul.todo li { margin:6px 0; }
table { border-collapse:separate; border-spacing:0; width:100%; font-size:15px; background:var(--panel); border:1px solid var(--line);
        border-radius:12px; overflow:hidden; box-shadow:var(--shadow); }
th { text-align:left; font-size:12px; text-transform:uppercase; letter-spacing:.06em; color:var(--muted); background:var(--chip); padding:10px; }
td { text-align:left; padding:10px; border-top:1px solid var(--line); vertical-align:top; }
td small { display:block; color:var(--muted); font-size:13px; } td.pickcol, th:first-child { width:28px; }
.badge { background:var(--chip); padding:2px 10px; border-radius:999px; font-size:13px; white-space:nowrap; }
tr.accepted .badge { color:var(--ok); } tr.rejected .badge { color:var(--no); } tr.rejected td, tr.done td { opacity:.6; }
button { font-size:14px; padding:7px 14px; border-radius:8px; border:1px solid var(--line); background:var(--panel); color:var(--fg); cursor:pointer; }
button:hover { border-color:var(--accent); }
button.ok { background:var(--ok); border-color:var(--ok); color:#fff; } button.no { border-color:var(--no); color:var(--no); }
button[disabled] { opacity:.5; cursor:wait; }
td.act { white-space:nowrap; }
.bulkbar { position:sticky; top:0; z-index:2; display:flex; flex-wrap:wrap; align-items:center; gap:10px; padding:10px 12px; margin:10px 0;
           background:var(--panel); border:1px solid var(--line); border-radius:10px; box-shadow:var(--shadow); }
.muted { color:var(--muted); }
.dry { background:#b45309; color:#fff; padding:8px 24px; font-weight:600; }
.hint { color:var(--muted); } .warn { color:var(--no); } .err { color:var(--no); } .ok-msg { color:var(--ok); font-weight:600; }
.card-box { background:var(--panel); border:1px solid var(--line); border-radius:12px; padding:14px 18px; margin:12px 0; box-shadow:var(--shadow); }
a.btn { display:inline-block; font-size:14px; padding:7px 14px; border-radius:8px; border:1px solid var(--accent); text-decoration:none; }
ol.steps li { margin:6px 0; } .htmx-indicator { display:none; } .htmx-request.htmx-indicator { display:block; }
.busy-boat.htmx-request { display:inline-block; font-weight:600; color:var(--accent, #0a5); margin-left:10px; }
.busy-boat .boat { display:inline-block; animation: bob 1.2s ease-in-out infinite; }
@keyframes bob { 0%,100% { transform: translateY(0) rotate(-6deg); } 50% { transform: translateY(-3px) rotate(6deg); } }
@media (prefers-reduced-motion: reduce) { .busy-boat .boat { animation: none; } }
.busy { font-weight:600; color:var(--accent); }
.gallery { display:grid; grid-template-columns:repeat(auto-fill, minmax(220px, 1fr)); gap:14px; margin:10px 0; }
figure.img { margin:0; background:var(--panel); border:1px solid var(--line); border-radius:12px; overflow:hidden; box-shadow:var(--shadow); }
figure.img img { width:100%; height:170px; object-fit:contain; display:block; background:var(--chip); }
figure.img figcaption { padding:8px 10px; font-size:14px; } figure.img figcaption small { display:block; color:var(--muted); font-size:12px; }
figure.img.rejected { opacity:.45; } figure.img.accepted { border-color:var(--ok); }
input.suggested { font-style:italic; border:1px dashed var(--muted); }
input, select { font:inherit; font-size:14px; padding:5px 8px; border:1px solid var(--line); border-radius:6px; background:var(--panel); color:var(--fg); }
pre { background:var(--chip); padding:12px; border-radius:8px; white-space:pre-wrap; font-size:13px; }
@media (max-width: 600px) {
  body { height:auto; display:block; }
  main { display:flex; flex-direction:column; }
  section { order:-1; overflow:visible; border-bottom:1px solid var(--line); padding:4px 16px 24px; }
  nav { border-right:0; max-height:50vh; }
}
/* compass rose: one brass rose (BJ Dec 28 2026: a bit bolder), fixed behind the page */
body::before { content:""; position:fixed; z-index:-1; pointer-events:none; width:min(86vh, 86vw); aspect-ratio:1; right:-12vh; bottom:-14vh;
  background:url('data:image/svg+xml;utf8,%3Csvg xmlns=%22http://www.w3.org/2000/svg%22 viewBox=%220 0 600 600%22 fill=%22none%22 stroke=%22%23b08d57%22 stroke-width=%221.9%22%3E %3Ccircle cx=%22300%22 cy=%22300%22 r=%22278%22/%3E%3Ccircle cx=%22300%22 cy=%22300%22 r=%22250%22/%3E%3Ccircle cx=%22300%22 cy=%22300%22 r=%2290%22/%3E %3Cg stroke-width=%221.5%22%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2244%22 transform=%22rotate(0.0 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(11.25 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(22.5 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(33.75 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2244%22 transform=%22rotate(45.0 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(56.25 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(67.5 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(78.75 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2244%22 transform=%22rotate(90.0 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(101.25 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(112.5 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(123.75 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2244%22 transform=%22rotate(135.0 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(146.25 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(157.5 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(168.75 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2244%22 transform=%22rotate(180.0 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(191.25 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(202.5 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(213.75 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2244%22 transform=%22rotate(225.0 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(236.25 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(247.5 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(258.75 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2244%22 transform=%22rotate(270.0 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(281.25 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(292.5 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(303.75 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2244%22 transform=%22rotate(315.0 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(326.25 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(337.5 300 300)%22/%3E%3Cline x1=%22300%22 y1=%2222%22 x2=%22300%22 y2=%2234%22 transform=%22rotate(348.75 300 300)%22/%3E%3C/g%3E %3Cg stroke-linejoin=%22round%22%3E%3Cpath d=%22M300 60 L326 274 L300 300 L274 274 Z%22/%3E%3Cpath d=%22M300 540 L326 326 L300 300 L274 326 Z%22/%3E %3Cpath d=%22M60 300 L274 274 L300 300 L274 326 Z%22/%3E%3Cpath d=%22M540 300 L326 274 L300 300 L326 326 Z%22/%3E %3Cg transform=%22rotate(45 300 300)%22%3E%3Cpath d=%22M300 130 L314 286 L300 300 L286 286 Z%22/%3E%3Cpath d=%22M300 470 L314 314 L300 300 L286 314 Z%22/%3E %3Cpath d=%22M130 300 L286 286 L300 300 L286 314 Z%22/%3E%3Cpath d=%22M470 300 L314 286 L300 300 L314 314 Z%22/%3E%3C/g%3E%3C/g%3E %3Cpath d=%22M292 18 L292 2 L308 18 L308 2%22 stroke-width=%222%22/%3E%3C/svg%3E') center/contain no-repeat; opacity:.2; }
@media (prefers-color-scheme: dark) { body::before { opacity:.14; } }
/* boardroom overrides */
/* pictures are shown WHOLE (curator Dec 1: the crops cut sail plans and paintings); only the home page hero keeps its cropped strip */
figure.banner { margin:14px 0 8px; position:relative; } figure.banner img { width:100%; height:auto; max-height:min(62vh, 560px); object-fit:contain; display:block;
  border-radius:4px; border-bottom:3px solid var(--brass); filter:sepia(.18) saturate(.9) contrast(1.02); }
/* BJ Dec 15 2026: the home picture is shown WHOLE too, never cropped to a strip (guarded by a test in stock.rs) */
figure.banner.hero img { height:auto; max-height:none; object-fit:contain; }
figure.banner.class-pic img { width:auto; max-width:100%; margin:0 auto; border-bottom:0; filter:none; }
.share { display:inline-block; width:90px; height:6px; background:var(--line); vertical-align:middle; margin-right:6px; }
.share span { display:block; height:100%; background:var(--brass); }
figure.banner.strip { margin:10px 0 2px; } figure.banner.strip img { height:clamp(90px, 14vh, 140px); max-height:none; object-fit:cover; object-position:center 45%; }
figure.banner figcaption { font-size:12px; color:var(--muted); margin-top:4px; text-align:right; letter-spacing:.02em; } figure.banner figcaption a { color:var(--muted); }
body { position:relative; isolation:isolate; font-family:var(--sans); font-feature-settings:"tnum" 1, "lnum" 1; }
header { background:linear-gradient(180deg, var(--navy2), var(--navy)); border-bottom:2px solid var(--brass); padding:14px 28px; }
h1, h2, .report h1, .report h2 { font-family:var(--serif); font-weight:600; letter-spacing:.01em; }
h1 { font-size:26px; } a.home span { color:var(--brass); font-style:italic; }
h2 { font-size:26px; } h3 { color:var(--brass-ink); font-size:13px; letter-spacing:.12em; }
a.tab { color:#e9dcc6; letter-spacing:.02em; } a.tab.active { background:var(--brass); color:#1c0f09; }
nav { background:var(--panel); } nav li.current { box-shadow:inset 3px 0 0 var(--brass); }
a.card { border-top:3px solid var(--brass); border-radius:6px; } a.card .big { font-family:var(--serif); font-size:40px; font-weight:600; }
table { border-radius:6px; } th { background:transparent; color:var(--brass-ink); border-bottom:1px solid var(--brass); font-weight:600; letter-spacing:.1em; }
td { border-top:1px solid var(--line); } tr:hover td { background:color-mix(in srgb, var(--chip) 55%, transparent); }
button, a.btn { border-radius:4px; letter-spacing:.02em; } button.ok { background:var(--ok); border-color:var(--ok); }
a.btn { border-color:var(--brass); color:var(--accent); }
.bulkbar, .card-box, figure.img { border-radius:6px; }
.kpis { display:grid; grid-template-columns:repeat(auto-fit, minmax(150px, 1fr)); gap:0; margin:18px 0 8px; border-top:2px solid var(--brass); border-bottom:1px solid var(--line); }
.kpi { padding:14px 16px 12px; border-right:1px solid var(--line); } .kpi:last-child { border-right:0; }
.kpi .kk { font-size:11px; text-transform:uppercase; letter-spacing:.14em; color:var(--brass-ink); font-weight:600; }
.kpi .kv { font-family:var(--serif); font-size:34px; font-weight:600; line-height:1.15; color:var(--fg); }
.kpi .ks { font-size:13px; color:var(--muted); }
svg.chart text { font-family:var(--sans); fill:var(--muted); font-size:12px; } svg.chart .val { fill:var(--fg); font-weight:600; }
svg.chart rect.bar { fill:color-mix(in srgb, var(--accent) 70%, var(--panel)); } svg.chart rect.bar.me { fill:var(--brass); }
svg.chart line { stroke:var(--line); }
"#;
