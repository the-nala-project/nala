//! Class pages change slowly and cost seconds: the part every visitor sees alike is kept. Up to 10 minutes old: served as is.
//! Older (up to 12 hours): served at once and rebuilt in the background. Nothing of a member's is ever kept here.
use std::collections::{HashMap, HashSet};
use std::sync::{Arc, LazyLock, Mutex};
use std::time::Instant;

pub struct Parts { pub title: String, pub profile: String, pub after: String, pub market: String }
static KEPT: LazyLock<Mutex<HashMap<String, (Instant, Arc<Parts>)>>> = LazyLock::new(Default::default);
static BUSY: LazyLock<Mutex<HashSet<String>>> = LazyLock::new(Default::default);

pub enum Found { Fresh(Arc<Parts>), Old(Arc<Parts>), None }

pub fn get(id: &str) -> Found {
    match KEPT.lock().expect("kept").get(id) {
        Some((t, p)) if t.elapsed().as_secs() < 600 => Found::Fresh(p.clone()),
        Some((t, p)) if t.elapsed().as_secs() < 43_200 => Found::Old(p.clone()),
        _ => Found::None,
    }
}
pub fn put(id: &str, p: Parts) -> Arc<Parts> {
    let p = Arc::new(p);
    let mut k = KEPT.lock().expect("kept");
    if k.len() >= 600 { k.clear() }   // the whole catalog is about 300 classes
    k.insert(id.into(), (Instant::now(), p.clone()));
    p
}
/// true for the one caller that should rebuild this page; `done` when it has
pub fn claim(id: &str) -> bool { BUSY.lock().expect("busy").insert(id.into()) }
pub fn done(id: &str) { BUSY.lock().expect("busy").remove(id); }

/// The sitemap scores every boat on file, 10,000 and more, which takes live from 6 seconds to 2 minutes; the answer hardly changes in an hour.
/// Up to an hour old: fresh. Older: still served, however old, while a new one is made behind it.
static SITEMAP: Mutex<Option<(Instant, Arc<str>)>> = Mutex::new(None);
pub const SITEMAP_KEY: &str = "sitemap.xml";   // for claim and done
pub fn sitemap() -> Option<(bool, Arc<str>)> {
    SITEMAP.lock().expect("sitemap").as_ref().map(|(t, x)| (t.elapsed().as_secs() < 3600, x.clone()))
}
pub fn put_sitemap(x: String) { *SITEMAP.lock().expect("sitemap") = Some((Instant::now(), x.into())); }

/// The home page is the same for every visitor and cost live 2.6 to 6 seconds (Dec 30 2026, BJ: "start speed fix"): kept like the sitemap.
/// Up to 10 minutes old: fresh. Older: still served while a new one is made behind it.
static LANDING: Mutex<Option<(Instant, Arc<str>)>> = Mutex::new(None);
pub const LANDING_KEY: &str = "landing";   // for claim and done
pub fn landing() -> Option<(bool, Arc<str>)> {
    LANDING.lock().expect("landing").as_ref().map(|(t, x)| (t.elapsed().as_secs() < 600, x.clone()))
}
pub fn put_landing(x: String) -> Arc<str> { let x: Arc<str> = x.into(); *LANDING.lock().expect("landing") = Some((Instant::now(), x.clone())); x }

/// The class lists (/sail, /power, /power/<style>) are the same for every visitor and took live 1.1 to 1.9 seconds (OpenSEO crawl,
/// Jan 1 2027): kept like the home page, whole, by their address. Only addresses that exist are ever put here.
static LISTS: LazyLock<Mutex<HashMap<String, (Instant, Arc<str>)>>> = LazyLock::new(Default::default);
pub fn list(key: &str) -> Option<(bool, Arc<str>)> {
    LISTS.lock().expect("lists").get(key).map(|(t, x)| (t.elapsed().as_secs() < 600, x.clone()))
}
pub fn put_list(key: &str, x: String) -> Arc<str> {
    let x: Arc<str> = x.into();
    LISTS.lock().expect("lists").insert(key.into(), (Instant::now(), x.clone()));
    x
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn class_lists_are_kept_by_address() {
        assert!(list("power/zz").is_none());
        put_list("power/zz", "<article/>".into());
        let (fresh, x) = list("power/zz").expect("kept");
        assert!(fresh); assert_eq!(&*x, "<article/>");
        assert!(list("sail/zz").is_none());
    }
    #[test]
    fn sitemap_is_kept_and_an_old_one_still_served() {
        assert!(sitemap().is_none());
        put_sitemap("<urlset/>".into());
        let (fresh, x) = sitemap().expect("kept");
        assert!(fresh); assert_eq!(&*x, "<urlset/>");
        if let Some(long_ago) = Instant::now().checked_sub(std::time::Duration::from_secs(4000)) {
            SITEMAP.lock().unwrap().as_mut().unwrap().0 = long_ago;
            let (fresh, x) = sitemap().expect("still served");
            assert!(!fresh); assert_eq!(&*x, "<urlset/>");
        }
        assert!(claim(SITEMAP_KEY)); assert!(!claim(SITEMAP_KEY)); done(SITEMAP_KEY); assert!(claim(SITEMAP_KEY)); done(SITEMAP_KEY);
    }
    #[test]
    fn home_page_is_kept_and_an_old_one_still_served() {
        assert!(landing().is_none());
        put_landing("<article/>".into());
        let (fresh, x) = landing().expect("kept");
        assert!(fresh); assert_eq!(&*x, "<article/>");
        if let Some(long_ago) = Instant::now().checked_sub(std::time::Duration::from_secs(700)) {
            LANDING.lock().unwrap().as_mut().unwrap().0 = long_ago;
            let (fresh, _) = landing().expect("still served");
            assert!(!fresh);
        }
    }
}
