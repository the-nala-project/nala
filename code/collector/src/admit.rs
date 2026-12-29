//! Admission checks (ADMISSION_STANDARD.md §2 hard rules).
//! Rule 1: LOA 35 ft or more. A missing LOA goes to the curator, never silently dropped.
//! Morris rule (decision 46): Morris, Shannon and Hinckley are exempt from rule 1.
//! Rule 4: not a banned brand (ADMISSION_STANDARD §2 table; ref.banned_brand). Only BJ adds brands.

use crate::listing::Listing;

pub const MIN_LOA_FT: f64 = 35.0;
pub const LOA_EXEMPT_MAKES: [&str; 3] = ["Morris", "Shannon", "Hinckley"];
/// Builders with their own floor (BJ Nov 30 2026; ref.builder_min_loa, migration 44): very high-end daysailers from 29 ft
pub const MAKE_MIN_LOA: [(&str, f64); 2] = [("alerion", 29.0), ("spirit yacht", 29.0)];
/// Builders with a ceiling (BJ Dec 28 2026: Spirit Yachts "nothing over 70'", then 72 ft the same evening; their superyachts stay out)
pub const MAKE_MAX_LOA: [(&str, f64); 1] = [("spirit yacht", 72.0)];
pub const BANNED_BRANDS: [&str; 6] = ["Hunter", "Catalina", "Beneteau", "Jeanneau", "Bavaria", "Island Packet"];

#[derive(Debug, PartialEq)]
pub enum Verdict {
    Pass,
    Exempt(String),
    Fail(String),
    Review(String),
}

// All hard rules in order: a banned brand fails first, then the LOA rule
pub fn admit(l: &Listing) -> Verdict {
    match brand_check(l) {
        Verdict::Pass => match center_console_check(l) { Verdict::Pass => loa_check(l), other => other },
        other => other,
    }
}

// Rule 4: "Hunter" or "Hunter Marine" both count as Hunter
pub fn brand_check(l: &Listing) -> Verdict {
    let Some(make) = &l.make else {
        return Verdict::Review("no make on the page".to_string());
    };
    let m = make.to_lowercase();
    for b in BANNED_BRANDS {
        let b = b.to_lowercase();
        if m == b || m.starts_with(&format!("{b} ")) {
            return Verdict::Fail(format!("banned brand: {make}"));
        }
    }
    Verdict::Pass
}

/// BJ (Nov 30 2026): center consoles only from 40 ft; under 40 they are mass-market (the big ones run to millions)
pub fn center_console_check(l: &Listing) -> Verdict {
    let text = format!("{} {}", l.model.as_deref().unwrap_or(""), l.source_url).to_lowercase().replace(['-', '_'], " ");
    let cc = text.contains("center console") || text.contains("centre console") || text.split_whitespace().any(|w| w == "cc");
    match l.loa_ft {
        Some(loa) if cc && loa < 40.0 => Verdict::Fail(format!("center console of {loa} ft: center consoles only from 40 ft")),
        _ => Verdict::Pass,
    }
}

