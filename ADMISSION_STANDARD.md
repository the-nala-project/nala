# Admission standard: which boats get into The Nala Project

Decision 23 (Nov 25, 2026). Bernard's rule: **careful admission standards**. Letting one production builder in (Sabre) opens the door to others (Tartan, Gozzard, Pacific Seacraft, Cal, Columbia), so admission is earned **model by model, never by brand**.

## 1. Pedigree tiers (shown to members on every hull)
| Tier | Meaning | Examples |
|---|---|---|
| **1: Custom / one-off** | Built to one owner's brief | Lyman-Morse (ANNA), Brooklin Boat Yard, Hinckley custom builds; **Spirit Yachts** (UK; Hinckley-equivalent, all sizes; few in the USA) |
| **2: Semi-custom, limited run** | Small numbers, owner-specified details | Hinckley (Bermuda 40), Little Harbor (LAMLASH), Morris, Lyman-Morse Seguin series (NALA); Hallberg-Rassy, Baltic Yachts, Rustler Yachts, Leonardo Yachts Eagle (to be added) |
| **3: Premium production, admitted models only** | Larger production runs; only models that pass §3 | Candidates: Sabre, Tartan, Gozzard, Pacific Seacraft; Cal 40; Columbia 50 |

Tiers 1 and 2 are admitted by builder/designer reputation, plus the hard rules in §2. Tier 3 must also pass the points test in §3.

## 2. Hard rules (all tiers, all required)
1. **35 ft LOA or more.** **Exception, the Tartan 34C (decision 84):** the S&S-designed Tartan 34C (1968–78) is admitted at its 34 ft 5 in, the only single-model exception, kept for sentimental reasons (BJ owned JESSICA); it also counts as meeting rule 2. **Exception, the "Morris rule" (decision 46):** boats by **Morris, Shannon and Hinckley** are exempt from the LOA rule at any length (e.g. Morris Frances 26, Linda 28, Leigh 30). The exemption covers LOA only; every other hard rule still applies. Only BJ adds builders to this exemption.
2. **$200K or more all-in** (purchase plus estimated restoration; decision 13), **or** on the pedigree exception list (§4).
3. **Not built in mainland China**, judged per hull by build country (decision 7). Taiwan builds are allowed. **Exception (decision 29): Hong Kong builds completed before the July 1, 1997 handover are allowed.** Hong Kong builds from the handover on count as China. Hulls built during 1997 go to curator review with the build or launch date.
4. **Not a banned brand.**
5. **Not ferro-cement** (decision 26). Other materials follow §7.1.

### Banned brands (never admitted, any model)
| Brand | Added | By |
|---|---|---|
| Hunter | Nov 25, 2026 | Bernard |
| Catalina | Nov 25, 2026 | Bernard |
| Beneteau | Nov 25, 2026 | Bernard |
| Jeanneau | Nov 25, 2026 | Bernard |
| Bavaria | Nov 25, 2026 | Bernard |
| Island Packet | Nov 26, 2026 | BJ (mass-produced, heavy and slow; built around big cabins, not sailing pedigree) |

Only Bernard adds brands to this list.

## 2a. Build-origin preference (decision 30)
A ranking used in matching, search order and the hull page. It is **not** an admission rule and is separate from the pedigree tiers.
| Origin rank | Build origin | Examples |
|---|---|---|
| **1 · Maine / New England** | Maine, NH, MA, RI, CT (a boatbuilding capital) | Hinckley, Lyman-Morse, Brooklin, Morris, Hodgdon (ME); **Ted Hood / Little Harbor yards in RI and Marblehead before production moved to Taiwan**; Herreshoff (RI); Concordia Co. (MA) |
| **1 · Pacific Northwest** | Washington, Oregon, British Columbia (the other boatbuilding capital) | Pacific Northwest yards (to curate) |
| **2** | Rest of USA | |
| **3** | Rest of Canada | |
| **4** | Europe | Swan, Abeking & Rasmussen, Dutch yards (Claasen, VMG…) |
| **5** | Hong Kong (pre-1997) and Taiwan | Cheoy Lee, American Marine; Taiwan-built Little Harbors |

