# Specs, performance ratios and ratings

Not new scope: this makes the "specs" already in the data model explicit and typed.

## 1. Specs (stored per mark, then per hull as built, then as changed by refits)
| Group | Fields | Notes |
|---|---|---|
| Dimensions | LOA, LOD (on deck), LWL, beam, draft (and board-up / board-down for centerboarders), air draft / mast height above water | Store both imperial and metric, or one canonical unit + conversion |
| Weight | Displacement (light ship and/or half-load: record which), ballast weight, ballast type (lead / iron / internal / external) | Ballast type also feeds vintage issues |
| Rig | Rig type, sail area (main, foretriangle, mizzen, total), I, J, P, E, (mizzen P/E) | Needed for ratios and ratings |
| Hull | Keel type (full / long fin / fin / keel-centerboard), rudder type, hull material, deck material, core | |
| Tonnage | Gross and net register tonnage (USCG documentation) | Official figures, from documentation records |
| Machinery & tanks | Engine make/model/HP (original + current), fuel, water, holding | Current values come from refits |
| Accommodation | Berths, heads, headroom | |

Each value carries a **source** (brochure, class association, designer's plan, measurement certificate, sailboatdata.com, owner) and a **basis** (designed, as-built, measured, after refit).

## 2. Derived ratios (computed, not typed in)
| Ratio | Formula (imperial) | What it tells a buyer |
|---|---|---|
| Hull speed | 1.34 × √LWL (ft) knots | Theoretical displacement speed |
| Displacement/Length (D/L) | (disp. lb / 2240) / (0.01 × LWL ft)³ | Heavy vs light for her length |
| Sail Area/Displacement (SA/D) | SA ft² / (disp. ft³)^(2/3), with disp. ft³ = lb / 64 | Power; light-air performance |
| Ballast ratio | ballast / displacement | Stiffness (with ballast type and depth) |
| Capsize Screening Formula (CSF) | beam ft / (disp. ft³)^(1/3) | < 2.0 traditionally considered suited to offshore |
| Motion Comfort Ratio (Brewer) | disp. lb / (0.65 × (0.7 × LWL + 0.3 × LOA) × beam^1.33) | Higher = easier motion in a seaway |
| LWL/LOA | LWL / LOA | Overhangs: classic look vs sailing length |
| Angle of vanishing stability (AVS / LPS) | From stability curves when available (ORC certificates, designer data); not computed from a formula | The best offshore-safety number, if it exists |

Rules:
- Ratios are computed in the database (virtual columns or views) and recomputed when specs change (refit, re-rig, re-power).
- Always show which displacement basis was used. Published figures vary a lot between sources.
- CSF and Brewer's ratio are rules of thumb. Label them that way next to AVS.

## 3. Ratings and handicaps (history, not a single number)
| Rating | What | Notes |
|---|---|---|
| **PHRF** | Performance handicap, seconds per mile | **Regional and fleet-specific** (e.g. PHRF New England vs Florida); varies by sail/rig config; changes over time |
| ORC | Measurement-based rating | Public certificate data often includes stability info (helps AVS) |
| ORR | Offshore rating rule (Newport–Bermuda etc.) | |
| IRC | UK/European rule | |
| CCA | Historic Cruising Club of America rule | The rule many classics (including the Bermuda 40 era) were designed around; explains their shapes |
| MORC / others | Historic | |

Each rating record: hull (or class/mark default), rule, value, region/fleet, configuration (sails, prop, rig), certificate number, issue date, source. Shows the trend over time and per configuration.

## 4. Member use
- Compare hulls and marks side by side (specs, ratios, ratings).
- Filters in the buyer questionnaire: draft limit, offshore suitability (CSF / AVS / comfort ratio), light-air performance (SA/D), PHRF range for club racers.
- "Changed by refit" markers: e.g. a re-rig raises SA/D and PHRF moves.

## 5. Demo pieces
- **Rust (week 2–3):** a `ratios` module with unit tests (hull speed, D/L, SA/D, CSF, comfort ratio, LWL/LOA), plus unit conversion. Small, testable, shows correctness.
- **PostgreSQL:** generated columns for ratios; a view that compares Bermuda 40 marks; a ratings history table with PHRF by region.
