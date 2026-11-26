//! Admission checks (ADMISSION_STANDARD.md §2 hard rules).
//! Rule 1: LOA 35 ft or more. A missing LOA goes to the curator, never silently dropped.
//! Morris rule (decision 46): Morris, Shannon and Hinckley are exempt from rule 1.

use crate::listing::Listing;

pub const MIN_LOA_FT: f64 = 35.0;
pub const LOA_EXEMPT_MAKES: [&str; 3] = ["Morris", "Shannon", "Hinckley"];

#[derive(Debug, PartialEq)]
pub enum Verdict {
    Pass,
    Exempt(String),
    Fail(String),
    Review(String),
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
}
