//! Page views on the public site (migration 46), for BJ's traffic page.
//! Kept: the path (no query string; sign-in tokens masked), status, person or crawler, browser family or crawler name,
//! phone or not, and the referring site's host. Never kept: IP address, the full user-agent, cookies.

use axum::{extract::{Request, State}, http::{header, Method}, middleware::Next, response::Response};

/// Paths that are not pages: pictures, health checks, feeds for crawlers, payment callbacks.
fn is_page(path: &str) -> bool {
    !["/img/", "/stock/", "/healthz", "/robots.txt", "/sitemap.xml", "/stripe/", "/favicon"].iter().any(|p| path.starts_with(p))
}

/// The path as stored: sign-in links carry a secret token, so only their shape is kept.
fn clean_path(path: &str) -> String {
    let p = if path.starts_with("/signin/") { "/signin/*" } else { path };
    p.chars().take(300).collect()
}

/// (is a crawler, name): crawler name for known bots, otherwise the browser family.
fn classify(ua: &str) -> (bool, &'static str) {
    const BOTS: &[(&str, &str)] = &[
        ("googlebot", "Googlebot"), ("google-inspectiontool", "Googlebot"), ("bingbot", "Bingbot"), ("applebot", "Applebot"),
        ("duckduckbot", "DuckDuckBot"), ("yandex", "YandexBot"), ("baiduspider", "Baiduspider"), ("gptbot", "GPTBot"),
        ("oai-searchbot", "OpenAI"), ("chatgpt", "OpenAI"), ("claudebot", "ClaudeBot"), ("perplexity", "PerplexityBot"),
        ("ahrefs", "AhrefsBot"), ("semrush", "SemrushBot"), ("mj12bot", "MJ12bot"), ("dotbot", "DotBot"),
        ("petalbot", "PetalBot"), ("bytespider", "Bytespider"), ("amazonbot", "Amazonbot"), ("facebookexternalhit", "Facebook"),
        ("meta-externalagent", "Facebook"), ("twitterbot", "Twitter/X"), ("slackbot", "Slack"), ("linkedinbot", "LinkedIn"),
        ("curl", "script"), ("wget", "script"), ("python", "script"), ("go-http", "script"), ("java/", "script"), ("okhttp", "script"),
    ];
    let l = ua.to_lowercase();
    if l.trim().is_empty() { return (true, "no name"); }
    if let Some((_, n)) = BOTS.iter().find(|(k, _)| l.contains(k)) { return (true, n); }
    if ["bot", "crawl", "spider", "slurp", "headless", "monitor", "scan"].iter().any(|k| l.contains(k)) { return (true, "other crawler"); }
    let browser = if l.contains("edg/") { "Edge" } else if l.contains("firefox") || l.contains("fxios") { "Firefox" }
        else if l.contains("chrome") || l.contains("crios") { "Chrome" } else if l.contains("safari") { "Safari" } else { "other" };
    (false, browser)
}

/// The referring site's host, or None for no referrer or our own site.
fn referrer_host(r: &str, own: &str) -> Option<String> {
    let rest = r.split("://").nth(1)?;
    let host = rest.split(['/', '?', '#']).next()?.split(':').next()?.to_lowercase();
    let bare = |h: &str| h.trim_start_matches("www.").to_string();
    if host.is_empty() || bare(&host) == bare(own) || host == "localhost" || host == "127.0.0.1" { return None; }
    Some(host.chars().take(200).collect())
}

/// The path on our own site the visit came from (None for other sites or none), cleaned like `path`
fn own_from(r: &str, own: &str) -> Option<String> {
    let rest = r.split("://").nth(1)?;
    let (host, path) = rest.split_once('/').map(|(h, p)| (h, format!("/{p}"))).unwrap_or((rest, "/".to_string()));
    let bare = |h: &str| h.split(':').next().unwrap_or("").trim_start_matches("www.").to_lowercase();
    if own.is_empty() || bare(host) != bare(own) { return None; }
    Some(clean_path(path.split(['?', '#']).next().unwrap_or("/")))
}

