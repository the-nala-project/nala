# Class Market Report (spec v0.1, BJ Nov 30, 2026)

A paid report per class (Bermuda 40, Hinckley 49, Morris 36 ...): what these boats ask, what they sell for when we can
tell, how fast they move, and how that has changed. For buyers sizing an offer, owners deciding when to sell, brokers
pricing a listing, and insurers/lenders valuing a hull. Sits beside the free State of the Fleet (survival); this one is money.

## What's in a report (one class, one period)
1. **Snapshot:** boats listed now, median / low / high asking price, inflation-adjusted (CPI-U, migration 35).
2. **Price by build decade and by condition signals** (refit, repower, new rig, care signals from the readers).
3. **Trend:** asking prices over time, today's dollars vs then-dollars; the dossier's "price trend by decade" made class-wide.
4. **Movement:** days on market; listings that disappeared (likely sold) vs relisted or reduced; price cuts.
5. **Sold evidence, marked as such:** prices only where a public source reports a sale (broker "sold" pages, published
   results). Asking price and sold price are never mixed up; every figure says which it is and where it came from.
6. **What drives price in this class:** version / year split, rig, engine hours, known refits, with the sample size.
7. **Comparable classes:** the 2-3 classes buyers weigh against it (same size, era, budget).
8. **Supply outlook:** documented survivors (from State of the Fleet) vs boats on the market.

## Honesty rules
- Always show **n** (how many boats a figure rests on); no median or average from fewer than 5 boats ("too few to say").
- Not a valuation or appraisal of any boat (Disclaimer page); a surveyor/appraiser values a specific hull.
- No owner names; listed boats link to their public dossier preview.

## Data
- Have: broker listings (6 sites + CMAF + weekly scraper from Release 2), asking prices, listing dates from fetches,
  CPI-U, catalog/design links, care and engine signals, USCG/Canada survival.
- Need: **listing history** (each scrape keeps price + seen date per listing, so days-on-market, cuts and "disappeared"
  are measurable) — the weekly scraper makes this possible from Release 2 on; the first reports get better every quarter.
- New: `gold.class_market(period, design_id, ...)`, frozen per edition like the fleet census.

## Product and price (placeholders, to validate)
- **Per class report:** ~$39-79, PDF + web page, updated quarterly (buyer keeps access to that edition).
- **Owner membership:** their own class's report included (a reason to subscribe).
- **Broker / insurer annual subscription:** all classes, every quarter.
- **Free teaser:** one headline line per class on Class Profiles ("12 listed, median ask $X, n=12").

## Order
1. Store listing history (scraper, Release 2). 2. Build the report from the data we have (snapshot + by decade).
3. Add movement and sold evidence as history accumulates. 4. Sell per class, then the subscriptions.

## Open for BJ
- Prices and whether it's per report or per class subscription.
- Quarterly or twice a year for thin classes (few listings)?