**Named builder overrides (rank 1, "Maine boost"):** **Tartan** (built in Ohio, ranked with Maine by Bernard's call, Nov 25). Only Bernard adds overrides.

Set by Bernard, Nov 25, 2026. Note: the brand's home doesn't count; the hull's build location does. E.g. Concordia yawls built by A&R in Germany rank 4, and Little Harbors with Taiwan-built hulls rank 5.

## 3. Pedigree points (Tier 3 needs 3 of 6)
| # | Test | What counts |
|---|---|---|
| P1 | **Named designer** with a track record | e.g. S&S, Hood, Tripp, Lapworth, Perry, Crealock, Stephens Waring |
| P2 | **Recognition** | Sailboat Hall of Fame, a notable race record, design awards |
| P3 | **Limited run** | Low hull count for that model (a few hundred at most, not thousands) |
| P4 | **Build-quality reputation** | Surveyor and class consensus, documented |
| P5 | **Holds its value** | Resale well above class average for its age |
| P6 | **Active owners' association** or class registry | Website, roster, events |

Every point needs a source, like any other fact in the project.

## 4. Pedigree exception list
Icons admitted even below the $200K all-in floor, because buyers and owners want their history. Each entry needs Bernard's approval.
- Hinckley Bermuda 40 (decision 13)
- Cal 40 (pending scoring)

## 5. Process
1. **Bernard's call comes first.** His judgement on whether a model is a pedigree boat is the starting point. Claude checks the facts (hull counts, race results, designer, prices) and records the sources.
2. **Score** the model against §2 and, for Tier 3, §3.
3. **Log** the admission in the `model_admission` table: tier, points met, reasons, sources, date, who approved.
4. **Rejected** models are logged too, with the reason, so the same debate doesn't happen twice.
5. **Review:** a model can be re-scored if new evidence turns up; the history is kept.

## 6. First scored examples (facts to be verified with sources)
| Model | Designer | Tier | Points met (to verify) | Result |
|---|---|---|---|---|
| **Columbia 50** | Bill Tripp (1960s) | 3 | P1 designer (Tripp); P3 limited run vs Columbia's mass-market models; P2 offshore racing history | **Admitted** (Bernard, Nov 25). Most other Columbia models: not admitted |
| **Cal 40** | Bill Lapworth (1960s) | 3, plus exception list | P1 designer (Lapworth); P2 Transpac record and Sailboat Hall of Fame (to verify); P6 active class association | **Admitted** subject to verification |
| Cal 39 | to check | | Bernard flagged it as a hull to track; whether the Hall of Fame boat is the Cal 39 or the Cal 40 is to be checked | Pending |
| Sabre (larger models only) | various | 3 | P4 build quality, P5 resale, P6 owners; score per model | Pending, per model |
| Tartan, Gozzard, Pacific Seacraft | various | 3 | Score per model | Pending |
| **Shannon** (Bristol, RI), **Bristol Yachts** (RI) | various | 3 | Bernard: "solid 3rd tier"; score per model | Pending, per model |
| Any Hunter, Catalina, Beneteau, Jeanneau or Bavaria | | | | **Banned** |

## 7. Outliers: the other 20% (decision 26, Nov 25, 2026)
The tiers and points cover about 80% of boats (series-built and semi-custom hulls from known yards). The rest need their own route. Outliers are admitted **one hull at a time**, never by model, and always through curator review.

### 7.1 Hull material policy
| Material | Policy | Extra evidence required | Status |
|---|---|---|---|
| Fiberglass (solid, cored, infused) | Allowed | Normal rules | Bernard |
| Wood: **traditional plank construction** (carvel, plank-on-frame, lapstrake, strip) | Allowed. **Graded only on expert evidence** (WOODEN_BOATS.md, decision 28); otherwise provenance only | Wood-surveyor report ≤5 yrs or documented restoration by a recognized wood yard | Bernard |
| Wood: cold-molded veneer (e.g. ANNA) | Allowed | Builder or designer documentation of the laminate schedule; survey | Bernard |
| Wood: **cold-molded or sheet plywood one-off** | Allowed **only via outlier review** ("can be exquisite or a backyard basket case") | Designer of record, named builder (pro or amateur), build photos or log, survey with moisture/delamination readings | Bernard |
| **Aluminum** | Allowed, case by case | Survey with ultrasonic thickness and corrosion/galvanic check; builder documented (e.g. custom racer yards) | **Bernard: yes** (Nov 25) |
| **Steel** | Allowed, case by case, rare in our region | Survey with ultrasonic thickness readings, especially bilges and under ballast; coating history | **Bernard: yes** (Nov 25) |
| **Ferro-cement** | **Banned, never admitted** | n/a | Bernard |

### 7.1a Sub-class: Dutch round-bilge steel and aluminum yachts (Bernard, Nov 25)
"A whole sub-class of mostly Dutch-built, beautiful round-bilge steel and aluminum boats": classic looks, metal hulls, built by Northern European yards.
- **Designers to start with:**
  - **Andre Hoek** (Hoek Design, founded 1986): Classic, *Truly Classic* and Semi Classic ranges. Hoek designs, other yards build.
  - **Olivier van Meer:** the *Puffin* and *Goodvaer* lines.
- **Yards to start with (to verify per hull):**
  - **Claasen Shipyards** (most associated with Truly Classic).
  - Holland Jachtbouw, Vitters, Royal Huisman, Dutch Built Yachts.
  - **VMG Yachtbuilders, Enkhuizen** (Puffin; an older Puffin 47 listing names De Gier en Bezaan).
- Correction to the brief: the Puffins are an Olivier van Meer design, not Hoek. Both are Dutch and both work in steel and aluminum.
- **Admission:**
  - Tier 1 or 2 by build type.
  - Metal-hull survey evidence per §7.1.
  - In the catalog when the hull is in our launch region (East/Gulf/Caribbean, decision 22) or on a member's watchlist.

### 7.2 One-off route (Tier 1 "outlier review")
A one-off is admitted when it passes the hard rules (§2) **and** all four checks:
1. **Designer of record** is known and documented (drawings, design number or designer's list). A known designer is required; an unknown designer is not admitted.
2. **Builder identified**: a professional yard (any reputation). **No amateur design/build boats** (Bernard, Nov 25). Defunct or poor-reputation yards are allowed, but the yard's reputation is shown on the hull page.
3. **Build-quality evidence** from at least one of: a recent survey (≤5 years), a documented refit by a known yard, a builder or designer statement, or press coverage of the build.
4. **Curator approval** with written reasons (logged as an event, CURATION_USE_CASES UC-5).

Shown to members as a **build-quality flag**, so a buyer always sees the risk:
- `pro-reputable`
- `pro-defunct`
- `pro-poor-reputation`
- `amateur` (not admitted)

### 7.3 Motorsailers and big twin-screw sailing yachts
Allowed (Bernard). Some of Ted Hood's larger boats are twin-screw and motor like cabin cruisers.
- Must have a **pedigree designer** (P1) and still be a sailing yacht by design.
- **Sail check (Bernard, Nov 25):** sail area/displacement ratio ≥ 12. This keeps out trawlers with a token mast. The curator can override with reasons.
- Shown as hull type `motorsailer` with propulsion details (single/twin screw, hp, range), so motorsailer buyers can filter for them and pure-sail buyers can filter them out.

### 7.4 Open questions
None. All outlier questions decided by Bernard on Nov 25, 2026 (decisions 26 and 27).

### 7.5 Traditional wooden boats (Bernard, Nov 25; **refined by decision 28: graded only on expert evidence, see WOODEN_BOATS.md**)
Bernard: *"I do not know classic wooden boats nor traditional wooden boat construction well enough to curate properly."*

**Applies to:**
- Carvel, plank-on-frame, lapstrake and other traditional wood.
- Boats in constant restoration.
- Classes on the bubble: **Concordia yawls** (A&R-built), Herreshoff Manufacturing boats, L. Francis Herreshoff designs, and the traditional schooners of builders like Bud McIntosh.

**The line:**
- **Tracked:** hull identity, names, history, regattas, press, media, listings. Facts and provenance only; history is safe to record without expert judgement.
- **Not graded** in v1: no condition or restoration grade, no restoration-cost estimate, no tier/points admission, no buyer matching.
- Shown to members as **"Traditional wood: provenance only (not yet curated)"**.

**Unlocks when:**
- A **wooden-boat expert curator** joins (e.g. a wooden-boat surveyor or a builder from that world), or Bernard decides he is ready.
- Then a decision opens a Phase-2 "traditional wood" track with its own restoration-cost model (refastening, reframing, replanking, rot repair).

**Not affected:** modern engineered wood (cold-molded veneer, wood-epoxy composites like ANNA) stays in v1 under §7.1.

**Personal connection:** Bernard visited Bud McIntosh's schooner builds at his shed in Eliot, Maine; his father was friends with McIntosh. Worth a story, and possibly a contact path into the wooden-boat community when this phase opens.


## Power boats (decision 58, BJ Nov 26, 2026)
High-end power boats are out of scope in all cases, however fine. The list lives in ref.power_exclusion and BJ edits it in the console (Design catalog tab). Seed: Hunt, Grand Banks, Fleming, Palm Beach, Talaria; Hinckley Picnic Boat, Little Harbor WhisperJet, Sabre Salon Express.
