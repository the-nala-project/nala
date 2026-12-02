//! The curator console on the web (BJ Dec 2): curators.yachtpedigree.com, a separate app from the public site.
//! Azure signs people in (Microsoft Entra, container app "authentication") BEFORE a request gets here and adds the
//! X-MS-CLIENT-PRINCIPAL header, dropping any copy a visitor sends. Here: only members of the Nala Curators group
//! (NALA_CURATOR_GROUP, its object id) pass; every decision is stamped with the person. Fails closed: no header, no group,
//! no entry. curators.sh checks that a forged header is refused before the address is used.
//! On BJ's Mac (127.0.0.1) there is no sign-in and the stamp is curator:bj, as before.
use axum::extract::Request;
use axum::http::{HeaderMap, Method, StatusCode, header};
use axum::middleware::Next;
use axum::response::{Html, IntoResponse, Response};

tokio::task_local! { static WHO: String; }

/// Who is deciding: the signed-in curator on the web, curator:bj on BJ's Mac
pub fn who() -> String { WHO.try_with(Clone::clone).unwrap_or_else(|_| "curator:bj".into()) }

#[derive(Clone)]
pub struct Gate { pub group: String, pub origin: String, pub names: Vec<(String, String)> }

impl Gate {
    /// From the environment; refuses to start without a group and an address
    pub fn from_env() -> anyhow::Result<Gate> {
        let get = |k: &str| std::env::var(k).ok().filter(|v| !v.trim().is_empty());
        Ok(Gate {
            group: get("NALA_CURATOR_GROUP").ok_or_else(|| anyhow::anyhow!("NALA_CURATOR_GROUP is not set: refusing to start"))?,
            origin: get("NALA_PUBLIC_URL").ok_or_else(|| anyhow::anyhow!("NALA_PUBLIC_URL is not set: refusing to start"))?.trim_end_matches('/').to_string(),
            // "<object id>=bj;<object id>=captainq": the short name used in the stamp
            names: get("NALA_CURATOR_NAMES").unwrap_or_default().split(';').filter_map(|p| p.split_once('='))
                .map(|(a, b)| (a.trim().to_lowercase(), b.trim().to_string())).collect(),
        })
    }

    /// The stamp for a signed-in member of the group, or None
    pub fn stamp(&self, headers: &HeaderMap) -> Option<String> {
        let raw = headers.get("x-ms-client-principal")?.to_str().ok()?;
        let v: serde_json::Value = serde_json::from_slice(&b64(raw)?).ok()?;
        if v["auth_typ"].as_str() != Some("aad") { return None }
        let claims = v["claims"].as_array()?;
        let all = |types: &[&str]| claims.iter().filter(|c| types.contains(&c["typ"].as_str().unwrap_or("")))
            .filter_map(|c| c["val"].as_str()).map(str::to_string).collect::<Vec<_>>();
        if !all(&["groups", "http://schemas.microsoft.com/ws/2008/06/identity/claims/groups"]).iter().any(|g| g.eq_ignore_ascii_case(&self.group)) { return None }
        let oid = all(&["http://schemas.microsoft.com/identity/claims/objectidentifier", "oid"]).into_iter().next()?.to_lowercase();
        if oid.is_empty() { return None }
        if let Some((_, n)) = self.names.iter().find(|(o, _)| *o == oid) { return Some(format!("curator:{n}")) }
        // not named yet: part of the object id, never an email address (stamps are kept for good)
        Some(format!("curator:id-{}", oid.chars().filter(|c| c.is_ascii_hexdigit()).take(12).collect::<String>()))
    }
}

/// Pages with members' email addresses, site traffic or letters: the owner (curator:bj) only
const OWNER_ONLY: [&str; 4] = ["/members", "/traffic", "/inquiries", "/inquiry"];

