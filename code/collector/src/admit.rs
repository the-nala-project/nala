//! Admission checks (ADMISSION_STANDARD.md §2 hard rules).
//! Rule 1: LOA 35 ft or more. A missing LOA goes to the curator, never silently dropped.

use crate::listing::Listing;

pub const MIN_LOA_FT: f64 = 35.0;

#[derive(Debug, PartialEq)]
pub enum Verdict {
    Pass,
    Fail(String),
    Review(String),
}

pub fn loa_check(l: &Listing) -> Verdict {
    match l.loa_ft {
        Some(loa) if loa >= MIN_LOA_FT => Verdict::Pass,
        Some(loa) => Verdict::Fail(format!("LOA {loa} ft is under {MIN_LOA_FT} ft")),
        None => Verdict::Review("no LOA on the page".to_string()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn boat(loa: Option<f64>) -> Listing {
        Listing {
            loa_ft: loa,
            ..Default::default()
        }
    }

    #[test]
    fn loa_rule() {
        assert_eq!(loa_check(&boat(Some(36.25))), Verdict::Pass);
        assert_eq!(loa_check(&boat(Some(35.0))), Verdict::Pass); // exactly 35 passes
        assert!(matches!(loa_check(&boat(Some(34.9))), Verdict::Fail(_)));
        assert!(matches!(loa_check(&boat(None)), Verdict::Review(_)));
    }
}
