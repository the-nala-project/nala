# Side project: High-End Sailing Yacht Provenance Directory

Working name: **Yacht Provenance** (think "Carfax + Lloyd's Register for fine sailing yachts").
Owner: Bernard. Status: idea / outline (Nov 24, 2026). Kept separate from the job search, but doubles as the Rust + PostgreSQL (Azure) + AI agents portfolio demo.

## 1. Concept
A curated directory of every hull over 35 ft from a short list of premium sailing-yacht builders. Each vessel gets a living history file covering:
- Build data: builder, designer, class/model, hull number, HIN, year, specs, original options.
- Names and identifiers over time: name changes, USCG documentation number, HIN, MMSI, sail number, IMO for the largest.
- Listing and sale history: asking prices, days on market, brokers, sold prices where available.
- Racing and cruising record: regattas, ocean races, notable passages, circumnavigations.
- Refits and upgrades: re-powers, rigs, electronics, documented yard work.
- Incidents: groundings, dismastings, collisions, insurance-relevant events, USCG/NTSB records.
- Known class issues and features: design strengths and recurring problems, always with sources.
- Price trends by class, age and condition.

AI agents keep each file current by searching for the yacht's names and identifiers.

## 2. Builder list (tentative, incomplete)
| Builder | Country | Notes |
|---|---|---|
| Hinckley | USA (Maine) | Bermuda 40, Sou'wester line; Little Harbor brand is related |
| Morris Yachts | USA (Maine) | Justice, Ocean Series; now part of the Hinckley group |
| Spirit Yachts | UK | Modern classic wooden yachts |
| Lyman-Morse | USA (Maine) | Custom builds and refits |
| Brooklin Boat Yard | USA (Maine) | Cold-molded wooden custom yachts |
**European builders (added):**
| Builder | Country | Notes |
|---|---|---|
| Nautor's Swan | Finland | S&S then Frers designs; classic Swans (1966–80s) are prime vintage targets |
| Baltic Yachts | Finland | Performance/custom |
| Oyster | UK | Bluewater cruisers |
| Hallberg-Rassy | Sweden | Enderlein then Frers designs |
| Malö / Najad | Sweden | Quality cruisers |
| Contest | Netherlands | |
| Royal Huisman, Vitters, Claasen, Holland Jachtbouw | Netherlands | Superyacht and custom classic builders (Hoek designs) |
| Camper & Nicholsons | UK | Historic classics |
| Abeking & Rasmussen | Germany | Historic classic sailing yachts |
| Wally, Grand Soleil (Cantiere del Pardo) | Italy | Modern; include if they fit "classic styling" |

**Taiwan builders (added):** Ta Shing (Taswell, Mason, Baba), Ta Yang (Tayana), Queen Long (Hylas), King Dragon (Passport), and Little Harbor (Ted Hood designs, Taiwan-built). Many vintage Taiwan hulls have classic styling and strong joinery; quality varies by yard and era, so track it per builder.

**Exclusion rule:** no hulls built in mainland China (PRC).
- The rule works on **build country per hull**, not per brand, because some builders have moved production over time.
- Hong Kong-built Cheoy Lee (1960s–80s) and any builder with mixed Taiwan/PRC production are flagged for review.

**US historic classics (core, added):**
| Builder | Where / when | Notes |
|---|---|---|
| Herreshoff Manufacturing Co. *(traditional wood: provenance only until Phase 2, decision 27)* | Bristol, RI; 1878–1945 | N.G. Herreshoff designs; America's Cup defenders; NY 40/50, Fishers Island 31 etc. The Herreshoff Marine Museum hull registry and Haffenreffer-Herreshoff archives (MIT) are the key sources. Many famous designs are under 35 ft, so consider an exception to the 35 ft rule for Herreshoff. |
| Concordia Company *(traditional wood: provenance only until Phase 2, decision 27)* | South Dartmouth, MA | Concordia 39/41 yawls, about 100 built 1950s–60s by **Abeking & Rasmussen** in Germany (builder ≠ brand: record both). Strong owner community and documented hull histories. |
| L. Francis Herreshoff designs | various builders | Track under designers (Ticonderoga, Bounty, Marco Polo). |

