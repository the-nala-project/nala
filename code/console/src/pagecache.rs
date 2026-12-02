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
