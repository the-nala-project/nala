//! Admission checks (ADMISSION_STANDARD.md §2 hard rules).
//! Rule 1: LOA 35 ft or more. A missing LOA goes to the curator, never silently dropped.
//! Morris rule (decision 46): Morris, Shannon and Hinckley are exempt from rule 1.
//! Rule 4: not a banned brand (ADMISSION_STANDARD §2 table; ref.banned_brand). Only BJ adds brands.

use crate::listing::Listing;

pub const MIN_LOA_FT: f64 = 35.0;
pub const LOA_EXEMPT_MAKES: [&str; 3] = ["Morris", "Shannon", "Hinckley"];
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
        Verdict::Pass => loa_check(l),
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

pub fn loa_check(l: &Listing) -> Verdict {
    let exempt = match &l.make {
        Some(make) => LOA_EXEMPT_MAKES.iter().any(|e| e.eq_ignore_ascii_case(make)),
        None => false,
    };
    match l.loa_ft {
        Some(loa) if loa >= MIN_LOA_FT => Verdict::Pass,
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