**US additions:** Rockport Marine, Hodgdon, Alerion.

## 2b. Designers / naval architects (second subdomain, browse by designer as well as builder)
A design often spans several builders (e.g. S&S designs built by Hinckley, Nautor, Palmer Johnson, others). Every hull links to **both** its builder and its designer.

**Starting set:**
| Designer | Notes |
|---|---|
| Sparkman & Stephens (S&S) | Olin & Rod Stephens; Bermuda 40 era classics, Swans, ocean racers |
| Ted Hood | Hood Yachts / Little Harbor; Hinckley connections; sailmaker and designer |
| Stephens Waring Yacht Design | Maine; modern classic cruisers |
| Hoek Design (André Hoek) | Netherlands; classic-styled performance yachts built by Claasen, Vitters, others |

**Next to add:**
| Designer | Notes |
|---|---|
| Bill Tripp | Tripp Design; Bill Tripp Jr. (1950s–70s classics) and Bill Tripp III (modern) are separate eras |
| William (W.I.B.) Crealock | Pacific Seacraft cruisers, other bluewater designs |

**Possible later:** Chuck Paine, Germán Frers, Bruce King, John Alden, L. Francis Herreshoff, Philip Rhodes.

Designer pages carry: biography, design office lineage, design numbers / plan catalog, each design's hulls across all builders, signature features, and known class issues.

## 2c. Refits and rebuilds (linked to each hull)
Every refit or rebuild is its own record on the hull's timeline, answering **who, what, where, when, how much, and proof**:

| Field | Examples |
|---|---|
| Hull | Link to the exact vessel (by HIN / hull no., whatever its name was then) |
| Yard / contractor (who) | Lyman-Morse, Brooklin Boat Yard, Hinckley Service, Rockport Marine, a rigger, an engine shop; also the refit's naval architect/designer if any |
| Location (where) | Yard and city/country |
| Dates (when) | Start, completion, launch after refit |
| Type (what) | Full rebuild, restoration, re-power, re-rig/mast, keel or keel-bolt work, rudder, deck/core repair, re-fairing and paint (Awlgrip), interior, electrical, electronics, sails, plumbing, structural repair after an incident |
| Scope items | Itemized list: component, old → new (e.g. "Westerbeke 4-107 → Yanmar 4JH57"), make/model |
| Spec changes | Changes to the hull's specs (displacement, draft, rig height, engine HP, tankage); the hull's "current spec" is recomputed from these |
| Cost | If known; marked as owner-reported, invoice-verified or estimate |
| Trigger | Routine, pre-sale, owner upgrade, insurance repair (links to the incident record) |
| Documentation | Invoices, yard work orders, photos, survey before/after, warranty; each with a verification level |
| Sources | URLs, yard press releases, magazine features, owner uploads |

## 2d. Refit and restoration yards (third category, alongside builders and designers)
Most hulls of interest are **vintage**, so who restored a boat, and how well, matters as much as who built it.

**Yard profile:**
- Location and haul-out capacity (max LOA, tonnage, covered sheds).
- Specialties: wooden restoration (plank-on-frame, cold-molded), fiberglass and core repair, keel and structural work, spars and rigging, systems, paint and varnish.
- Classic and builder affiliations (e.g. factory-authorized Hinckley service).
- Notable projects: every known refit linked to its hulls, with year and scope.
- Crafts and people: lead shipwrights and project managers where public.
- Typical timelines and cost ranges by job type (gathered from documented projects).

**Starting yard list (to verify and extend):** Lyman-Morse (Thomaston ME), Brooklin Boat Yard (ME), Hinckley Service yards (ME/RI/FL and others), Rockport Marine (ME), Hodgdon (ME), IYRS School of Technology & Trades (Newport RI, restoration school), Spirit Yachts (UK), plus European classic specialists such as Fairlie Yachts and Classic Yacht Service. Your call on the final list.

**Understanding the rebuild process.** Each major restoration gets a structured project record, in stages:
1. Survey and assessment (moisture, keel bolts, chainplates, frames/core, rig)
2. Strip-out
3. Structural work (frames, floors, planking or core, keel, chainplates)
4. Deck
5. Fairing and paint
6. Systems (engine, electrical, plumbing)
7. Rig and sails
8. Interior and joinery
9. Sea trials and relaunch