/// Middleware on the public site: serves the request, then records the view in the background (never slows the page).
pub async fn record(State(app): State<crate::App>, req: Request, next: Next) -> Response {
    let keep = req.method() == Method::GET && is_page(req.uri().path());
    let path = clean_path(req.uri().path());
    let h = req.headers();
    let ua = h.get(header::USER_AGENT).and_then(|v| v.to_str().ok()).unwrap_or("").to_string();
    let own = h.get(header::HOST).and_then(|v| v.to_str().ok()).unwrap_or("").split(':').next().unwrap_or("").to_lowercase();
    let refr = h.get(header::REFERER).and_then(|v| v.to_str().ok()).and_then(|r| referrer_host(r, &own));
    let from = h.get(header::REFERER).and_then(|v| v.to_str().ok()).and_then(|r| own_from(r, &own));
    let res = next.run(req).await;
    if keep {
        let status = res.status().as_u16() as i16;
        let (bot, agent) = classify(&ua);
        let mobile = !bot && ua.contains("Mobi");
        let pool = app.pool.clone();
        tokio::spawn(async move {
            let r = sqlx::query("INSERT INTO member.page_view (path, status, visitor, agent, mobile, referrer, from_page) VALUES ($1, $2, $3, $4, $5, $6, $7)")
                .bind(path).bind(status).bind(if bot { "crawler" } else { "person" }).bind(agent).bind(mobile).bind(refr).bind(from)
                .execute(&pool).await;
            if let Err(e) = r { eprintln!("page view not recorded: {e}"); }
        });
    }
    res
}