pub fn loa_check(l: &Listing) -> Verdict {
    let exempt = match &l.make {
        Some(make) => LOA_EXEMPT_MAKES.iter().any(|e| e.eq_ignore_ascii_case(make)),
        None => false,
    };
    let make = l.make.as_deref().unwrap_or("").to_lowercase();
    let floor = MAKE_MIN_LOA.iter().find(|(m, _)| make.contains(m) || (*m == "spirit yacht" && make == "spirit")).map(|(_, f)| *f);
    let ceiling = MAKE_MAX_LOA.iter().find(|(m, _)| make.contains(m) || (*m == "spirit yacht" && make == "spirit")).map(|(_, c)| *c);
    match l.loa_ft {
        Some(loa) if ceiling.is_some_and(|c| loa > c) => Verdict::Fail(format!("{} over {} ft (BJ Dec 28 2026)", l.make.as_deref().unwrap_or(""), ceiling.unwrap_or(0.0))),
        Some(loa) if loa >= MIN_LOA_FT => Verdict::Pass,
        Some(loa) if floor.is_some_and(|f| loa >= f) => Verdict::Exempt(format!("{} admitted from {} ft (BJ)", l.make.as_deref().unwrap_or(""), floor.unwrap_or(0.0))),
        _ if exempt => Verdict::Exempt("Morris rule: builder exempt from the 35 ft LOA rule".to_string()),
        Some(loa) => Verdict::Fail(format!("LOA {loa} ft is under {MIN_LOA_FT} ft")),
        None => Verdict::Review("no LOA on the page".to_string()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn boat(make: &str, loa: Option<f64>) -> Listing {
        Listing { make: Some(make.to_string()), loa_ft: loa, ..Default::default() }
    }

    #[test]
    fn loa_rule() {
        assert_eq!(loa_check(&boat("Gozzard", Some(37.0))), Verdict::Pass);
        assert_eq!(loa_check(&boat("Gozzard", Some(35.0))), Verdict::Pass); // exactly 35 passes
        assert!(matches!(loa_check(&boat("Gozzard", Some(34.9))), Verdict::Fail(_)));
        assert!(matches!(loa_check(&boat("Gozzard", None)), Verdict::Review(_)));
    }

    #[test]
    fn center_consoles_from_40_ft() {
        let mut b = boat("Viking", Some(38.0)); b.model = Some("38 Center Console".into());
        assert!(matches!(admit(&b), Verdict::Fail(_)));
        b.loa_ft = Some(52.0);
        assert_eq!(admit(&b), Verdict::Pass);
        let mut s = boat("Hinckley", Some(36.0)); s.model = Some("Picnic Boat".into());
        assert_eq!(center_console_check(&s), Verdict::Pass);
    }
    #[test]
    fn alerion_and_spirit_from_29_ft() {
        assert!(matches!(loa_check(&boat("Alerion", Some(33.0))), Verdict::Exempt(_)));
        assert!(matches!(loa_check(&boat("Alerion Yachts", Some(28.25))), Verdict::Fail(_)));
        assert!(matches!(loa_check(&boat("Spirit Yachts", Some(30.0))), Verdict::Exempt(_)));
        assert_eq!(loa_check(&boat("Spirit Yachts", Some(72.0))), Verdict::Pass);   // BJ Dec 28: up to 72 ft
        assert!(matches!(loa_check(&boat("Spirit Yachts", Some(74.0))), Verdict::Fail(_)));
        assert!(matches!(loa_check(&boat("Spirit Yachts", Some(100.0))), Verdict::Fail(_)));
        assert!(matches!(loa_check(&boat("Spirit", Some(111.0))), Verdict::Fail(_)));
        assert!(matches!(loa_check(&boat("Sabre", Some(30.0))), Verdict::Fail(_)));
    }
    #[test]
    fn morris_rule() {
        assert!(matches!(loa_check(&boat("Morris", Some(26.0))), Verdict::Exempt(_)));
        assert!(matches!(loa_check(&boat("SHANNON", Some(28.0))), Verdict::Exempt(_)));
        assert!(matches!(loa_check(&boat("Hank Hinckley", Some(30.0))), Verdict::Fail(_))); // different builder
        assert_eq!(loa_check(&boat("Morris", Some(36.25))), Verdict::Pass); // big enough anyway
    }

    #[test]
    fn banned_brands() {
        assert!(matches!(admit(&boat("Island Packet", Some(29.0))), Verdict::Fail(_)));
        assert!(matches!(admit(&boat("hunter marine", Some(40.0))), Verdict::Fail(_))); // big but banned
        assert_eq!(admit(&boat("Huntington", Some(40.0))), Verdict::Pass); // not "Hunter"
        assert!(matches!(admit(&boat("Morris", Some(26.0))), Verdict::Exempt(_)));
        let no_make = Listing { loa_ft: Some(40.0), ..Default::default() };
        assert!(matches!(admit(&no_make), Verdict::Review(_)));
    }
}