fn page(code: StatusCode, msg: &str) -> Response {
    (code, Html(format!(r#"<!doctype html><meta name="viewport" content="width=device-width"><title>Nala curators</title>
<body style="font:16px Georgia,serif;max-width:34em;margin:15vh auto;padding:0 20px"><h1>Curators</h1><p>{msg}</p>
<p><a href="https://yachtpedigree.com">Pedigreed Yacht Guide</a> · <a href="/.auth/logout">Sign out</a></p>"#))).into_response()
}

pub async fn guard(axum::extract::State(gate): axum::extract::State<Gate>, req: Request, next: Next) -> Response {
    let path = req.uri().path().to_string();
    if path == "/healthz" { return "ok".into_response() }
    let Some(who) = gate.stamp(req.headers()) else {
        return page(StatusCode::FORBIDDEN, "This page is for Nala's curators. You are signed in, but not in the Curators group.");
    };
    if who != "curator:bj" && OWNER_ONLY.iter().any(|p| path == *p || path.starts_with(&format!("{p}/"))) {
        return page(StatusCode::FORBIDDEN, "This page holds members' private details; only the owner can open it.");
    }
    if req.method() != Method::GET && req.method() != Method::HEAD
        && req.headers().get(header::ORIGIN).and_then(|o| o.to_str().ok()) != Some(gate.origin.as_str()) {
        return page(StatusCode::FORBIDDEN, "That request did not come from this site.");
    }
    if req.method() != Method::GET { println!("{who} {} {path}", req.method()); }
    let mut r = WHO.scope(who, next.run(req)).await;
    let h = r.headers_mut();
    h.insert(header::CACHE_CONTROL, "no-store".parse().expect("header"));
    h.insert("x-frame-options", "DENY".parse().expect("header"));
    h.insert("x-robots-tag", "noindex, nofollow".parse().expect("header"));
    h.insert(header::REFERRER_POLICY, "same-origin".parse().expect("header"));
    r
}

/// Standard or URL-safe base64
fn b64(s: &str) -> Option<Vec<u8>> {
    let (mut out, mut acc, mut bits) = (Vec::new(), 0u32, 0u32);
    for c in s.trim().trim_end_matches('=').bytes() {
        let v = match c { b'A'..=b'Z' => c - b'A', b'a'..=b'z' => c - b'a' + 26, b'0'..=b'9' => c - b'0' + 52, b'+' | b'-' => 62, b'/' | b'_' => 63, _ => return None };
        acc = (acc << 6 | v as u32) & 0xFFFFFF; bits += 6;
        if bits >= 8 { bits -= 8; out.push((acc >> bits) as u8); }
    }
    Some(out)
}

#[cfg(test)]
mod tests {
    use super::*;
    fn enc(s: &str) -> String {
        const A: &[u8] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
        s.as_bytes().chunks(3).map(|c| { let n = (c[0] as u32) << 16 | (*c.get(1).unwrap_or(&0) as u32) << 8 | *c.get(2).unwrap_or(&0) as u32;
            (0..4).map(|i| if i <= c.len() { A[(n >> (18 - 6 * i) & 63) as usize] as char } else { '=' }).collect::<String>() }).collect()
    }
    fn ask(json: &str) -> Option<String> {
        let g = Gate { group: "G-1".into(), origin: "https://c".into(), names: vec![("aa-1".into(), "bj".into())] };
        let mut h = HeaderMap::new();
        if !json.is_empty() { h.insert("x-ms-client-principal", enc(json).parse().unwrap()); }
        g.stamp(&h)
    }
    #[test]
    fn only_the_group() {
        let who = |auth: &str, oid: &str, g: &str| ask(&format!(r#"{{"auth_typ":"{auth}","claims":[{{"typ":"groups","val":"other"}},{{"typ":"groups","val":"{g}"}},{{"typ":"oid","val":"{oid}"}}]}}"#));
        assert_eq!(who("aad", "AA-1", "g-1").as_deref(), Some("curator:bj"));
        assert_eq!(who("aad", "cc-22", "G-1").as_deref(), Some("curator:id-cc22"));
        assert_eq!(who("aad", "aa-1", "G-2"), None);
        assert_eq!(who("github", "aa-1", "G-1"), None);
        assert_eq!(who("aad", "", "G-1"), None);
        assert_eq!(ask(""), None);
        assert_eq!(ask("not json"), None);
    }
}
