# State of the Fleet: the annual survivor report (spec v0.1, BJ Nov 30, 2026)

BJ: "love that idea: whole new subsection, each year, survivor report", together with maritime heritage grants.

## What it is
A new public section of the site, **/fleet**, with one **edition per year** (/fleet/2026, /fleet/2027 ...) and an archive.
Free to read: it is Nala's calling card to the press, class associations, museums and grant makers.
Each edition answers, class by class: **how many were built, how many we know of, how many survive, and what they cost.**

## Contents of an edition
1. **Headlines:** the year's findings in a few sentences (e.g. "of 203 Bermuda 40s built, 151 are still documented").
2. **Per class table:** built (production run) · hulls on file · still documented (USCG) · registered in Canada ·
   lost (documented total losses only) · dormant ("last heard from <year>") · unknown · survival rate · change since last
   edition · median age · asking prices by decade of build.
3. **Class pages get a "Survivors" block** linking to the current edition.
4. **Methodology and sources:** USCG Merchant Vessels file (month used), Transport Canada register, broker listings,
   published rosters; what each status means. **Silence never means lost** (decision 66): only a documented total loss
   counts as lost.
5. **Download:** PDF of the edition, credited and dated, for press and grant applications.

## Rules
- Counts only: **no owner names, no locations below region**, no boat-by-boat "missing" lists that point at someone's barn.
- **Each edition is frozen** once published (a snapshot table, never recomputed), so year-on-year comparisons stay honest;
  corrections are published as dated errata.
- Neutral: no sponsor influences any number (BACKLOG conflict-of-interest rule).

## Data (mostly already collected)
- Monthly `uscg_status` per hull (decision 55) and the Canada register give "still documented".
- Survival statuses (decision 66), catalog production runs, asking prices by decade (DOSSIER_SPEC must-have).
- New: `gold.fleet_census(edition_year, design_id, built, on_file, documented, canada, lost, dormant, unknown, ...)`,
  written once per edition by a census job, then read-only. Migration + a console "Publish edition" button.

## Timing
First edition: **2026 (published January 2027)** from the December USCG file. Afterwards every January; a press note to
the sailing press (WoodenBoat, Classic Boat, Cruising World, SAIL, Practical Sailor) and the class associations.

## Money and reach
- Free edition = links, press and credibility; feeds "find your boat" (owners look up their hull).
- Paid: detailed per-class market and survival reports; data licensing (insurers, lenders, surveyors).
- **Maritime heritage grants:** the census, the archive work (Lloyd's Register 1954-1980, decision 64) and the class
  histories make a heritage-preservation case. To research: which funders fit (federal and state humanities programs,
  maritime museums and heritage foundations), eligibility for a sole proprietor vs an LLC or a non-profit partner, deadlines.

## Open for BJ
- Publish under Nala's name alone, or co-publish with a museum or class association (adds credibility, helps grants)?
- How much of the per-class table is free vs in the paid report?
