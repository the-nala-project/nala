# The Nala Project: one-page business plan (lean canvas)

**FIRST DRAFT (Nov 25, 2026)**: written by Claude from Bernard's points, for Bernard to polish and expand. A one-page plan, deliberately. Every number below is a placeholder until the validation conversations (MARKET.md) and the market count (MARKET.md §Sizing) replace it.

**Origin:** started as a way to learn Rust, modern dev practice and modern databases. It became interesting as a product too. Either way it is a true full-stack showcase: Rust, PostgreSQL/pgvector, Azure, security, AI agents and data design.

## The worry
**Are there enough "unicorns"?** Picture the guy who paid $120K for a 1974 Bermuda 40 yawl, put another $100K into her, and whose wife still prefers a 28' Beneteau for the sugar-scoop transom. These buyers are rare. The plan has to work even if individual buyers alone are too few.

## Three customer segments (test all three, not just buyers)
| # | Segment | Why they'd pay | How to reach them |
|---|---|---|---|
| 1 | **Buyers** of classic / pedigree yachts | Avoid buying a money pit; know a hull's real history and restoration costs before committing $200K–$1M+ all-in | Brokers' referrals, classic regattas, boat shows, yacht clubs |
| 2 | **Owners** (likely the bigger group) | Pride and pedigree; a documented history that **proves the refit money at resale**; anonymous restoration-cost comparisons with owners of sister hulls | Owners' associations, class registries, classic regattas, yacht clubs |
| 3 | **The trade**: brokers, surveyors, refit yards, insurers, lenders | They handle these boats every week. A broker who hands a buyer a documented hull history sells faster and for more. **One trade subscription may be worth ~20 individual ones** | Direct outreach; partner deals (data for leads) |

## The spouse veto (a real persona)
Classic-boat purchases often hinge on a partner who values comfort and ease (swim platform, galley, heads, push-button sailing) over sheerline and varnish.
- Product: the buyer questionnaire asks about it directly ("who else must love this boat, and what matters to them?").
- Matching weighs comfort features, and hull files show them. ANNA's hydraulic boarding platform and self-tacking jib are exactly this.

## Problem / solution
| Problem | Solution |
|---|---|
| Hull history (refits, incidents, races, owners, names) is scattered or lost | One sourced provenance file per hull; every fact cites its source |
| Real restoration costs are hidden (yards don't publish invoices; owners keep them quiet) | Restoration-cost ranges from 8 signals, shown only as aggregates (≥5 observations per cell) |
| Off-market pedigree hulls are invisible | Watchlists and owner "open to offers" flag (opt-in) |
| Listings conflict (prices, specs) | Conflicting claims kept side by side with sources and confidence |

## Why us (unfair advantage)
- Curated, sourced data at hull level, which listing sites don't have.
- The restoration-cost model.
- The data design itself: 20+ years of database architecture applied to a niche nobody has modeled properly.
- A founder who knows and loves these boats.

## Revenue (order to test; prices TBD after ≥10 conversations)
1. **Trade subscriptions** (brokers, surveyors, yards): possibly the main revenue.
2. **Owner memberships:** verified provenance page, cost benchmarks, alerts on sister hulls.
3. **Buyer memberships plus concierge dossiers** on a specific hull.
4. **Data API** for insurers and lenders (later).

**Illustrative math, not a forecast:** if ~300 people a year shop seriously for a classic and 1 in 10 pays $500/yr, that's ~$15K/yr. That doesn't support a business on its own, which is why owners and the trade matter. Replace this with real counts.

## Costs
- Azure: ~$20/month budget to start (free PostgreSQL B1MS for 12 months).
- Domain and email: small.
- Bernard's time.
- Later: legal review (broker licensing, privacy), data licensing (listing feeds).

## Key metrics
- Validation: conversations held; # who say they'd pay, and how much.
- Product: hulls with complete provenance files; sources per hull; disputed-claim rate.
- Business: paying members by segment; trade accounts; renewal rate.

## First tests (cheap, before building Track P)
1. **Count both sides of the market** (MARKET.md §Sizing): hulls in target classes, and the buyers, owners and trade around them.
2. **10 conversations:** 3 brokers, 2 refit yards, 2 surveyors, 3 owners (one via an owners' association). Use the 5 questions in MARKET.md.
3. **Gate (P0):** go ahead with Track P only if ≥5 people say they'd pay, ideally including ≥1 trade buyer.

## If the market proves too small
The project still pays off: a working full-stack Rust / Azure PostgreSQL / pgvector / AI-agent system with a real data model, which is the portfolio piece hiring managers ask for. The demo track (D1–D7) runs regardless.
