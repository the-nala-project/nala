# Member flows: what customers put in, and what they get back

Members can be **buyers**, **owners**, or both (many owners are also shopping for their next boat). One account; roles switch on as they're used.

```mermaid
flowchart TD
    R[Register<br/>email + password / Google / Apple] --> S[Choose plan + pay]
    S --> P[Profile + privacy settings]
    P --> Q{What brings you here?}
    Q -->|Buying| BQ[Buyer questionnaire<br/>PROCESS_FLOW §2]
    Q -->|Own a classic| OB[Register my boat]
    Q -->|Both| BQ & OB
    BQ --> W[Watchlist<br/>hulls, classes, designers, builders, yards]
    OB --> OM[Maintenance & refit log<br/>optional, private by default]
    OB --> W
    W --> D[Digest + alerts<br/>news, listings, prices, refits, races]
    OM --> BM[Cost benchmarks vs similar boats<br/>give-to-get]
```

## 1. Register and subscribe
| Step | Input | Notes |
|---|---|---|
| Account | Email, password or Google/Apple sign-in, name | Email verification; 2-factor option (wealthy clientele = phishing targets) |
| Plan | Tier (Member / Concierge / Trade), monthly or annual | Payment via a processor (Stripe or similar); we never store card numbers |
| Profile | Home region, home port, sailing background (optional), how they heard of us | Region drives labor-rate and listing-location defaults |
| Privacy | Display name or anonymous; contact preferences; data-sharing opt-ins | Default: most private setting |

## 2. Register my boat (owners)
| Step | Input | What we do |
|---|---|---|
| Identify | Name, HIN and/or USCG doc number, builder, class, hull no., year | Match to the existing hull record (entity resolution). If it isn't in the catalog yet, create it as "owner-submitted, pending review" |
| Prove ownership (optional) | USCG documentation certificate or state registration (photo) | Marks the hull "owner-verified"; document discarded after check unless they ask us to keep it |
| Current spec | Engine, rig, sails, electronics, recent major work | Updates the hull's "current spec" (with owner as source) |
| History they know | Previous names, owners' era stories, races, cruises, photos | Added as owner-sourced facts; reviewed before public |
| Visibility | Private / members-only / public provenance page | **Private by default.** "Open to offers" flag (off-market matching) only if they switch it on |

## 3. Maintenance and refit log (optional, private by default)
| Input | Example |
|---|---|
| Date, yard or DIY, job type (from the cost model catalog) | 2026-05, Lyman-Morse, Awlgrip hull |
| Scope + parts | Old → new items (feeds the hull's spec changes) |
| Cost (optional) | Amount, or a range band if they prefer ($10–25K) |
| Attachments (optional) | Photos, invoice (for verification only; deleted after unless kept by owner choice) |
| Share setting per entry | Keep private / contribute anonymously to benchmarks / show on my boat's provenance page |

**What the owner gets back (give-to-get):**
- Cost benchmarks vs similar boats ("your Awlgrip job was in the middle of the range for 40 ft classics in Maine").
- A maintenance timeline and reminders (keel bolts, standing rigging age, survey due).
- A "verified history" provenance file to show buyers when they sell. Their choice to publish; it supports resale value.

Cost data follows RESTORATION_COST_MODEL §3: aggregate-only, ≥5 observations per cell, never shown individually, never sold.

## 4. Watchlist: pick what to track
Members follow any mix of:
| Follow type | Example | Triggers |
|---|---|---|
| Specific hull | "Bermuda 40 hull #87" | Listed / price change / sold / renamed / refit / race result / incident / news mention |
| Class | "Concordia yawls" | New listings, sales, price-trend shifts, class news |
| Designer | "Sparkman & Stephens" | New listings of any S&S design, archive finds, events |
| Builder | "Hinckley" | Listings, company news |
| Yard | "Brooklin Boat Yard" | New restoration projects, launches |
| Saved search | Buyer profile from the questionnaire | Any hull newly matching the profile |

Buyers' watchlists start pre-filled from their questionnaire; owners' start with their own boat and its class.

## 5. Periodic updates and news
| Output | Cadence (member chooses) | Content |
|---|---|---|
| **Instant alerts** | As it happens | Watched hull listed / price drop / sold; new match for saved search; off-market hull becomes "open to offers" |
| **Digest** | Weekly or monthly | News on watched hulls, classes and designers; race results; refits completed; new hulls added to catalog; price-trend snapshot |
| **Quarterly market report** | Quarterly | Price trends by class, days on market, restoration cost ranges; "notable hulls" |
| **Owner reminders** | By schedule | Maintenance due items for their own boat |

Delivery: email + in-app; optional SMS for instant alerts. Every item links to its sources.

## 6. Privacy and trust rules (members)
- Most private settings by default; everything else is opt-in.
- Owner identity never shown to buyers unless the owner chooses.
- Cost data: aggregate-only; individual entries visible only to their owner.
- Member can export and delete their data.
- Staff access to private entries logged.

## 7. Demo vs product
- **Demo (Track D):** a sample member profile JSON with a watchlist; a CLI that prints a digest for watched Bermuda 40 hulls from catalog events. Shows Rust + PostgreSQL; no accounts, payments or email.
- **Product (Track P):** full registration, payments, owner boat registration, maintenance log, watchlists, alerts, digests.
