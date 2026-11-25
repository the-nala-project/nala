# Wooden boats: how The Nala Project handles them

Nov 25, 2026. Decision 28 (refines decision 27). Bernard: early Hinckleys and the Abeking & Rasmussen-built Concordias are wood, so wood needs proper treatment, not just "deferred".

## 1. The problem
- Many core pedigree boats are wood:
  - **Early Hinckleys:** every boat before the 1960 B-40, e.g. the Sou'wester 34s (62 built), Sou'wester Jr 30s (9), the wooden Sou'wester 30s and Alden 28 yawls (1945–47) [MBHH-NAME], [SBD-HRH].
  - **All 103 Concordia yawls** (1938–1966; the first 4 built in Massachusetts, 99 by **Abeking & Rasmussen**, 26 of them 41-footers) [WIKI-CY], [CONC-DIR].
  - Herreshoff, Alden, L. Francis Herreshoff, and builders like Bud McIntosh.
- Bernard is a fiberglass/composite expert, **not** a traditional-wood expert. Wood condition is where buyers lose the most money and where judgement matters most.

## 2. The solution: delegated curation
Bernard curates **the evidence**, not the wood. Condition and restoration claims about traditional wood are accepted **only when they come from a recognized wood authority**, and the hull page names that authority.

| Evidence | Who counts as an authority (start list, to grow) | What it can support |
|---|---|---|
| **Survey by a wooden-boat surveyor** (≤ 5 years old) | Surveyors with wood credentials/track record (SAMS/NAMS accredited, known in the classic-wood community) | Condition grade, structural issues, moisture/fastening findings |
| **Documented restoration by a recognized wood yard** | e.g. Brooklin Boat Yard, Rockport Marine, IYRS, Hodgdon, Artisan Boatworks, Hinckley Yacht Services, Concordia Company (the yard), Abeking & Rasmussen; to be curated | What was replaced, when, by whom; restoration level |
| **Class registry** | concordiaboats.com directory (hulls 1–104, every Concordia, owner-corrected) [CONC-DIR]; Herreshoff Marine Museum registry; Hinckley's records | Identity, history, names, owners' notes |
| **WoodenBoat Register of Wooden Boats** | woodenboat.com register entries (builder, year, location per hull) [WB-REG] | Identity and history |
| **Published restoration stories** | WoodenBoat, Off Center Harbor, Classic Boat, yard blogs | Restoration events, costs (signal 8 of the cost model) |

**Rules:**
1. **No authority, no grade.** Without qualifying evidence, a wooden hull shows "Provenance only: condition not assessed".
2. Bernard approves that the evidence is genuine and current; he does not have to judge the planking himself.
3. A grade carries its date and its authority, and it ages: a survey more than 5 years old downgrades to "dated".
4. Expert disagreements are kept as conflicting claims (same as UC-3).
5. A **wood advisor** (a surveyor or builder from that world) is still wanted to review the authority list and the wood fields. The Bud McIntosh connection is one path.

This replaces "tracked, not graded" with **"graded only on expert evidence"**. Admission and buyer matching for wood resume, using these grades.

## 3. What we record for wooden hulls (extra fields)
| Group | Fields | Why buyers care |
|---|---|---|
| Construction type | carvel, lapstrake, strip, cold-molded, plank-on-frame, double-planked, composite (wood/epoxy) | Repair cost and longevity differ hugely |
| Species | planking (e.g. mahogany, cedar, pine), frames (white oak…), keel/backbone, deck | Rot resistance, value |
| Frames | steam-bent / sawn / laminated; % reframed; date | Reframing is a major cost |
| **Fastenings** | bronze / copper rivets / galvanized iron / Monel; **last refastening date and extent** | Iron fastenings and "nail sickness" are a classic money pit |
| Floors and keel bolts | material (bronze, galvanized), replaced (Y/N, date) | Structural integrity |
| Planking | % replanked; date; method | Originality vs soundness |
| Deck | laid teak / canvas / plywood + glass; date | Leaks drive rot |
| Sheathing | original / glassed-over / epoxy-sheathed | **Glassed-over hull = red flag**; epoxy sheathing = depends on method |
| Spars | wood / aluminum / carbon; original Y/N | Classic look vs maintenance |
| Restoration level | maintained → restored → rebuilt → replica (see §4) | Value and authenticity |
| Originality | % original structure (estimate, with source) | Pedigree vs "new boat with old name" |

## 4. Restoration ladder (shown on every wooden hull)
1. **Original, maintained:** continuous care, no major structural replacement.
2. **Restored:** major systems and some structure renewed (refastened, partial reframe or replank), original character kept.
3. **Rebuilt:** most structure new (e.g. >50% frames or planking); same lines, name and documents.
4. **Replica / re-creation:** new boat to old lines; shown with its own history, never as the original.

## 5. Restoration-cost model: wood signals (adds to RESTORATION_COST_MODEL)
- Job catalog for wood:
  - Refasten (per plank-foot).
  - Sister or replace frames (per frame).
  - Replank (per plank / sq ft).
  - Replace floors and keel bolts.
  - Recaulk and pay seams.
  - Replace deck (laid teak / canvas).
  - Rebuild spars.
  - Remove glass sheathing.
- Labor rates from wood yards by region (signal 4).
- Published restoration stories with costs (signal 8): wood restorations are well documented in the press.
- Grades and estimates for wood stay **ranges**, wider than for fiberglass, and always cite their authority.

## 6. First wood classes to research
1. **Concordia yawl** (103 built): the best starting point. There is a complete owner-maintained registry (concordiaboats.com, hulls 1–104), a strong press record, A&R build documentation, and builder ≠ brand (Concordia Company / A&R / Casey).
2. **Hinckley Sou'wester family** (wood, 1940s–50s): connects to the Hinckley builder page and the B-40 story (a wooden SW-30 hull was the plug for the fiberglass SW-30).
3. Later: Herreshoff Manufacturing (museum registry), Alden, L. Francis Herreshoff, McIntosh.

## Sources
- [WIKI-CY] Wikipedia, "Concordia yawl": https://en.wikipedia.org/wiki/Concordia_yawl
- [CONC-DIR] Concordia Yawls & Sloops directory, No. 1–104: https://concordiaboats.com/yawls
- [WB-REG] WoodenBoat Register of Wooden Boats (e.g. Houri #69): https://woodenboat.com/register-wooden-boats/houri
- [MBHH-NAME] Maine Boats, Homes & Harbors, "What's In a Name?" (Hinckley Sou'wester history): https://www.maineboats.com/node/3236
- [SBD-HRH] sailboatdata.com, Henry R. Hinckley designs: https://sailboatdata.com/designer/hinckley-henry-r
- [CYI] classicyachtinfo.com, Concordia Yawl: https://classicyachtinfo.com/yclass/concordia-yawl
