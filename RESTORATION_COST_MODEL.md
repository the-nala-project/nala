# Restoration cost model (flagship feature)

**Problem:** nobody publishes restoration costs. Yards don't share invoices, and owners keep their numbers private (from partners, insurers, the taxman, future buyers).

**Answer:** don't depend on invoices. Combine several partial signals into **cost ranges with a confidence label**, and make it safe and worthwhile for owners to share privately.

## 1. Signals (no single one is enough)

| # | Signal | Where it comes from | Strength | Verification label |
|---|---|---|---|---|
| 1 | **Bottom-up estimate**: labor hours × regional yard rate + materials | Published shop labor rates (many yards post them; regional rate surveys); hours per job type from trade literature (WoodenBoat, Professional BoatBuilder, IYRS course material), surveyor rules of thumb; materials from public price lists (paint per gallon × hull area, engine list prices, rigging/sail quotes) | Always available; explainable | `model` |
| 2 | **Broker / listing claims**: "$180K refit 2019 at Lyman-Morse" | Listing text, brochures, sale announcements (agents extract) | Common for high-end boats; inflated sometimes | `broker-claimed` |
| 3 | **Market differential**: price of restored vs project hulls of the same class/era | Our own listing and sold-price history (hedonic regression) | Shows value added, not cost; ideal companion number | `market` |
| 4 | **Yard ranges, not invoices**: "a Bermuda 40 Awlgrip job typically runs $X–$Y" | Yards (no partnering, decision 40). Yards may register on their own for a profile and a public reply. | Strong once yards take part | `yard-range` |
| 5 | **Anonymous owner submissions** | Owners enter what they spent, by job type and year | Best data; needs trust (see §3) | `owner-reported` / `owner-verified` |
| 6 | **Surveyor estimates**: repair estimates in condition surveys | Owner-uploaded surveys; surveyor partnerships | Good for repair/structural items | `surveyor` |
| 7 | **Public records**: maritime liens filed by yards for unpaid work (on the USCG abstract of title), yard lien auctions, court/bankruptcy filings | USCG NVDC abstracts, court records | Rare but hard numbers | `public-record` |
| 8 | **Public restoration diaries**: blogs, YouTube series, magazine project features with costs | Agents find and extract | Anecdotal, still useful | `published` |

Every observation is stored with: class, hull (if known and permitted), job type, scope, year, region, yard (if known), amount, **signal type, verification label**, source.

## 2. The model
1. **Job-type catalog:** survey; strip-out; frames/floors; planking or core repair; keel bolts / keel; chainplates; deck (teak, core, hardware); fairing and Awlgrip; varnish; re-power; electrical rewire; plumbing/tanks; rig (spars, standing rigging); sails; interior joinery; electronics.
2. **Size and condition scaling:** costs scale with LOA, displacement, hull/deck area, and starting condition (from survey or restoration grade).
3. **Normalize:** inflation-adjust every observation to today's dollars; adjust for regional labor rate (Maine ≠ Newport ≠ Florida ≠ Europe).
4. **Blend:** start from the bottom-up estimate (signal 1); pull it toward real observations as they accumulate. Weight by verification level and recency. This is a simple Bayesian update; no black box.
5. **Output a range, not a number:** P25–P75 (and P10–P90) for each job type and the total, plus:
   - **Confidence:** high / medium / low, based on the number and quality of observations.
   - **"Based on N data points"** shown to members.
6. **Value gap:** expected restoration cost vs value added (signal 3). The honest headline for buyers is often "you'll spend $200K; the boat will be worth $120K more". Buyers of classics accept that, but they want to know it up front.

## 3. Getting owners to share (the "keep it private" problem)
- **Anonymous by design:**
  - Submissions are never shown individually.
  - Members only see aggregates, and only once **at least 5 observations** exist in a cell (class × job type × era).
  - No names, and no hull link unless the owner opts in.
- **Give-to-get** (like salary-sharing sites): owners who submit get the full cost benchmarks, free months, or a "verified history" badge for their boat. A badge helps resale only if they choose to publish it.
- **Optional verification:** an owner can upload an invoice to verify a number. We record "verified" and the amount, then **discard the document** unless they ask us to keep it.
- **No resale of individual data** to brokers, insurers, or anyone else. Stated plainly in the privacy policy.

## 4. Feature: restoration estimator (member view)
For any hull (especially restoration candidates):
1. Pick a target grade: concours / sympathetic / sailing classic.
2. Scope is pre-filled from the hull's condition, known class issues and refit history (e.g. "keel bolts last done 1998 → recommended").
3. Output:
   - Cost range by job type and in total.
   - Confidence level.
   - Suggested yards that have done this class.
   - Expected restored value, and the all-in figure used by the $200K floor.
4. "Request yard quotes": a lead for yards that registered on their own, and revenue later.

## 5. PostgreSQL pieces (demo showcase)
- Tables: `cost_observation`, `job_type`, `labor_rate` (yard/region/year/source), `job_hours` (job_type, size band, low/typ/high), `inflation_index`.
- SQL analytics: `PERCENTILE_CONT` for ranges, regression for size scaling (`regr_slope`), cell-size check (`COUNT ≥ 5`) enforced in a **view** so raw rows never leak.
- pgvector: find refit write-ups similar to a planned scope ("deck recore + chainplates on a 40 ft yawl").
- Agents extract `broker-claimed` and `published` observations from text with source + confidence.

## 6. Demo scope (Bermuda 40)
- Job catalog + bottom-up hours for a 40 ft fiberglass yawl/sloop.
- Labor rates for 3 regions (Maine, Rhode Island, Florida) from published sources.
- 10–20 public observations (listing claims, magazine features, diaries).
- Output a range table for one sample hull: restoration estimate, confidence, value gap.

## 7. Risks
- Early ranges are wide: show confidence honestly; never present a number as a quote.
- Listing claims may be inflated: lower weight, labelled.
- Yards may dislike public ranges: frame it as lead generation, with ranges not prices, and publish the methodology so any yard can read it.
- Privacy breach would kill owner trust: aggregate-only views, minimal retention, no document storage by default.
