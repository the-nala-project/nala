# Admission standard: which boats get into The Nala Project

Decision 23 (Nov 25, 2026). Bernard's rule: **careful admission standards**. Letting one production builder in (Sabre) opens the door to others (Tartan, Gozzard, Pacific Seacraft, Cal, Columbia), so admission is earned **model by model, never by brand**.

## 1. Pedigree tiers (shown to members on every hull)
| Tier | Meaning | Examples |
|---|---|---|
| **1: Custom / one-off** | Built to one owner's brief | Lyman-Morse (ANNA), Brooklin Boat Yard, Hinckley custom builds |
| **2: Semi-custom, limited run** | Small numbers, owner-specified details | Hinckley (Bermuda 40), Little Harbor (LAMLASH), Morris, Lyman-Morse Seguin series (NALA) |
| **3: Premium production, admitted models only** | Larger production runs; only models that pass §3 | Candidates: Sabre, Tartan, Gozzard, Pacific Seacraft; Cal 40; Columbia 50 |

Tiers 1 and 2 are admitted by builder/designer reputation, plus the hard rules in §2. Tier 3 must also pass the points test in §3.

## 2. Hard rules (all tiers, all required)
1. **35 ft LOA or more.**
2. **$200K or more all-in** (purchase plus estimated restoration; decision 13), **or** on the pedigree exception list (§4).
3. **Not built in mainland China**, judged per hull by build country (decision 7). Taiwan builds are allowed.
4. **Not a banned brand.**

### Banned brands (never admitted, any model)
| Brand | Added | By |
|---|---|---|
| Hunter | Nov 25, 2026 | Bernard |
| Catalina | Nov 25, 2026 | Bernard |
| Beneteau | Nov 25, 2026 | Bernard |
| Jeanneau | Nov 25, 2026 | Bernard |
| Bavaria | Nov 25, 2026 | Bernard |

Only Bernard adds brands to this list.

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
| Any Hunter, Catalina, Beneteau, Jeanneau or Bavaria | | | | **Banned** |