Photos and notes attach at each stage, so buyers can see what was *actually* done, not just "fully restored".

**Vintage-specific fields on each hull:**
- **Originality score:** how much original fabric remains (hull, deck, rig, interior, engine) vs replaced.
- **Restoration grade:** e.g. concours / sympathetic restoration / sailing classic / project boat.
- **Known vintage issues by class:** keel bolts, iron vs lead ballast, balsa core, chainplates, original wiring, blistering. Each with sources.
- **Last major structural work:** date and yard. This is the single most important fact for a buyer of an old boat.

**Suggested MVP class:** Hinckley Bermuda 40. About 200 hulls built 1959–1991, a famous racing and cruising record, an active owner community, and many still for sale.

## 3. Data sources
**Listings**
- **Don't scrape YachtWorld.** Its terms prohibit it, and it's the industry's dominant platform.
- Licensed routes instead:
  - Boats Group / YachtWorld broker data feeds (need broker membership).
  - YATCO and YachtBroker.org (IYBA) MLS feeds.
  - Direct partnerships with builder brokerage arms (Hinckley, Morris, Lyman-Morse all run brokerage or used-boat pages).
- Public listing pages can be monitored politely (robots.txt, low rate, facts only, link back). Get a lawyer's view first.

**Identity and registry**
- USCG vessel documentation: NVDC data via the CGMIX / PSIX public lookups (documentation number, name history, hailing port).
- HIN decoding: manufacturer ID code, serial number, model year.
- Builder hull registries and owner associations (class associations, owners' clubs).

**Incidents**
- USCG MISLE incident data (via CGMIX), NTSB marine accident reports, and the USCG BARD database (mostly aggregate statistics).
- News archives and marine insurance and salvage reports where public.

**Racing**
- Race archives: Newport–Bermuda, Fastnet, Transpac, Marblehead–Halifax, Caribbean regattas.
- Rating certificates: ORC, ORR, PHRF.
- Yacht club results pages and US Sailing.

**History and specs**
- sailboatdata.com (class specs), Mystic Seaport and Maine Maritime Museum archives.
- Classic Boat, WoodenBoat and Sailing World archives; designer plan catalogs.

**Owner contributions**
- Owners and brokers upload surveys, refit invoices and photos ("verified by documentation").

## 4. Architecture
```
Agents (search, extract, cite) ─┐
Licensed feeds / monitors ──────┼─> Rust ingestion service ─> Azure PostgreSQL (Flexible, free B1MS)  
Owner/broker uploads ───────────┘      (normalize, dedupe,          ├─ relational core (hulls, events, sources)
                                        HIN validation,              ├─ JSONB + views (API documents per vessel)    
                                        entity resolution)           ├─ AI Vector Search (docs, photos, "boats like this")
                                                                     └─ Property graph (owners ↔ names ↔ hulls ↔ designers)
Web app / API  <──── Rust API (axum) ────────── ────────────────────┘
```
**Rust components (the Rust portfolio piece)**
- `hin` crate: parse and validate US HINs (format, check rules, model-year logic). Small, public, useful on its own.
- Ingestion workers: `tokio` + `reqwest` + `scraper`, polite crawling, retries, source capture (URL, timestamp, hash).
- Entity resolution: match "the same boat" across name changes, typos and listings (HIN > doc number > hull number + builder > fuzzy name/spec match).
- API: `axum` service; database access through `sqlx`.

**PostgreSQL on Azure features (the database showcase; switched from Oracle 23ai on 2026-11-24, decision 21)**
- JSONB + SQL views: one vessel document for the API, normalized tables underneath.
- AI Vector Search: embed surveys, articles and listing text. Ask "find hulls with documented keel-bolt work" or "boats similar to this one".
- SQL property graph: ownership chains, name histories, designer → builder → hull relationships.
- `azure_ai` extension + Azure OpenAI: embeddings and natural-language questions over the catalog ("Which Bermuda 40s raced to Bermuda more than 5 times?").

**AI agents**
- Per-vessel research agent: searches names, HIN, doc number, sail number; extracts facts; **every fact stored with source and confidence**.
- Change monitor: new listings, price changes, incident news.
- Human review queue before anything is published (accuracy and liability).

## 5. Data model (first cut)
`builder`, `designer` (person or firm, era, lineage), `design` (designer, design_no, name, year, specs), `design_class` (model as sold by a builder; links design ↔ builder, many-to-many), `hull` (HIN, hull_no, build_year, builder, design_class, build_country, build_yard; PRC-built excluded at ingestion), `vessel_name` (hull, name, from/to), `identifier` (hull, type: HIN/USCG/MMSI/sail/IMO, value), `listing` (hull, broker, ask, date_listed, date_removed, sold_price?), `yard` (builders and refit/service yards, contractors; location), `refit` (hull, yard, naval_architect?, location, start/end dates, type, trigger, cost, cost_verification, incident_id?), `refit_item` (refit, component, old_value, new_value, make/model), `spec_change` (refit_item → hull spec field, before/after), `event` (hull, type: race/passage/incident/survey, date, details JSON), `class_issue` (design_class, issue, severity, sources), `source` (url, publisher, retrieved_at, hash), `fact_source` (links every fact to its sources), `document` (uploads + embeddings).

## 6. Phases
1. **Demo (4–6 weeks, fits the Rust plan):** Hinckley Bermuda 40 only.
   - Load the class roster, HIN decoder, and 20–30 fully researched hulls.
   - Price-trend chart, a vector search over documents, a small graph of name and owner history.
   - Public GitHub repo + short write-up + 3-minute video. **This is the job-search portfolio piece.**
2. **Directory beta:** all six builders, hulls over 35 ft, public read-only site, owner claim and upload flow.
3. **Paid product:** vessel history reports, broker and surveyor subscriptions, insurer/lender API.
4. **Brokerage (optional, later):** only with a licence (see §8).

## 7. Business model ideas
**Primary (end goal): a buyer subscription** for wealthy buyers looking for high-end yachts with classic styling, quality and panache.
- Members get:
  - The curated directory: every known hull, not just what's listed today.
  - Full provenance files and price history.
  - Alerts when a specific hull or class comes to market, including off-market leads from owners who opt in.
  - "Boats like this" discovery: style, designer, pedigree.
  - Comparable sales.
- Tone: private-club / concierge, not a classifieds site. Invitation or tiered membership; a premium annual fee.
- Concierge add-ons: hand-researched pre-purchase dossiers, surveyor and broker introductions.
- Brokers pay referral fees on introductions (check licensing, §8).

Secondary revenue:
- **Vessel history report** per hull (buyers before purchase), priced like a premium Carfax.
- **Broker / surveyor subscription:** comps, price trends, class issue notes, listing alerts.
- **Owner "provenance certificate":** verified history that supports resale value.
- **Data API:** insurers, lenders, marine surveyors.
- Competition to check: HIN-report services for mass-market boats exist (e.g. BoatHistoryReport.com), plus BUC/valuation guides. The gap to confirm is **curated, high-end, provenance-grade history for fine sailing yachts**.

## 8. Risks / must-checks
- **Scraping and copyright:** listing sites' terms, photo copyright. Use licensed feeds, facts not copied text, links back.
- **Defamation / liability:** "design flaws" and "incidents" must be sourced and factual. Use a correction process and legal review before launch.
- **Privacy:** owner names are personal data. Keep ownership private by default, or show only with consent.
- **Florida brokerage licence:** acting as a yacht broker for pay in Florida requires a licence under the state's Yacht and Ship Brokers' Act (DBPR). A directory or report business avoids this; a brokerage does not. Confirm with DBPR.
- **Data coverage:** sold prices and incidents are patchy. Owner and broker contributions are key.
- **Agent accuracy:** hallucinated facts would be fatal. Require a source on every fact, plus human review.

## 9. Next steps
1. Confirm the MVP class (Bermuda 40?) and the final builder list.
2. Gather the Bermuda 40 hull roster (class association / builder records).
3. Spin up Azure PostgreSQL Flexible Server (free B1MS) and create the core tables.
4. Write the Rust `hin` crate (Rust plan weeks 3–4).
5. Research 5 hulls by hand to learn which sources actually have data, then automate.
