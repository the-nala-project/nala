# Process flow v0.1: subscriber buying a classic sailing yacht

## Big picture
```mermaid
flowchart LR
    A[Prospect finds service] --> B[Subscribes<br/>nominal fee]
    B --> C[Buyer questionnaire]
    C --> D[Buyer profile<br/>criteria + weights]
    subgraph Always running
      E[AI agents scan sources] --> F[Extract + cite facts]
      F --> G[Entity resolution<br/>same hull across names/listings]
      G --> H[(Azure PostgreSQL<br/>curated hull catalog)]
      H --> I[Analytics<br/>price trends, defects, refits]
    end
    D --> J[Matching engine]
    H --> J
    I --> J
    J --> K[Results: on-market + off-market hulls<br/>ranked, with provenance files]
    K --> L[Alerts: new listing, price drop,<br/>off-market hull becomes available]
    K --> M[Concierge: dossier, surveyor,<br/>broker/owner introduction]
    M --> N[Purchase<br/>handled by licensed broker]
    N --> O[Post-sale: new owner adds docs,<br/>hull record continues]
```

## Step by step

### 1. Subscribe
- Nominal subscription (price TBD, see business/PRICING.md). Upgrade path to concierge.
- Collect: name, contact, region, privacy consent. Payment via a standard processor (Stripe or similar).

### 2. Buyer questionnaire (draft; refine in P0 conversations)
| Section | Questions |
|---|---|
| Use | Day sailing, coastal cruising, offshore/bluewater, racing (classic regattas), charter? Crew: singlehand, couple, family, paid crew? |
| Size | LOA range (35 ft minimum), draft limit (home port), headroom |
| Style | Classic / spirit-of-tradition / modern classic; wood, fiberglass, aluminum; rig: sloop, yawl, ketch, cutter, schooner |
| Pedigree | Favorite builders, designers, specific classes (e.g. Bermuda 40, Concordia yawl, S&S Swan); race history important? |
| Era | Build year range; vintage OK? |
| Condition | Restoration grade wanted (concours / sympathetic / sailing classic / project); minimum originality; recent structural work required? |
| Budget | Purchase budget (floor $200K, see rules); annual running/refit budget; willing to fund restoration? |
| Location | Where the boat can be (US East Coast, Florida, Med, anywhere); willing to ship? |
| Deal-breakers | Build country, hull material, iron keel, balsa core, incident history, etc. |
| Priorities | Rank: pedigree, condition, originality, price, location, race history |

Output: a **buyer profile** (hard filters + weighted preferences), stored per subscriber and editable any time.

### 3. Agents scan sources (continuous, behind the scenes)
| Source type | Examples | What we take |
|---|---|---|
| Builder brokerage / pre-owned pages | Hinckley, Lyman-Morse, Morris, Nautor's Swan pre-owned | Listings, hull numbers, refit notes |
| Brokerages (licensed feeds / partners) | YATCO, IYBA MLS, classic-yacht brokers | Asking price, location, status |
| Yachting news / magazines | Classic Boat, WoodenBoat, Sailing World, yard press releases | Refits, races, incidents, sales |
| Class / owner association sites | Bermuda 40, Concordia, S&S Association, Swan clubs | Hull rosters, histories, known issues |
| Race archives | Newport–Bermuda, Fastnet, classic regattas | Results by yacht name / sail number |
| Registries | USCG documentation (CGMIX/PSIX), HIN | Identity, name history |
| Owner uploads | Surveys, invoices, photos | Verified refit/condition records |

Rules: every fact gets a source + confidence; polite crawling; no YachtWorld scraping; human review before a fact is shown to members.

### 4. Catalog + analytics (Azure PostgreSQL)
- One record per **hull**, across name changes and listings (entity resolution by HIN → doc no. → hull no. + builder → fuzzy match).
- **Price trends:** by class, year, condition, region; ask vs sold; days on market.
- **Defect tracking:** known class issues + hull-specific incidents and repairs.
- **Refit history:** who / what / where / when / cost (OUTLINE §2c–2d).
- **Valuation estimate** for off-market hulls (comparables + condition + refit history). Needed for the price floor.

### 5. Matching engine
1. **Hard filters:** size, budget range, location, deal-breakers, **value ≥ $200K**, no PRC-built hulls.
2. **Scoring:** weighted fit to preferences (pedigree, condition, originality, price vs estimate, race history).
3. **Results:**
   - **On-market:** currently listed, with ask vs estimated value.
   - **Off-market:** known hulls not for sale, showing fit score and "owner open to offers" flag (opt-in owners only).
4. Each result opens the hull's **provenance file**: builder, designer, names, refits, incidents, races, price history, sources.

### 6. Alerts
New listing matching the profile; price drop; off-market hull listed; new incident/refit on a watched hull. Email + in-app.

### 7. Concierge (paid add-on)
Hand-researched dossier on a specific hull; introductions to surveyor, refit yard, listing broker, or (opt-in) owner.
**The purchase itself goes through a licensed broker** (Florida licence rules; see business/LEGAL_CHECKLIST.md). We earn subscription/concierge fees and possibly referral fees, subject to legal review.

### 8. After the sale
The new owner is invited to keep the hull's provenance record going (uploads, refits). This builds the data moat and future resale value.

## Business rules (v0.1)
- **Price floor: $200K, measured "all-in".** The floor applies to **purchase price + estimated restoration cost** (or asking price / estimated value for boats in good order).
  - A distressed Bermuda 40 at $90K needing a $150K restoration qualifies at $240K all-in. That fits the high-end buyer, who will fund a proper restoration anyway.
- **Pedigree classes always included**, whatever the price: Bermuda 40, Concordia yawls, classic S&S Swans, Herreshoff, others on a curated list.
  - The Bermuda 40 is the reference class: the gold standard of New England / East Coast classic yachting, with enough hulls to show real price and condition spread.
- **Restoration candidates** are a first-class category. Distressed or neglected pedigree hulls are shown with:
  - an estimated restoration scope and cost range (from documented refits of the same class),
  - suggested yards (from the yard directory),
  - the "restored value" range afterwards.

  This fits buyers who want a concours or sympathetic restoration done their way.
- Minimum LOA 35 ft (Herreshoff exception TBD).
- No PRC-built hulls.
- Owner identities private unless the owner opts in.

## Demo vs product
- **Demo (Track D):** steps 3–5 for the Bermuda 40 only. Questionnaire = a JSON profile file; results = API/CLI output. No payments, no alerts.
- **Product (Track P):** all steps, web app, payments, alerts, concierge.
