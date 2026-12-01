//! Editorial text kept in the repo (code/console/editorial/): designer write-ups and further-reading links.
//! BJ's words, checked before they go in; links only for other people's articles, never their text.

use crate::esc;

const BIOS: &str = include_str!("../editorial/designers.md");
const READING: &str = include_str!("../editorial/reading.csv");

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
}
