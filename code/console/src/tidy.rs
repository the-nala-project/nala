//! Public class pages, kept short: a jump menu to the sections, and long tables folded behind "Show all N" (no JavaScript).
//! Nothing is taken out: every row stays in the page, and a folded row prints.

const CSS: &str = r#"<style>.fold>input{position:absolute;opacity:0;pointer-events:none}
.fold>label{display:inline-block;margin:10px 0;padding:8px 16px;border:1px solid var(--brass);border-radius:4px;background:var(--panel);color:var(--accent);cursor:pointer;font-weight:600}
.fold{position:relative} .fold>input:focus-visible~label{outline:2px solid var(--accent);outline-offset:2px} .fold>input:checked~label .all,.fold>input:not(:checked)~label .few{display:none}
@media screen{.fold5>input:not(:checked)~table tr:nth-child(n+7),.fold15>input:not(:checked)~table tr:nth-child(n+17){display:none}}
nav.jump{display:flex;flex-wrap:wrap;gap:6px 8px;margin:18px 0;background:none;border:0;padding:0;max-height:none;overflow:visible}
nav.jump a{padding:6px 12px;border:1px solid var(--line);border-radius:16px;background:var(--panel);color:var(--accent);text-decoration:none;font-size:14px}
nav.jump a:hover{border-color:var(--brass)} h2[id],section[id]{scroll-margin-top:12px}</style>"#;

/// Headings the menu offers, as they begin on the page, and the short name shown
const MENU: &[(&str, &str, &str)] = &[
    ("Curator's notes", "notes", "Curator's notes"), ("Specifications", "specs", "Specifications"), ("Known survivors", "survivors", "Survivors"),
    ("Asking prices", "prices", "Prices"), ("Equipment", "equipment", "Equipment"), ("Systems and refits", "systems", "Systems and refits"),
    ("Hulls on file", "hulls", "Hulls"), ("Racing", "racing", "Racing"), ("Similar classes", "similar", "Similar classes"), ("Class journal", "class-journal", "Journal"),
];

pub fn class_page(body: &str) -> String {
    let body = fold_tables(body);
    let (mut out, mut rest, mut links) = (String::with_capacity(body.len() + 4096), body.as_str(), Vec::new());
    let mut first = None;
    while let Some(i) = rest.find("<h2>") {
        out += &rest[..i];
        first.get_or_insert(out.len());
        rest = &rest[i + 4..];
        match MENU.iter().find(|(h, id, _)| rest.starts_with(h) && !links.iter().any(|(l, _)| l == id)) {
            Some((_, id, name)) => { out += &format!(r#"<h2 id="{id}">"#); links.push((*id, *name)); }
            None => out += "<h2>",
        }
    }
    out += rest;
    // at the top, above the headline figures
    if let (Some(at), true) = (out.find(r#"<div class="kpis">"#).or(first), links.len() > 2) {
        // BJ Dec 29 2026: her film sat at the bottom with nothing at the top pointing to it
        let watch = if out.contains(r#"<p id="watch">"#) { r##"<a href="#watch">&#9654; Watch the film</a>"## } else { "" };
        let nav: String = std::iter::once(watch.to_string()).chain(links.iter().map(|(id, name)| format!(r##"<a href="#{id}">{name}</a>"##))).collect();
        out.insert_str(at, &format!(r#"<nav class="jump" aria-label="On this page">{nav}</nav>"#));
    }
    CSS.to_string() + &out
}

/// A table of more than 20 rows shows its first 15; the wordy "What owners have fitted" shows 5 of more than 6
fn fold_tables(body: &str) -> String {
    let (mut out, mut rest, mut n) = (String::with_capacity(body.len() + 4096), body, 0);
    while let Some(i) = rest.find("<table>") {
        let Some(end) = rest[i..].find("</table>").map(|j| i + j + 8) else { break };
        let (before, table) = (&rest[..i], &rest[i..end]);
        out += before;
        let head = out.rfind("<h2>").map(|h| &out[h + 4..]).unwrap_or("");
        let rows = table.matches("<tr").count().saturating_sub(1);
        let (show, noun) = match head {
            h if h.starts_with("Hulls on file") => (15, "hulls"),
            h if h.starts_with("What owners have fitted") && rows > 6 => (5, "items"),
            _ => (15, "rows"),
        };
        // only a table with a heading row, and nothing nested in it, is folded
        if (show == 5 || rows > 20) && table.starts_with("<table><tr><th") && table[7..].find("<table").is_none() {
            n += 1;
            out += &format!(r#"<div class="fold fold{show}"><input type="checkbox" id="fold{n}">{table}<label for="fold{n}"><span class="all">Show all {rows} {noun}</span><span class="few">Show fewer</span></label></div>"#);
        } else { out += table; }
        rest = &rest[end..];
    }
    out + rest
}

#[cfg(test)]
mod tests {
    use super::*;
    fn page(n: usize) -> String {
        let rows: String = (0..n).map(|i| format!("<tr><td>boat {i}</td></tr>")).collect();
        format!("<h2>Specifications across</h2><p>x</p><h2>Asking prices</h2><h2>Hulls on file ({n})</h2><table><tr><th>Boat</th></tr>{rows}</table><h2>Other</h2>")
    }
    #[test]
    fn long_table_folds_and_keeps_every_row() {
        let h = class_page(&page(115));
        assert!(h.contains("Show all 115 hulls") && h.contains(r##"<a href="#hulls">Hulls</a>"##) && h.contains(r#"<h2 id="hulls">"#));
        for i in 0..115 { assert!(h.contains(&format!("<td>boat {i}</td>"))); }
    }
    #[test]
    fn film_gets_a_button_at_the_top() {
        let h = class_page(&format!("{}<p id=\"watch\"><b>Watch</b></p>", page(3)));
        let (nav, film) = (h.find(r##"href="#watch""##).unwrap(), h.find(r#"<p id="watch">"#).unwrap());
        assert!(nav < film && !class_page(&page(3)).contains("#watch"));
    }
    #[test]
    fn short_table_is_left_alone() { assert!(!class_page(&page(20)).contains("Show all")); }
}
