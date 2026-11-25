# Curation use cases

Real cases from the research, kept as requirements for the pipeline, the data model and the curator screens. Each one shows why a human curator (Bernard) must be part of the system, not an afterthought.

---

## UC-1: Curator observation from primary media overrides "no text evidence" (ANNA's aramid hull)

**What happened (Nov 25, 2026)**
1. Bernard said ANNA's hull was cold-molded with Kevlar in the lamination.
2. Claude checked the *text* sources: WoodenBoat and Yachting World describe wood layers and a glass/epoxy sheath, with no aramid mentioned. Claude removed the claim as "no source".
3. Bernard pointed to the builder's own **build video** (Lyman-Morse, *Part 1: Planking ANNA*, about **1:17**), where a freshly laid schedule is vacuum-bagged and the **yellow tint of aramid fabric** is visible under the film.
4. Accepted value: **"wood cold-molded, aramid-fiber infused"**, confidence **curator-observed (video)**.

**The lesson**
- *Absence in text is not evidence of absence.* Builder videos, photos, plans and brochures often show what articles leave out.
- An automated extractor that reads only text will be confidently wrong here.
- Expert eyes on primary media are a first-class source.

**Requirements**
| # | Requirement | Where it lands |
|---|---|---|
| R1 | A claim can cite **non-text evidence**: video (with **timestamp**), photo (with region/caption), plan sheet, brochure page | `claim.evidence_type` (text, video, photo, plan, brochure, physical_inspection, owner_statement) + `claim.evidence_locator` (e.g. `t=00:01:17`, page, figure) |
| R2 | A claim can be **made by the curator**, not only extracted from a source | `claim.asserted_by` (extractor / curator / owner / member) |
| R3 | Distinguish **contradiction** from **silence**: text sources that don't mention aramid are *silent*, not *against* | `claim` relationship: supports / contradicts / silent-on, per source |
| R4 | Curator decisions are **events** with who, when and why, and are never overwritten by a later automated run | `hull_event` type `claim_decided`; the extractor cannot re-reject an accepted curator claim |
| R5 | **Upgrade path**: curator-observed → confirmed when a written or builder source agrees | confidence ladder: proxy < broker_claimed < single_source < curator_observed < multi_source < confirmed |
| R6 | Wording is the curator's call | `claim.value` holds Bernard's wording ("wood cold-molded, aramid-fiber infused") |
| R7 | Members see *why* a fact is believed: "observed in builder's build video at 1:17" with a link that starts at that timestamp | Hull page "evidence" popover; media link with start time |
| R8 | Open questions stay attached: which layers carry the aramid; mast material | `claim.open_question` or a linked task |

**Curator screen implied**
- A claim card showing the value, the sources (supporting / contradicting / silent), the evidence type and locator, and the confidence.
- Accept, reject or edit buttons, with a reason field.
- An "add observation from media" action: pick the asset, enter the timestamp, enter the value.

---

## UC-2: Same boat, different names and records (entity resolution)
- OLINA II and ARCTURUS (Lloyd's) are one hull, tied together by official number 520884.
- LAMLASH's single listing appears on 6+ broker sites.
- **Requirement:** a curator can confirm or split a machine "same hull" match, and the decision is logged.

## UC-3: Conflicting values from equally good sources
- ANNA's launch year: 2017 (designer) vs 2018 (launch-day press, builder, Yachting World).
- NALA's engine: 110 vs 125 hp in the same listing.
- **Requirement:** keep both claims; the curator accepts one with a reason; the other stays visible as "superseded".

## UC-4: Class figure used where the hull figure is unknown (proxy)
- LAMLASH's waterline and ballast come from the Little Harbor 58/60.
- **Requirement:** proxies are labeled on screen and never counted as hull facts in trends or comparisons.

## UC-5: Expert judgement on admission
- The Columbia 50 was admitted on Bernard's call ("I know my boats better than you"), with the facts checked afterwards.
- **Requirement:** the curator's call starts the admission; the evidence is attached later; both are logged (ADMISSION_STANDARD.md §5).

---

Add new cases here as they come up. Each one is a requirement and a demo story.

## UC-6: Same name, different pedigree hulls (ANNA vs ANNA)
- ANNA (Stephens Waring / Lyman-Morse, 65'6", 2018) vs ANNA (Brooklin Boat Yard S&S 56, 2007, listed $995K).
- **Requirement:** the matcher never merges on name alone; it requires builder + year + LOA (+ official number / HIN). A curator confirms any name-only candidate match.