/// BJ's Traffic tab (console): the last 30 days of the public site, people and crawlers kept apart.
/// Counting started with Release 2.6 (Dec 1 2026); nothing before that was recorded.
pub async fn page(conn: &mut sqlx::PgConnection) -> anyhow::Result<String> {
    use crate::esc;
    use sqlx::Row;
    let one = |sql: &'static str| sql;
    let n = |v: i64| v.to_string();
    let mut h = String::from(r#"<h2>Site traffic</h2><p class="muted">Public site, last 30 days (Eastern time). Counting began with Release 2.6
on December 1, 2026. "People" are browsers; crawlers are search engines, AI crawlers and scripts. No IP addresses are kept.</p>"#);

    // headline numbers
    let r = sqlx::query(one("SELECT
        count(*) FILTER (WHERE visitor = 'person' AND at > now() - interval '1 day'),
        count(*) FILTER (WHERE visitor = 'person' AND at > now() - interval '7 days'),
        count(*) FILTER (WHERE visitor = 'person'),
        count(*) FILTER (WHERE visitor = 'crawler'),
        count(*) FILTER (WHERE visitor = 'person' AND mobile)
      FROM member.page_view WHERE at > now() - interval '30 days'")).fetch_one(&mut *conn).await?;
    let (d1, d7, d30, bots, mob): (i64, i64, i64, i64, i64) = (r.get(0), r.get(1), r.get(2), r.get(3), r.get(4));
    let paid: i64 = sqlx::query_scalar("SELECT count(*) FROM member.purchase WHERE paid_at > now() - interval '30 days'").fetch_one(&mut *conn).await?;
    let signins: i64 = sqlx::query_scalar("SELECT count(*) FROM member.signin_link WHERE used_at > now() - interval '30 days'").fetch_one(&mut *conn).await?;
    let pct = if d30 > 0 { mob * 100 / d30 } else { 0 };
    h += &format!(r#"<table><tr><th>People: today</th><th>7 days</th><th>30 days</th><th>On phones</th><th>Crawler visits (30 days)</th><th>Sign-ins</th><th>Purchases</th></tr>
<tr><td><b>{}</b></td><td>{}</td><td>{}</td><td>{pct}%</td><td>{}</td><td>{}</td><td>{}</td></tr></table>"#, n(d1), n(d7), n(d30), n(bots), n(signins), n(paid));

    // per day
    h += "<h3>By day</h3><table><tr><th>Day</th><th>People</th><th>Crawlers</th><th></th></tr>";
    let rows = sqlx::query(one("SELECT to_char(d, 'Dy Mon DD'),
          count(v.*) FILTER (WHERE v.visitor = 'person'), count(v.*) FILTER (WHERE v.visitor = 'crawler')
        FROM generate_series((now() AT TIME ZONE 'America/New_York')::date - 29, (now() AT TIME ZONE 'America/New_York')::date, interval '1 day') d
        LEFT JOIN member.page_view v ON (v.at AT TIME ZONE 'America/New_York')::date = d::date
       WHERE d::date >= date '2026-12-01'
       GROUP BY d ORDER BY d DESC")).fetch_all(&mut *conn).await?;
    let max = rows.iter().map(|r| r.get::<i64, _>(1)).max().unwrap_or(0).max(1);
    for r in &rows {
        let (day, p, b): (String, i64, i64) = (r.get(0), r.get(1), r.get(2));
        let w = p * 200 / max;
        h += &format!(r#"<tr><td>{}</td><td>{p}</td><td class="muted">{b}</td><td><span style="display:inline-block;height:10px;width:{w}px;background:currentColor;opacity:.5"></span></td></tr>"#, esc(&day));
    }
    h += "</table>";

    // lists: top pages (people), where people came from, crawlers, browsers
    let list = |title: &str, rows: &[sqlx::postgres::PgRow], empty: &str| {
        let mut t = format!("<h3>{title}</h3>");
        if rows.is_empty() { return t + &format!(r#"<p class="muted">{empty}</p>"#); }
        t += "<table>";
        for r in rows { t += &format!("<tr><td>{}</td><td>{}</td></tr>", esc(&r.get::<String, _>(0)), r.get::<i64, _>(1)); }
        t + "</table>"
    };
    let q = |sql: &'static str| sqlx::query(sql);
    let pages = q("SELECT path, count(*) FROM member.page_view WHERE visitor = 'person' AND at > now() - interval '30 days' GROUP BY 1 ORDER BY 2 DESC, 1 LIMIT 25").fetch_all(&mut *conn).await?;
    h += &list("Most-read pages (people)", &pages, "No visits from people yet.");
    let refs = q("SELECT referrer, count(*) FROM member.page_view WHERE visitor = 'person' AND referrer IS NOT NULL AND at > now() - interval '30 days' GROUP BY 1 ORDER BY 2 DESC LIMIT 15").fetch_all(&mut *conn).await?;
    h += &list("Where people came from", &refs, "No referring sites yet (typed addresses and bookmarks don't show a referrer).");
    let crawlers = q("SELECT agent, count(*) FROM member.page_view WHERE visitor = 'crawler' AND at > now() - interval '30 days' GROUP BY 1 ORDER BY 2 DESC LIMIT 15").fetch_all(&mut *conn).await?;
    h += &list("Crawlers", &crawlers, "No crawler visits yet.");
    let browsers = q("SELECT agent || CASE WHEN mobile THEN ' (phone)' ELSE '' END, count(*) FROM member.page_view WHERE visitor = 'person' AND at > now() - interval '30 days' GROUP BY 1 ORDER BY 2 DESC").fetch_all(&mut *conn).await?;
    h += &list("Browsers", &browsers, "None yet.");
    // BJ Dec 28 2026: do people go past the home page? (counted from migration 97 on)
    let r = sqlx::query("SELECT count(*) FILTER (WHERE path = '/'), count(*) FILTER (WHERE from_page = '/' AND path <> '/' AND status < 400)
        FROM member.page_view WHERE visitor = 'person' AND at > now() - interval '30 days' AND path NOT LIKE '/signin%'").fetch_one(&mut *conn).await?;
    let (home, onward): (i64, i64) = (r.get(0), r.get(1));
    h += &format!(r#"<h3>After the home page</h3><p>{home} home page views by people; {onward} clicks from the home page to another page ({}%). Counted from the Dec 28 2026 release on.</p>"#,
        if home > 0 { onward * 100 / home } else { 0 });
    let next = q("SELECT path, count(*) FROM member.page_view WHERE visitor = 'person' AND from_page = '/' AND path <> '/' AND status < 400 AND at > now() - interval '30 days' GROUP BY 1 ORDER BY 2 DESC LIMIT 15").fetch_all(&mut *conn).await?;
    h += &list("Where people went from the home page", &next, "None counted yet.");
    let missing = q("SELECT path, count(*) FROM member.page_view WHERE status = 404 AND at > now() - interval '30 days' GROUP BY 1 ORDER BY 2 DESC LIMIT 10").fetch_all(&mut *conn).await?;
    if !missing.is_empty() { h += &list("Pages not found (404)", &missing, ""); }
    Ok(h)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn classifies_and_cleans() {
        assert_eq!(classify("Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)"), (true, "Googlebot"));
        assert_eq!(classify("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"), (false, "Safari"));
        assert_eq!(classify("Mozilla/5.0 (Windows NT 10.0) AppleWebKit/537.36 Chrome/131.0 Safari/537.36 Edg/131.0"), (false, "Edge"));
        assert_eq!(classify("curl/8.7.1"), (true, "script"));
        assert_eq!(classify(""), (true, "no name"));
        assert_eq!(clean_path("/signin/abc123secret"), "/signin/*");
        assert!(!is_page("/img/42") && !is_page("/healthz") && is_page("/class/hinckley-bermuda-40"));
        assert_eq!(referrer_host("https://www.google.com/search?q=x", "yachtpedigree.com").as_deref(), Some("www.google.com"));
        assert_eq!(referrer_host("https://www.yachtpedigree.com/sail", "yachtpedigree.com"), None);
        assert_eq!(referrer_host("", "yachtpedigree.com"), None);
        assert_eq!(own_from("https://www.yachtpedigree.com/class/swan-36?x=1", "yachtpedigree.com").as_deref(), Some("/class/swan-36"));
        assert_eq!(own_from("https://yachtpedigree.com", "www.yachtpedigree.com").as_deref(), Some("/"));
        assert_eq!(own_from("https://www.google.com/", "yachtpedigree.com"), None);
    }
}
