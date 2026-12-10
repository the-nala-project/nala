//! Display order for every public list of hulls, classes, yards and people (BJ Dec 9 2026: "all lists of hulls and other entities
//! appear in alphanumeric order; don't need to be stored that way"). Natural A to Z: case and leading punctuation ignored, and a run of
//! digits compares as a number, so Swan 39 comes before Swan 371 and Morris 38 before Morris 42. Sorting happens here, after the query,
//! never in the database.

use std::cmp::Ordering;

/// Natural, case-insensitive comparison of two names
pub fn natural_cmp(a: &str, b: &str) -> Ordering {
    let (x, y) = (strip(a), strip(b));
    let (mut i, mut j) = (x.chars().peekable(), y.chars().peekable());
    loop {
        match (i.peek().copied(), j.peek().copied()) {
            (None, None) => break,
            (None, Some(_)) => return Ordering::Less,
            (Some(_), None) => return Ordering::Greater,
            (Some(c), Some(d)) if c.is_ascii_digit() && d.is_ascii_digit() => {
                let n: String = std::iter::from_fn(|| i.next_if(|c| c.is_ascii_digit())).collect();
                let m: String = std::iter::from_fn(|| j.next_if(|c| c.is_ascii_digit())).collect();
                let (n1, m1) = (n.trim_start_matches('0'), m.trim_start_matches('0'));
                let o = n1.len().cmp(&m1.len()).then_with(|| n1.cmp(m1));
                if o != Ordering::Equal { return o }
            }
            (Some(c), Some(d)) => {
                let o = fold(c).cmp(&fold(d));
                if o != Ordering::Equal { return o }
                i.next(); j.next();
            }
        }
    }
    a.cmp(b)   // same name but for case or punctuation: a steady order
}

/// Sort any list by a name taken from each item
pub fn sort_by_name<T>(v: &mut [T], name: impl Fn(&T) -> &str) { v.sort_by(|a, b| natural_cmp(name(a), name(b))); }

/// Names we do not hold ("(name not on file)", "Unnamed") go to the end of a list of boats
pub fn boat_cmp(a: &str, b: &str) -> Ordering {
    let blank = |s: &str| s.is_empty() || s.starts_with('(') || s.eq_ignore_ascii_case("unnamed");
    blank(a).cmp(&blank(b)).then_with(|| natural_cmp(a, b))
}

fn strip(s: &str) -> &str { s.trim_start_matches(|c: char| !c.is_alphanumeric()) }

fn fold(c: char) -> char {
    let c = match c { 'à'..='å' | 'À'..='Å' => 'a', 'è'..='ë' | 'È'..='Ë' => 'e', 'ì'..='ï' | 'Ì'..='Ï' => 'i', 'ò'..='ö' | 'Ò'..='Ö' => 'o',
                      'ù'..='ü' | 'Ù'..='Ü' => 'u', 'ç' | 'Ç' => 'c', 'ñ' | 'Ñ' => 'n', c => c };
    c.to_lowercase().next().unwrap_or(c)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn numbers_by_value_and_case_ignored() {
        let mut v = vec!["Swan 371", "swan 39", "Swan 391", "Swan 43 Holland", "Swan 42", "Swan 441", "'Abaco", "Bermuda 40 Mk II", "Bermuda 40", "bertram 35"];
        sort_by_name(&mut v, |s| s);
        assert_eq!(v, ["'Abaco", "Bermuda 40", "Bermuda 40 Mk II", "bertram 35", "swan 39", "Swan 42", "Swan 43 Holland", "Swan 371", "Swan 391", "Swan 441"]);
    }
    #[test]
    fn unnamed_boats_last() {
        let mut v = vec!["(name not on file)", "Zephyr", "Actaea", "Unnamed", "Nala"];
        v.sort_by(|a, b| boat_cmp(a, b));
        assert_eq!(v, ["Actaea", "Nala", "Zephyr", "(name not on file)", "Unnamed"]);
    }
    #[test]
    fn leading_zeros_and_accents() {
        assert_eq!(natural_cmp("Hull 007", "Hull 7"), "Hull 007".cmp("Hull 7"));
        assert_eq!(natural_cmp("Hull 7", "Hull 10"), Ordering::Less);
        assert_eq!(natural_cmp("Éclair", "Edge"), Ordering::Less);
    }
}
