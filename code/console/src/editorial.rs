//! Editorial text kept in the repo (code/console/editorial/): designer write-ups and further-reading links.
//! BJ's words, checked before they go in; links only for other people's articles, never their text.

use crate::esc;

const BIOS: &str = include_str!("../editorial/designers.md");
const READING: &str = include_str!("../editorial/reading.csv");
/// Explainer pages at /guide/<slug>: (slug, text). Text: "# Title", a "classes:" line, then "## Heading" sections and paragraphs.
const GUIDES: &[(&str, &str)] = &[
    ("centerboards", include_str!("../editorial/centerboards.md")),
    ("insurance", include_str!("../editorial/insurance.md")),
];
/// Guides every class page links to, whatever the class
const FOR_EVERY_CLASS: &[&str] = &["insurance"];

/// An explainer page as (title, HTML), or None for an unknown slug.
pub fn guide(slug: &str) -> Option<(String, String)> {
    let text = GUIDES.iter().find(|(s, _)| *s == slug)?.1;
    let mut title = String::new();
    let mut h = String::new();
    let mut cur = String::new();
    let flush = |cur: &mut String, h: &mut String| if !cur.is_empty() { *h += &format!("<p>{}</p>", esc(cur)); cur.clear(); };
    for line in text.lines() {
        let l = line.trim();
        if let Some(t) = l.strip_prefix("## ") { flush(&mut cur, &mut h); h += &format!("<h2>{}</h2>", esc(t)); }
        else if let Some(t) = l.strip_prefix("# ") { title = t.to_string(); }
        else if l.starts_with("classes:") || l.starts_with("<!--") { continue; }
        else if l.is_empty() { flush(&mut cur, &mut h); }
        else { if !cur.is_empty() { cur.push(' '); } cur += l; }
    }
    flush(&mut cur, &mut h);
    let body = format!(r#"<article class="report"><p class="kicker">Nala Guide</p><h1>{}</h1>{h}</article>"#, esc(&title));
    Some((title, body))
}

/// The explainers a class page links to, as (slug, title): those whose "classes:" line names the class,
/// every FOR_EVERY_CLASS guide, and the centerboard guide for any class with CB, C/B or centerboard in its name.
pub fn guides_for(class_label: &str) -> Vec<(&'static str, String)> {
    let mut out = Vec::new();
    for (slug, text) in GUIDES {
        let named = text.lines().find_map(|l| l.trim().strip_prefix("classes:"))
            .map(|l| l.split(';').any(|c| c.trim().eq_ignore_ascii_case(class_label.trim()))).unwrap_or(false);
        if named || FOR_EVERY_CLASS.contains(slug) || (*slug == "centerboards" && crate::checks::is_cb_name(class_label)) {
            let title = text.lines().find_map(|l| l.strip_prefix("# ")).unwrap_or(slug).to_string();
            out.push((*slug, title));
        }
    }
    out
}

/// Every explainer slug, for the sitemap.
pub fn guide_slugs() -> impl Iterator<Item = &'static str> { GUIDES.iter().map(|(s, _)| *s) }

/// A designer's write-up as HTML paragraphs ("" when none). `name` is the designer's name in the data.
pub fn bio(name: &str) -> String {
    let mut on = false;
    let mut paras: Vec<String> = Vec::new();
    let mut cur = String::new();
    for line in BIOS.lines() {
        if let Some(h) = line.strip_prefix("## ") {
            if on { break; }
            on = h.trim().eq_ignore_ascii_case(name.trim());
            continue;
        }
        if !on || line.starts_with('#') { continue; }
        if line.trim().is_empty() {
            if !cur.is_empty() { paras.push(std::mem::take(&mut cur)); }
        } else {
            if !cur.is_empty() { cur.push(' '); }
            cur += line.trim();
        }
    }
    if !cur.is_empty() { paras.push(cur); }
    paras.iter().map(|p| format!("<p>{}</p>", esc(p))).collect()
}

/// Further-reading links for a class or designer, as list items ("" when none).
pub fn reading(key: &str) -> String {
    let mut r = csv::Reader::from_reader(READING.as_bytes());
    let mut out = String::new();
    for row in r.records().flatten() {
        if !row.get(0).unwrap_or("").trim().eq_ignore_ascii_case(key.trim()) { continue; }
        let (title, publ, url, sum) = (row.get(1).unwrap_or(""), row.get(2).unwrap_or(""), row.get(3).unwrap_or(""), row.get(4).unwrap_or(""));
        if !url.starts_with("https://") && !url.starts_with("http://") { continue; }
        out += &format!(r#"<li><a href="{}" rel="noopener" target="_blank">{}</a> <small class="muted">({})</small>{}</li>"#,
            esc(url), esc(title), esc(publ), if sum.is_empty() { String::new() } else { format!(" — {}", esc(sum)) });
    }
    out
}

#[cfg(test)]
mod tests {
    #[test]
    fn bios_and_reading() {
        assert!(super::bio("Ted Hood Design Group").contains("Courageous"));
        assert!(super::bio("Hank Hinckley").matches("<p>").count() == 2);
        assert!(super::bio("Nobody").is_empty());
        assert!(super::reading("Hinckley Bermuda 40").contains("maineboats.com"));
        assert_eq!(super::reading("Sparkman & Stephens").matches("<li>").count(), 5);
    }

    #[test]
    fn guides() {
        let (title, body) = super::guide("centerboards").unwrap();
        assert!(title.starts_with("Centerboards"));
        assert!(body.contains("<h2>The catch</h2>") && !body.contains("classes:") && !body.contains("<!--"));
        assert!(super::guide("nope").is_none());
        // centerboard guide where it fits, the insurance guide on every class
        assert_eq!(super::guides_for("Hinckley Bermuda 40").len(), 2);
        assert_eq!(super::guides_for("Hinckley Sou'wester Sloop C/B").len(), 2);
        let lh: Vec<_> = super::guides_for("Little Harbor 54").into_iter().map(|g| g.0).collect();
        assert_eq!(lh, ["insurance"]);
        let (t, b) = super::guide("insurance").unwrap();
        assert!(t.starts_with("Insuring a classic yacht") && b.contains("<h2>Agreed value or actual cash value</h2>") && !b.contains("<!--"));
    }
}
