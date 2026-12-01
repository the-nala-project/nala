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

/// Middleware on the public site: serves the request, then records the view in the background (never slows the page).
pub async fn record(State(app): State<crate::App>, req: Request, next: Next) -> Response {
    let keep = req.method() == Method::GET && is_page(req.uri().path());
    let path = clean_path(req.uri().path());
    let h = req.headers();
    let ua = h.get(header::USER_AGENT).and_then(|v| v.to_str().ok()).unwrap_or("").to_string();
    let own = h.get(header::HOST).and_then(|v| v.to_str().ok()).unwrap_or("").split(':').next().unwrap_or("").to_lowercase();
    let refr = h.get(header::REFERER).and_then(|v| v.to_str().ok()).and_then(|r| referrer_host(r, &own));
    let res = next.run(req).await;
    if keep {
        let status = res.status().as_u16() as i16;
        let (bot, agent) = classify(&ua);
        let mobile = !bot && ua.contains("Mobi");
        let pool = app.pool.clone();
        tokio::spawn(async move {
            let r = sqlx::query("INSERT INTO member.page_view (path, status, visitor, agent, mobile, referrer) VALUES ($1, $2, $3, $4, $5, $6)")
                .bind(path).bind(status).bind(if bot { "crawler" } else { "person" }).bind(agent).bind(mobile).bind(refr)
                .execute(&pool).await;
            if let Err(e) = r { eprintln!("page view not recorded: {e}"); }
        });
    }
    res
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
    }
}
