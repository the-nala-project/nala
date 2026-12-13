# Backlog

**Next release (BJ, Nov 30 2026, late):**
- **Design:** a mezzotint-style compass rose, moderately adorned, as a faint background on every page (light enough never to hurt
  reading; same in dark mode). Our own artwork (generated), not copied from an engraving.
- **Draft and beam for every class** (draft matters most for sailboats): fill the class specs from sources beyond the hull listings
  (designer lists, builder brochures, owners' associations; sources checked against site policy first), each figure cited.
- **Sub-categories** for both fleets, chosen per class by BJ in the catalog/console and shown on /sail and /power as sections:
  Sail: coastal cruiser, day sailer, blue water, modern classic, vintage classic.
  Power: trawler, picnic boat, express cruiser, cabin cruiser, sportfisherman, adventure (expedition) yacht.
  (Power already has ref.power_style with 8 styles: map them onto this list.)

**DONE in 2.3:** separate sailboats from power boats on the public site (Sail and Power sections/pages).
**Next release (BJ, Nov 30 2026): Surviving builders directory.** Public "Builders" page of yards still in business (location,
what they do today: new builds / refit / service / parts, website, the classes they built), plus a line on each class page and
dossier ("Builder still in business: ..."). Facts on the builder's party record (active/closed, website, location, services; later:
closed year and who holds molds/plans/records).
  BJ's favorite part, so in this release, not later: **"Where did the molds and plans go?"** A builder-to-builder link (molds,
  plans, records, brand; year) and a design-to-design link "built from the molds of" shown as a short story on the builder page,
  the class page and the dossier. Starter list: data/builder_lineage.csv (Cape Dory -> Robinhood Marine molds; Ericson ->
  Pacific Seacraft molds and plans after Ericson's bankruptcy, e.g. Ericson 32 -> Pacific Seacraft 32 Regatta Edition, BJ's boat).
  **Designers directory too**, same release: designer pages listing their classes. First source (BJ: "this is gold"):
  Robert Perry's site http://www.perryboat.com (Valiant 40, Tayana 37, Baba, Passport...): his design list gives design, year,
  builder, length and yard moves -> designed_by links + lineage. Facts and links only; his write-ups and drawings need his
  permission. site_policy: RED_MANUAL until robots/terms are checked.
  Second source (BJ): the Sparkman & Stephens Association archive https://sparkmanstephens.org (enthusiast site): S&S design
  numbers, years and builders -> designed_by links (S&S designed for many builders), recorded as association-sourced.
  Third source (BJ): Hinckley Club model list https://hinckleyclub.com/hinckley-models/ (owners club): models, years, lengths ->
  settles the Hinckley cleanup (Hinckley 32/34 groups, B-40 Mk II/MKII/MKIII duplicates, 28/29 and 48/49 pairs, Sou'wester 50 x2).
  Fourth source (BJ's personal hero): Ted Hood https://tedhood.com: Hood designs, Little Harbor and the Hood yards, the
  twin-engine motorsailers -> designed_by links, Little Harbor's lineage (one of the "where did the molds go" stories).
  Fifth source (BJ): Stephens Waring Yacht Design https://stephenswaring.com/studio/ (Brooklin, ME; many builds at Brooklin
  Boat Yard and other Maine yards) -> designed_by links for the Maine custom boats.
  Sixth source (BJ): Fontaine Design Group https://www.fontainedesigngroup.com (Ted Fontaine, ex-Hood/Little Harbor) ->
  designed_by links; continues the Hood / Little Harbor story.
  Seventh source (BJ): German Frers https://germanfrers.net (Swan, Hallberg-Rassy and many others) -> designed_by links.
  Eighth source (BJ): Tripp Design https://trippdesign.net (Bill Tripp; client builders to be read from the site) -> designed_by links. Source list: data/builders.csv (BJ curates; first draft from builders' own sites,
read not scraped; every fact accepted by BJ). Add Brooklin Boat Yard as a builder. About a day; independent of sail/power split.

Tags: **[D]** demo, **[P]** product, **[B]** both. Status: todo / doing / done / parked.

## Now (next 2 weeks)
| Status | Tag | Task |
|---|---|---|
| done | [B] | Delete old Azure test resources (3 resource groups, Nov 24) |
| done | [B] | Azure budget monthly-20 with alerts (Nov 24) |
| done | [B] | Upgrade to pay-as-you-go, Basic support $0 (Bernard, by Nov 25) |
| todo | [D] | Install Azure CLI (`brew install azure-cli`), `az login` |
| done | [D] | Install rust-analyzer in VS Code (Nov 24) |
| todo | [D] | Create GitHub repo (private until D7), clone into code/ |
| todo | [D] | `cargo new` workspace; `Hull` struct; print Bermuda 40 list (D1) |
| todo | [B] | Start Bermuda 40 hull roster: sources for hull numbers, years, names (S1) |
| todo | [B] | Verify Bermuda 40 marks (count, years, hull ranges, changes) + origins story sources |
| todo | [B] | Draft data dictionary from OUTLINE §5 (S2) |
| todo | [P] | Refine buyer questionnaire (PROCESS_FLOW §2) through validation conversations |
| todo | [P] | Write the one-paragraph pitch + 5 questions for buyer/broker conversations |
| todo | [P] | Check Florida DBPR yacht broker licence rules vs a subscription directory |

## Next
| Status | Tag | Task |
|---|---|---|
| todo | [D] | **Next schema-change session: add Spirit Yachts (all models), Tier 1 / Hinckley-equivalent (decision 75)** (BJ, Nov 27, 2026: "include all spirit yachts"). Tracked builder + confirmed aliases, catalog groups as sail, broker scope rules. **Exempt from the 35 ft size rule, like Morris, Shannon and Hinckley** (BJ: "spirit will be yes ... all included"). Count unknown. No re-load now; the next regular loads pick them up |
| todo | [D] | **Same session: add Tier 2 builders Hallberg-Rassy, Baltic Yachts, Rustler Yachts, Leonardo Yachts (Eagle)** (BJ, Nov 27). Tracked builders + aliases (e.g. "Hallberg Rassy", "HR"; "Leonardo Eagle"), catalog groups, scope rules. The 35 ft rule still applies to these (only Spirit is exempt). Watch for power: Baltic and Leonardo build sail only; Hallberg-Rassy and Rustler sail only (check any motorsailer) |
| todo | [D] | **Production rebuild runbook (decision 71)**: one ordered script of every initial load (brokers, USCG load/match/fleet, Canada load/match/fleet, catalog, images, gear) with dry run + counts; saved source files (bronze_local, 98 MB LRY etc.) moved to Blob so production can read them; validation = dev vs production counts per table. Curation replay file (BJ chose it): export every curator decision (accept/reject/merge/link) keyed by things that are the same in both databases (source URL + page hash + attribute + value; registry numbers; HIN), never by database ids, which differ in production; replay reports any decision it cannot place. The rebuild is also the system test (BJ): time each step, run it twice (the second run must add nothing), long runs must survive token renewal, compare counts with dev table by table |
| todo | [P] | **Classic Buyer's Guide wizard** (BJ, Nov 27): questionnaire -> ranked classes with reasons -> Class Profile / dossier. Needs curated design attributes (transom, brightwork, galley/heads, headroom, rig). Spec in business/MEMBERSHIP.md |
| todo | [D] | Enums: BuildCountry, RestorationGrade, RefitType; PRC exclusion + tests (D2) |
| todo | [D] | `ratios` module + unit tests: hull speed, D/L, SA/D, CSF, comfort ratio, LWL/LOA (SPECS_AND_RATINGS §5) |
| todo | [B] | Collect Bermuda 40 specs per mark + PHRF (New England, Florida) with sources |
| todo | [D] | `hin` crate (D3) |
| todo | [B] | Research 5 Bermuda 40 hulls end to end; note which sources have data |
| todo | [B] | Source policy: robots.txt, rate limits, attribution, no copied text (S3) |
| todo | [D] | Azure PostgreSQL Flexible Server (free B1MS) in rg-nala-dev; enable pgvector, azure_ai, AGE; core tables |
| todo | [P] | Competitor scan: HIN-report services, valuation guides, classic-yacht brokers |
| todo | [P] | List 10 contacts for validation interviews (brokers, yards, owners' associations) |

## Later
| todo | [P] | **Class Market Report (BJ Nov 30).** Paid per-class report: asking prices now/by decade/inflation-adjusted, trend, days on market, price cuts, sold evidence (marked), price drivers, comparables, supply vs survivors; n shown, nothing under 5 boats. Needs listing history from the weekly scraper (Release 2). Owner membership includes own class; broker/insurer subscription. Spec: business/CLASS_MARKET_REPORT.md |
| todo | [B] | **State of the Fleet: annual survivor report (BJ Nov 30: "love that idea").** New /fleet section, one frozen edition per year (first: 2026 edition, Jan 2027), per-class built / documented / lost / dormant / survival rate / prices; Survivors block on class pages; PDF for press and grants. Spec: business/STATE_OF_THE_FLEET.md. Plus research maritime heritage grants (fit, eligibility, deadlines) |
| parked | [P] | **Trade directory + paid placement (BJ Nov 30, on the table for later).** Marine trades (surveyors, riggers, diesel mechanics, boat techs, yards, others) join FREE with a credentials-checked profile (SAMS/NAMS, ABYC, engine-maker training, yard work history; badge = "credentials checked", not an endorsement); paid tier later = labelled "Sponsored" placement on Class Profiles/directory by class + region, richer profile, enquiries routed; founding-member rate. Side benefit: cost/failure knowledge for N12. Initial invitations by personal small-batch email (CAN-SPAM: honest subject, address, opt-out; no bulk scraping of association directories) + boat shows/associations. **Open decisions:** lift decision 40 (no outreach) for trade invitations? paid placement on dossiers, or class pages/directory only? Must never affect facts, ratings or which boats show. Needs: provider profiles (new party kinds), credential check, sign-in, Stripe subscriptions. Rough early revenue 20-50 x $25-75/mo |
| todo | [P] | **Nala 2.0: classic power** (decision 76): picnic boats (Hinckley Picnic Boat etc.), Downeast express cruisers, classic/wooden motor yachts. BJ curates Downeasters. Needs: power admission rules, a power scope in the loaders, lifting ref.power_exclusion per class, power-specific specs (engines, hours, cruise speed) |
| Status | Tag | Task |
|---|---|---|
| todo | [D] | Buyer profile as JSON + matching CLI (hard filters + scoring) over Bermuda 40 hulls |
| todo | [D] | Watchlist JSON + digest CLI for watched Bermuda 40 hulls (MEMBER_FLOWS §7) |
| todo | [P] | Wireframes: register, my boat, maintenance log, watchlist, digest |
| todo | [B] | Valuation estimate for off-market hulls (needed for $200K floor) |
| done | [P] | Decide classic exception to the $200K floor (decision 13: all-in floor + pedigree list) |
| todo | [B] | Restoration cost model v0 for Bermuda 40: job catalog, hours, 3 regional labor rates, 10–20 public observations (RESTORATION_COST_MODEL §6) |
| todo | [P] | Owner anonymous cost-submission design + privacy policy wording (§3) |
| todo | [P] | Pitch yard partners: ranges + leads in exchange for data (§1 signal 4) |
| todo | [P] | Curate the pedigree-class list |
| todo | [D] | Fetcher with source capture; vector search; axum API; demo video |
| todo | [P] | Licensed listing feed options (YATCO, IYBA MLS, builder brokerages) |
| todo | [P] | Pricing tiers and membership model |
| todo | [P] | Brand name + domain check (don't register until P0 gate passes) |
| todo | [B] | Designer pages: S&S, Ted Hood, Stephens Waring, Hoek |
| todo | [B] | Refit yard profiles: Lyman-Morse, Brooklin, Hinckley Service, Rockport, Hodgdon, IYRS |
| parked | [P] | Brokerage arm (needs licence) |
| todo | [B] | Wood: research the Concordia yawl class from concordiaboats.com + WoodenBoat Register (decision 28) |
| todo | [B] | Wood: curate the authority list (wood surveyors, wood yards) and find a wood advisor (decision 28) |
| todo | [B] | Wood: Hinckley Sou'wester family research (wood, 1940s–50s) |
| parked | [P] | Contact path into the wooden-boat community (Bud McIntosh connection; WoodenBoat school/surveyors) when Phase-2 wood opens |

## Critical gaps to cover inside the frozen scope (no new features)
| Status | Tag | Task |
|---|---|---|
| todo | [P] | Go-to-market: how buyers find us (owners' associations, yacht clubs, classic regattas, boat shows, brokers' referrals) |
| todo | [P] | Conflict-of-interest policy: referral fees never affect rankings or ratings; disclose paid partners |
| todo | [P] | Corrections and disputes: owner/yard can challenge a fact; review SLA; takedown process |
| todo | [B] | "Last verified" date on every fact; staleness rules (re-check listings, condition) |
| todo | [P] | Physical security: never publish a boat's live location or owner + location together; no AIS tracking in v1 |
| todo | [P] | Operating cost model: AI/agent API costs, hosting, human review hours vs subscription revenue |
| todo | [P] | IP ownership: keep project separate from any employer; check IP clauses before signing a new job |
| todo | [B] | Cold-start data: approach Bermuda 40 owners' association / class registry as first data partner. Draft letter + later asks (restoration records, retrofit-choices discussions, AIS opt-in): business/B40_ASSOCIATION_OUTREACH.md (Dec 4) |

## Parked (post-v1)
| Status | Tag | Task |
|---|---|---|
| parked | [P] | **Extend the pedigree paradigm (BJ, Nov 26):** the same model (provenance, designer/builder lineage, sourced bitemporal claims, curator, care history) could cover other pedigreed objects: **classic cars, classic aircraft**, and other fine art objects. Post-v1 only; v1 scope stays sailing yachts. Prove it on boats first. |
| parked | [P] | **Heirloom motor yachts (BJ, Nov 26):** Hinckley Picnic Boats, Hunt, Egg Harbor, pristine Hatteras and similar. Possible post-v1 expansion **only with a power-boat domain expert** (not BJ's field). v1 stays sail (decision 43). The model already fits: the scope gate just flips `exclude` rows to `power`; power needs its own admission standard (no SA/D; engine hours, repower history, hull speed vs planing). |
- **Pedigree scoring: charter/tax-shelter signal** (BJ Nov 26): USCG organization owner (LLC) + Delaware (or other flag-of-convenience state) hailing port suggests charter use -> points off pedigree. Needs a scoring model first.
- **Foreign-flag hulls** (BJ Nov 26): boats under other flags (e.g. BVI/Red Ensign) are valid but unlikely in this class; USCG won't match them. Later: other registries only if they turn up.
- **Power-boat module (future add-on)** (BJ Nov 26): power is a knowledge domain BJ can't curate; build it as an add-on once a power-boat expert curator is found (if Nala takes off). Data is kept: power boats stay in bronze registry tables; catalog groups marked Power and ref.power_exclusion record what was set aside.
- **Design imagery** (BJ Nov 26: sail plan, line drawing, glamour sailing shot, interior per design, stored locally). ONLY public-domain or properly licensed images, each stored with licence + credit; NEVER strip watermarks or take owned photos (copyright; standing rule: no broker photos). Sources: Wikimedia Commons (site-policy check first), Library of Congress / National Archives (PD), licensed stock (paid), later owner uploads with a licence grant. Interiors hardest.
- **$200K all-in rule, clarified (BJ Nov 27):** all-in = purchase price + initial investment to get her in the water (rescue projects count: cheap boat + big restoration can qualify). Build later in the listing admission check (admit.rs, BJ's file); needs a restoration-estimate field. Not now.
- **New party kinds** (BJ Nov 27): riggers, marine diesel centers, surveyors. Surveyors key: may hold defect knowledge per model/boat (keel bolts, deck core, chainplates): private data, later via partnership or member reports.
- **Caribbean + European flags: parked** (BJ Nov 27: "tough tracking diamond boats like this in the Carib and Euro"). ITU MARS email still optional. Focus: Canada + US (domestic) sources.
- **Admin traffic page (BJ Dec 1):** a curator-console page showing site traffic: visits and page views per day, top pages (classes, dossiers, designers), referrers, sign-ins and purchases. Own its own point release. Prefer data we already hold (the web app's request logs in log-nala-live, or a small page-view table in the database) over a third-party tracker; no personal data beyond what the privacy terms allow.
- **Marketing plan (BJ Dec 1): parked, product first.** Dec 1 check: about 2,900 requests since launch, mostly night-time crawler spikes; no purchases, sign-ins or member sessions. BJ: "keep building up product first". When it's time: who the buyers are (classic-yacht buyers, brokers: the outreach rule is relaxed for broker marketing), channels, and the first campaign. The admin traffic page above should come first, so results can be measured.
- **Ad idea (BJ Dec 1):** classic yacht hard aground, caption "Do you know where your classic dream boat has been? The history report for classic yachts. yachtpedigree.com". Use a public-domain or licensed photo (Wikimedia Commons / NOAA), NOT the Gilligan's Island shot (studio copyright), and don't say "Carfax" (trademark).
- **Accident history (BJ Dec 1, top interest):** USCG Boating Accident Report Database (BARD), FOIA release 2009-2023 via the Data Liberation Project (dlp-cdn.muckrock.com). ReleasableVessels has HIN, DocumentNumber, VesselName, Manufacturer, Model; events include "Sail dismasting", Grounding, collisions, hull failure. Waiting for BJ's OK to download (~237 MB .accdb, or their SQLite). Keep only vessel ids + events + date/state; drop operator age/gender/BAC etc. Only reportable accidents (injury, >$2,000 damage, loss); pre-2009 not covered. Older: MISLE_DATA.zip (2002-2015, mostly commercial). TowBoatUS / Sea Tow: private records, partnership only, never scrape.
- **More accident sources (BJ Dec 1), checked Dec 1:**
  - *Loaded (2.11):* USCG BARD 2009-2023 (FOIA release). Next: FOIA request for 2024+ and pre-2009 years (Data Liberation Project did theirs by FOIA; we can file our own).
  - *USCG MISLE casualty data:* MISLE_DATA.zip on Homeport (2002-2015, mostly commercial, joins on MISLE vessel id -> official number via the Merchant Vessels file); cgmix.uscg.mil Incident Investigation Reports export (XLSX). Worth a look for documented yachts.
  - *USCG search and rescue cases:* no public per-boat file; DHS OHSS publishes aggregates (FY2020-24). Per-boat needs FOIA.
  - *TowBoatUS (BoatUS/GEICO), Sea Tow, independent towers and salvors:* private records, no public data. Partnership only (they log 40,000+ assists a year; BoatUS insurance claim files feed their Seaworthy articles). Approach as a data partner once we have traffic; never scrape.
  - *USCG Auxiliary and America's Boating Club (the renamed US Power Squadrons):* vessel safety checks go to a USCG portal shared with partners, not public. Better as marketing partners (members are exactly our boaters) than data sources. BJ's father was commodore of a Power Squadron chapter: a warm introduction.
  - *NTSB marine reports:* major accidents only; rarely yachts.
- **Production-boat history reports, separate brand (BJ Dec 1): CONDITIONAL.** Only if the classic accident record proves itself (people buy dossiers for it, brokers take it up). Then: the same accident + registry + listing history for ordinary production boats, under its own brand and site, kept apart from the Pedigreed Yacht Guide. First step: check who already sells boat history reports (add to business/COMPETITORS.md), since this market likely has players. Don't use "Carfax" in the name or ads (trademark).

## "Where is she?" AIS positions (BJ Dec 1 2026 idea; needs design decisions)
- NEAR FUTURE (BJ Dec 2; when the budget allows): our own receive-only AIS station feeding AISHub. Hardware ~$100-200 (dAISy
  USB receiver ~$70-100, or Raspberry Pi + RTL-SDR ~$40 running AIS-catcher, plus a marine VHF antenna ~$60-150). Receive-only
  needs no FCC license (a transmitting "base station" does). Range ~15-25 nm from a shore rooftop, 40+ nm from a height.
  In exchange for our feed AISHub gives the combined raw feed of all its contributors by API: legitimate live positions
  for our boats, beyond the 52-day NOAA sample, into "Where she has been". (MarineTraffic/VesselFinder feeder perks are
  website accounts, not loadable data: still never scraped.)
- DECIDED (BJ Dec 1 2026, PRIORITY): MMSI and AIS data are public (broadcast openly; AIS sites show name, call sign, MMSI,
  position) and a huge source for this app: integrate them. The MMSI shows on the boat's page. Owner identity stays private:
  never name the owner, never owner + position together. Step 1 (owner enters MMSI) = a8bdd9a/79f4e06. Next: bulk NOAA
  vessel list matched to our hulls (name + length + call sign) as proposals BJ accepts; then her track/last position on the page.
- TODO (BJ Dec 1 2026): run the AIS collection on a SCHEDULE (like the weekly scraper job) so new boats and new positions keep
  coming in as NOAA publishes days. Positions are not static: keep a history table, one row per boat per sampled position
  (e.g. one per boat per hour, or first/last per day) -> bronze.ais_position (mmsi, at, lat, lon, sog), separate from the
  one-row-per-boat bronze.ais_vessel (migration 50). Feeds "where she has cruised" tracks and her last-seen spot.
- IDEA (BJ Dec 1 2026): "Where has my boat been?" = PROVENANCE. Owner identifies his boat (/dossier/<hull>/mine + MMSI), Nala
  draws a map of every AIS check-in with lat/long + date. NOAA covers US waters only (2009-2024, public domain); "all over the
  globe" needs a global source (AISHub if we feed a receiver; Spire/Datalastic paid). Start with the NOAA history.
- Member tool: find one hull's position by name / USCG number / HIN / hailing port. Fleet map: "where are all the B-40s now", anonymous.
- The catch: AIS is keyed by MMSI, and we hold no MMSIs (USCG documentation doesn't carry them; US recreational MMSIs come from
  BoatUS/Sea Tow/America's Boating Club and aren't published in bulk). Matching on the AIS name + length is guesswork.
  Many classics carry no AIS at all, or a receive-only set.
- Sources: NOAA Marine Cadastre (free, public domain, US waters, historical, published with a delay); AISHub (free only if
  you feed a receiver; redistribution limits); Datalastic / Spire (paid, real time). MarineTraffic / VesselFinder: no scraping.
- Privacy: a live position tells a thief the boat is empty on her mooring, and points a stalker at a person. Proposed rule:
  exact live position only to the verified owner; everyone else gets a delayed, coarse view (region, "last seen in Maine, Aug");
  the fleet map delayed and rounded. Never shown with owner identity (we hold none anyway).
- Suggested first step (cheap): MMSI as a member-entered fact for their own boat, plus NOAA history ("where she has cruised")
  in the dossier. Real-time paid feed only once there is traffic to justify the cost.

## Artwork of the right era (BJ Dec 1 2026)
- TODO (BJ sourcing): replace the old wooden-boat paintings/photos on every page but the home page (Colonia 1895 stays) with
  1960s-2000s fiberglass classics: Hinckleys, Swans, Morrises, Ted Hood / Little Harbor boats smashing through big waves in
  regattas, and moored in tropic and polar anchorages. Commons had little worth using (research/art_candidates.html; kept:
  the B40 brochure covers already on the Bermuda 40 page, Swan 48 Snow Wolf 2011 as the art for every Swan class).
  Best sources: photographers who license work, class associations, owners (credit per picture; add_images.sh per class,
  code/console/static/stock/credits.csv for general art, use "banner:<word>" for a builder family).
- TODO (BJ Dec 1 2026): designer portraits on the designer pages: a picture of each designer, ideally at the helm of one
  of their own yachts, sized to sit beside the write-up (not a banner). Licensed or permitted pictures only, credited like
  the rest (yacht clubs, class associations, families, Mystic Seaport / museum archives); none on file yet.
- TODO (BJ Dec 1 2026): builder pages get the same treatment: a picture of the yard or founder, and the builder's LOGO when
  they have one. CLASS SAIL EMBLEMS: many classes carry a crest on the mainsail that marks the class (e.g. Swan, Hinckley,
  Bermuda 40); show it on the class page beside the name. Racing boats carry sail/registration numbers instead: a cited
  sail number is a hull fact (helps match race results to hulls). Logos and emblems are trademarks: show them only to
  identify the builder/class (nominative use), never as our branding; prefer the builder's or class association's permission.

## 4.0 #1: "Where in the world was / is my boat" world map (BJ Dec 1 2026)
Who sees it and what it costs: decided AFTER we know each feed's effort, quality and quantity.
- AIS (positions): NOAA Marine Cadastre, US waters, 2009-2024 public domain, ~390 MB/day; global needs AISHub (feed a
  receiver) or paid Spire / Datalastic / MarineTraffic API. Yachts mostly carry AIS only since ~2010 (class B got cheap);
  before that AIS was commercial-only (from 2002-2004). Store positions sampled (bronze.ais_position), scheduled pulls.
- PRE-AIS voyages of the older girls (dated places, not tracks): plot as dots with dates, joined by dashed great-circle lines:
  * USCG documentation snapshots: hailing port per year (we hold snapshots) -> "home port history".
  * Broker listings we already scrape: location + date of each listing over the years.
  * Ocean race entry lists and results: Newport-Bermuda (since 1906), Fastnet, Sydney-Hobart, Transpac, Marblehead-Halifax,
    ARC rally fleets; by yacht name + sail number. Race tracker archives (YB Tracking) since ~2010.
  * Cruising club records: CCA Blue Water Medal and other awards, Seven Seas Cruising Assn. commodores' bulletins, OCC.
  * Lloyd's Register of American Yachts (annual, owner + home port; old volumes public domain on archive.org/HathiTrust).
  * Owner / former-owner voyage logs: member enters ports + dates (give-to-get), photos with place and date; blogs.
  * Ham/SSB position-report archives (YOTREPS, Winlink/ShipTrak) for 1990s-2000s blue-water cruisers.
- FEED SIZING (Dec 1 2026, measured): NOAA 2015-2024 = one CSV zip per day, 270-390 MB each (~120 GB/yr, ~1.2 TB total);
  2009-2014 = monthly files per UTM zone, partly Esri .gdb (needs GDAL; few yachts on AIS then anyway); 2025 not published yet.
  Stream each day, keep only our boats' rows, delete the zip: nothing big is stored. Home Mac: ~4 h per year of days at 10 MB/s;
  a full backfill belongs in an Azure job. USCG home-port history: we hold ONE monthly MVUS snapshot (Nov 2026); older months
  are not offered on dco.uscg.mil, so the history starts now (keep loading monthly) unless old MVUS editions turn up.
  On hand now: 828 accepted MMSIs, 9,792 home ports (today only), 166 dated listing locations.
- MORE FEEDS (BJ's research Dec 1 2026; never scrape MarineTraffic / VesselFinder, their terms forbid it):
  * Danish Maritime Authority: free historical AIS bulk files, Danish waters (Baltic / North Sea cruisers, Swans). Same pipeline.
  * AISStream.io: free global live terrestrial AIS over WebSocket (API key: BJ signs up and enters it). Live/last-seen positions
    for the scheduled collector; check its terms for commercial use and storage first.
  * AISHub: free if we feed it a receiver (~$300 receiver + antenna somewhere on the coast).
  * FCC ULS ship station licenses (public bulk download): vessel name + call sign + MMSI for US boats licensed for foreign
    voyages = MORE MMSIs for blue-water boats. Licensee is a person: keep boat fields only, never the owner.
  * ITU MARS and Global Fishing Watch: non-commercial terms -> look-ups by hand only, not loaded.
  * Datalastic / Spire / MarineTraffic API: paid, satellite (mid-ocean) coverage; once revenue pays for it.
- PRODUCT SHAPE (BJ Dec 1 2026): "Where has your boat been?" is a paid QUERY the owner runs through our reporting tool, for
  his own boat: (a) all recorded history, or (b) port landings for a time interval, a region, or both. He pays per run; the
  result is his (a report he keeps). Build: answers come from a pre-built index (one row per boat per day, all years, all
  sailing/pleasure MMSIs; bronze.ais_position) so a run takes seconds, not a 1.2 TB download; the index is filled once by an
  Azure job and kept current on a schedule. Port landings = days she slept somewhere new, named by nearest port/anchorage.
- FCC FINDING (Dec 1 2026): FCC ship licenses (l_ship.zip, 42 MB, weekly, public) carry official number + call sign + MMSI:
  matched by official number they give 2,665 of our hulls an MMSI we lack (3,016 hulls covered). Checked against the AIS
  MMSIs BJ accepted: call-sign matches agree 59 / differ 11; name+length matches agree 111 / DIFFER 170 -> most name+length
  matches are suspect; re-check them (473 have no FCC record to check against).
- PLAN: 4.0 #1a positions sample (bronze.ais_position, one row per boat per day: first/last fix + where she spent the night),
  2024 one day a week (52 days, ~20 GB streamed) -> measure stops per boat; 4.0 #1b the map page on staging for one hull;
  4.0 #1c class-page teaser; then full backfill + scheduled pulls; pre-AIS sources after.
- 4.0 #1b DONE on staging (Dec 1 2026): /dossier/<hull>/voyages (sailboats drop in oldest first, Skip/Replay, faint dashed line,
  click = dates + rounded lat/long + source) and /voyages (boats with history, most places first); only when NALA_VOYAGES=1
  (stage.sh sets it; live does not). Next: name each stop by nearest port/anchorage (needs a port list), paywall/owner gate, teaser.
- 4.0 #1b+ (Dec 1 2026): bigger map (78% of the screen, Maritimes-to-Caribbean default view), question form: region (Caribbean,
  Virgins, Bahamas, Florida, Gulf, East Coast, New England, Maritimes, Great Lakes, West Coast, Hawaii) and/or From-To dates, e.g.
  "Where in the Caribbean has she been, Jun 2024 to Sep 2025?"; /voyages?region= lists boats seen there. Coverage footnote on page.
- BUYER'S CHECK (BJ Dec 1 2026 scenario): a classic for sale in Maine, listing says "winter stored, New England waters only";
  one click shows her all over the Caribbean last winter. Product: "Check the listing" on a boat page: the seller's claims
  (stored winters, home waters, never chartered, low use) set against her AIS stops by season, each finding cited.
  Wording: SEEN somewhere is strong evidence; NOT seen proves little (out of receiver range, AIS off, days not loaded).
  DECIDED (BJ Dec 1 2026, DECISIONS 78): buyers and brokers may, once they have bought the buyer's or broker's dossier on HER;
  the map + question form + listing check come inside that dossier. Gate = the paid dossier for that hull (Stripe link /
  member purchase), not a separate price.
- THE CARFAX MODEL (BJ Dec 1 2026): the buyer's dossier is a vehicle-history report for a yacht, sold to a different customer
  than the owner's query. What that model implies, to decide later: (1) BROKER PLAN: brokers buy many, so a monthly plan
  with N dossiers beats $29 each; (2) SELLER'S REPORT: a seller buys a clean report and links it from the listing ("Nala
  history: stored in Maine every winter since 2015") — the report is a selling tool, so honest sellers become customers;
  (3) a short free teaser on every boat page (stops count, regions seen, years) to sell the full report; (4) what goes in
  it: AIS seasons, charter signal, USCG casualties/accidents, ownership-change count (never names), surveys if shared.
- PROVENANCE CHECK (BJ Dec 1 2026): casualty + location history matter most when a boat is SOLD ON PROVENANCE ("one family
  since new", "Bermuda Race veteran", "always Maine"). The buyer's dossier sets each provenance claim against the record:
  USCG casualties (bronze.accident: groundings, dismastings, fires, sinkings, damage $), AIS seasons and regions, race results,
  documentation history (name/hailing-port changes, owner-change count, no names). Each line: claim / what the record shows /
  source. Live today (Dec 1): 9,738 hulls with an official number, 125 with a USCG casualty record, 3,404 with an accepted
  MMSI, 55 with both.
- CHARTER SIGNAL (BJ Dec 1 2026): a boat that lived in charter is worth less. Pattern: many weeks based at a charter hub (BVI
  Tortola/Road Town, St Thomas, St Martin, Abacos, Exumas), out and back every 3-10 days, season after season. Score it per boat
  from bronze.ais_position; show it in the paid dossier as a cited finding ("based at Road Town, Dec-Apr 2023, 14 round trips"),
  never as an accusation. Charter company fleet lists (published) can confirm.
- GLOBAL REACH (BJ Dec 1 2026: "we can't globe girdle"): beyond US shore receivers needs satellite AIS (paid: Spire Maritime /
  Kpler, ORBCOMM, exactEarth now part of Spire) or Danish/Norwegian/other national open AIS for Europe. Inmarsat is the
  satellite phone/data network (Fleet One, Inmarsat-C); its position reports (LRIT, ship security alerts) go to flag states
  only, not public, and small yachts rarely carry it. Not a source. Price satellite AIS per boat-query once revenue starts.
  BJ's research (Dec 2 2026): filter worldwide feeds by MID (US = 338, 366-369, the first 3 MMSI digits) and ship type 36/37.
  Caveat: a US-owned yacht flagged elsewhere (Cayman, BVI, Marshall Is.) has another MID, so match on OUR accepted MMSIs, not
  the MID alone (MID is a good bulk pre-filter). Options: Spire / Kpler (paid API, licensed; buying their API is not scraping,
  but price first), Data Docked / vessels-api (per-record credits), AISHub (free coastal worldwide incl. Caribbean and the
  Med, BUT you must share a receiver feed: a ~$300-500 AIS receiver + antenna at BJ's dock would earn access). Class B
  yachts (2-5 W) are weak for satellites, so coastal networks may beat satellite for yachts. Never scrape the websites.
- MIA HULLS (BJ Dec 1 2026): USCG NVDC Abstract of Title records (marine surveyors / title searches) can show liens or salvage
  claims tied to past casualties -> a lead for hulls we have lost track of. Paid per abstract from NVDC; check cost and whether a
  bulk route exists before any use. Owner names on an abstract stay private.
- Each point carries its source and a confidence, like every other claim; owners never named next to a position.
- THE LOOK (BJ Dec 1 2026), part of the paid dossier: "Where in the world has she been?" opens a world map; little sailboat icons
  drop in one by one, oldest first, about 1 second apart; click one for the date, place (nearest port / anchorage, rounded
  lat/long) and source. Build: Leaflet + free tiles. Raw AIS is thousands of points, so first boil them down to port
  visits / anchorages (one icon per stay, with arrival-departure dates), speed up when there are many, Skip and Replay
  buttons, a faint line joining stops; pre-AIS points (races, listings, home ports) use a different icon.
- TEASER (BJ Dec 1 2026) to sell it, on the class page: "Want to see where your boat has been? Here is a random one from your
  class" -> the same animated map for a random sister ship, anonymous except for the design: no name, hull number, MMSI or
  owner. Keep it from identifying her: history only (nothing from the last 12 months), positions rounded to the nearest
  port/anchorage, her most frequent stop (home mooring) dropped, and only boats with enough stops to look good.

## "Thinking about it" animation (BJ Dec 1 2026)
- PUBLIC site: any wait a customer can feel (search, the world map, checkout, report building) shows a small, cute animation, such as a sailboat heeling over the waves or a power boat bouncing along, instead of a frozen page. One shared CSS/SVG piece, no library; respects reduced motion.
- CONSOLE (curator only, low priority): a plain "Working…" note on bulk buttons. An 828-row accept took ~2 minutes with no feedback. Also speed up bulk decide_claim (one set-based call, not one round trip per fact).

## "Featured on video" links in the dossier (BJ Dec 1 2026)
- A hull's dossier lists videos that toured THAT boat, e.g. "Seen on Yacht Hunters, EP7" under her sources. No library, no embed by default: a plain link that opens YouTube (the creator keeps the view and the ad money).
- Stored as a claim/source on the hull (video URL, channel, episode, date), curator-accepted; matched by the boat's name, year and class, never by guesswork.
- Rules: link to the video only. Never show the owner next to it, and never copy the seller's or broker's contact details from the video description. No payment either way, so it's a reference, not an ad.
- First candidates: Captain Q's Yacht Hunters Hinckley episodes. EP7 is a 1970 B-40 world cruiser (maybe SCOOCH), EP31 a 1965 41-foot Hinckley (maybe SKIMMER, 1966 B-40), and EP68 a Sou'wester 50 yawl (GRACE 1976 or the unnamed 1982 hull). Confirm each by the transom name before linking.
- Outreach: BJ offers Captain Q (semi-retired, now a guest on BoatFools Sailing) links from the boats he profiled; ask for his feedback first, partnership later.

## Polish after the 5.0 release (BJ Dec 2 2026: "last innovation cycle until everything is slick")
- TOP NEXT: SYSTEMS AND BLOCK UPGRADES ("the B-52 idea", BJ Dec 2: classic yachts are B-52 airframes: the hull flies on while
  engines and avionics are refit in blocks). Per hull, a "last refreshed" year per system: propulsion, electronics, electrical
  (lithium/solar), comfort (watermaker/genset/AC), rig and sails, hull (barrier coat/recore). Evidence: (1) TECH-ERA dating: a
  curated table gear pattern -> system -> years sold (Raymarine Axiom => electronics 2017+, Beta 43 / Yanmar 4JH5 => repower,
  LiFePO4 => 2015+, AIS transponder => 2010+); (2) years stated in listings ("new 2019 Spectra"); (3) listing diffs (in the 2021
  listing, not the 2016 one); (4) engine records; later AIS yard stays, yard portfolios, owners via My boat. Dossier "Systems"
  table with evidence; per class the share of hulls on each block (upgrade and buying patterns -> Market Report, estimator).
  USE THE B-52 ANALOGY in the copy (BJ): e.g. the Systems section intro, the Market Report, a landing-page line: "Like a B-52,
  a well-kept classic keeps flying: the airframe stays, the engines and avionics get refit in blocks. We date every block."
- THE HULL TRUTH (BJ Dec 2 2026: "powerboat forum we should put in"): https://www.thehulltruth.com/ , the big power-boat owners'
  forum. Put it in as a further-reading / community link on the power side (Power page, power Class Profiles, Buyer's Guide power)
  like the sail associations. Any use of its threads as a source needs the site-policy check first; never owner names.
- MORE LINKS FROM BJ (Dec 2 2026, during the B-52 release; not read yet): Viking Yachts https://www.vikingyachts.com/Index.asp
  (US power builder, New Gretna NJ: a power builder page + classes?); Puffin https://www.puffin.nl/ (Dutch; ask BJ what it is
  for: builder, classes, or the story); video https://www.youtube.com/watch?v=zIsmfRLsSfo (Bentley Collins on Sabre: already in
  the Sabre notes for "featured on video").
- OUTSIDE REVIEW (Grok, pasted by BJ Dec 2 2026), polish to-do from it:
  1. MOBILE NAV truncates mid-word ("Builc"): needs a menu button or a scrolling nav. Most visible issue: do first.
  2. Long class pages with "no record on file" sections: fold the sparse ones / move them lower; sticky mini table of
     contents; a persistent "buy the Hull Dossier" / "interested in a specific hull?" prompt after the overview.
  3. Finder: show a live count or preview of matching classes as answers are picked.
  4. More class pictures (contemporary photos, deck layouts, comparison callouts) — ties to BJ sourcing class pictures.
  5. Footer: more breathing room; check the compass rose is visible on other screens.
  Praised: the home essay, the look, Class Profile + paid dossier model, completeness %, sourced depth.
- ENGINE HOURS HONESTY CHECK (BJ Dec 2 2026, next to the B-52 systems work): old-school diesels ran ~10,000 hours before
  overhaul (smoky, leaky, still chugging); today's common-rail, intercooled, electronic engines don't last like that. A common
  trick: the hour meter "became disabled" and the listing says "hours per tachometer" ("like used-car dealers spinning
  odometers back with an electric drill"). Build: flag listings that say hours per tach / tach or hour meter replaced / meter
  not working; compare engine_hours readings across a hull's listings over time (hours that go DOWN = red flag in the paid
  dossier); hours per year since the engine's year vs the class norm; old mechanical vs common-rail expected life in the copy.
- CAMPER & NICHOLSONS (BJ Dec 2 2026): "not American but has to be part of the story"; also a builder (add as a builder,
  Nicholson sailboat classes). Sources: https://www.boatinternational.com/boat-presents/camper-and-nicholsons-history
  https://camperandnicholsons.com/the-brand  https://www.sailboat-cruising.com/Nicholson-Sailboats.html  (not read yet)
- CURATED LISTS: COLUMBIA FIRST (BJ Dec 2 2026, mid B-52 build): "Columbia needs to be on a heavily curated list, this and the
  50 to start". Source BJ sent: https://www.wardyachtsales.com/post/the-definitive-top-ten-go-anywhere-bluewater-cruising-monohull-sailboats-from-40-to-50-feet
  (Ward Yacht Sales top ten go-anywhere bluewater monohulls 40-50 ft). Read it, then ask BJ what "this and the 50" means
  (the Columbia 50, Bill Tripp 1965?) and what the curated list is (a page of hand-picked classes?). Not read yet.
- POWER BOATS GET SOME LOVE (BJ Dec 2): populate the power side and make it equivalent to the sailboats ("blow boats"):
  same depth of classes and hulls, class pictures, Class Profiles, finder (a power version of the Buyer's Guide: range, speed,
  Downeast vs express vs trawler), market report, State of the Fleet power table, restoration jobs that fit power (repower,
  running gear, gensets), and the same look. Check every new 5.0 page with a power class, not only sail.
  Sources BJ sent Dec 2 (builder histories for Bertram and Hatteras, for the power builder pages and class notes):
    https://bertram.com/  https://caminoalmare.com/bertram-yachts-history/  https://www.yachtbuyer.com/en-us/bertram/heritage
    https://www.hatterasyachts.com/our-story.html  https://privatenewport.com/the-hatteras-yacht-a-step-back-in-time/
  Little Harbor WhisperJet (BJ Dec 2): Ted Hood's waterjet Downeast express line, 1990s on (Hinckley built them after the 1999
    acquisition): WhisperJet 36, 38, 40, 44, 55; drafts about 20-26 in. Live has NO WhisperJet classes: Little Harbor 36/38/40
    (4/21/7 hulls) may mix the sailboats with WhisperJets, so split them by power/sail. Sources: https://sailwiki.com/designer/ted-hood/
    https://en.wikipedia.org/wiki/Ted_Hood  https://soundingsonline.com/boats/little-harbor-whisperjet-38/
    https://www.hmy.com/yachting/powerboat-guide/little-harbor/40-whisperjet-1996-2003
    More from BJ (for the class story): hull grew from Ray Hunt's deep-V Black Watch 30, stretched to 33-55 ft, with a convex
    planing surface aft and reworked chines (less slap at rest); Hamilton waterjets + twin Yanmar/Cummins diesels, 25-30 kn cruise,
    ~20 in draft (38, 40), no exposed running gear; bow thruster + joystick (forerunner of Hinckley's JetStick). Little Harbor
    Marine, Portsmouth RI; the Hinckley owners bought it March 1999; Hinckley built the 38 and 40 into the early 2000s, and the
    line shaped the Picnic Boat era. Sources: https://www.trawlerforum.com/threads/36-little-harbor-whisper-jet.15507/
    https://sailboatdata.com/designer/hood-ted/  https://www.wellingtonyachts.com/little-harbor-whisper-jet-38-for-sale/
  Lyman-Morse power (BJ Dec 2; Thomaston, Maine; cold-molded wood-composite hulls, Downeast/express): Hood series with C.W. Hood
    Yacht Design (35 LM, 42 LM, 46 LM, 57 LM; ~30+ kn), Monhegan 30 (jet), 38, 42; Hunt 54 Express Jet; LM46; Blackwatch 45
    (hybrid concept); LM Workboats = commercial aluminum (leave out). Check ref.power_builder and split Lyman-Morse classes
    sail/power (our "Lyman-Morse 40" Mischief is a sailboat). Sources: https://www.lymanmorse.com/designs/
    https://www.lymanmorse.com/semi-customs/  https://www.lymanmorse.com/brokerage/power-yachts/
    https://powerandmotoryacht.com/video-index/hood-42-lm-walkthrough/
    Their designs page (https://www.lymanmorse.com/boat-building/designs/, read Dec 2) lists NEW designs: power = Hood 42 LM
    (flybridge, hull #1 building), Hood 57 LM (express, launched Oct 2020, Volvo IPS), Hood 35 LM (dayboat), Blackwatch 45
    (hybrid-electric displacement); SAIL = LM46 Performance Cruiser, Ladd 110 Sloop. All 2020s: new builds, not classics, so they
    belong on the builder page as "building now", not as classes with hulls. Designers they build for: S&S, C. Raymond Hunt,
    Stephens Waring.
  Sabre Yachts (BJ Dec 2; founded 1970, Raymond / South Casco, Maine): built well-regarded sailboats (28, 30, 34, 36, 38, 42,
    362/402/386/426/452/456, Spirit daysailer) and now builds motor yachts only ("we now build motor yachts exclusively";
    sailboat end date not given on their site). Older power too: the SABRELINE line (1990s-2000s, BJ) and Sabre-badged Hard Top
    Express 34/38/42, Flybridge 36/42/48/54, Salon Express 42/48/54/66, 66 Dirigo, 47 Motor Yacht. Current: 38/43/45/51/58
    Salon Express (new builds: builder page "building now"). Our data has NO Sabreline classes, and our Sabre classes mix sail
    and power under one builder: "Sabre 42 Salon Express", "Sabre 38 Express" (and likely 43, 45, 47, 48, 53) are power;
    "Sabre 42" and "Sabre 38" may hold both. Split by sail/power, add Sabreline as its own power line. Sources:
    https://www.sabreyachts.com/  https://www.sabreyachts.com/about-us  https://www.sabreyachts.com/owners/heritage-models
    Sabre history BJ pasted Dec 2 (for the builder page and class story): Roger Hewson founded it 1970 in Maine (Sabre Scout 26
    first, then the Sabre 28, 580+ built); sail 28-42 ft through the 70s-80s. Power began 1989 with the Sabreline 36 "Fast
    Trawler". 1990-91 luxury tax + recession; Daniel Zilkha bought it 1991; mid-90s bought North End Marine (North End Composites,
    Rockland ME). Early 2000s: 42 Hardtop Express, then Salon Express models; launched sister brand Back Cove Yachts (also
    Downeast power: add Back Cove as a power builder). Sources: https://dimillosyachtsales.com/blog/a-brief-history-of-sabre-and-back-cove-yachts/
    https://bluewateryachtsales.com/news/sabres-storied-50-year-history-and-unwavering-success/  https://goodoldboat.com/behind-the-sabre/
    https://downeast.com/arts-leisure/full-speed-ahead-sabre-yachts/  https://sandyhookyachts.com/sabre/
    Videos (for "featured on video"): https://www.youtube.com/watch?v=LQuv9S8C8PY (Charlie & Roger Hewson)
    https://www.youtube.com/watch?v=zIsmfRLsSfo (Bentley Collins)  https://www.youtube.com/watch?v=sk-R9O8pC-o (Kevin Burns)
  Derecktor Shipyards (BJ Dec 2; added as a builder in migration 64, no classes: custom one-offs). History for a builder-page
    story paragraph: Robert E. Derecktor, Mamaroneck NY, 1947. Wooden ocean racers Brunonian 1949, Kaikoura 1955, Revonoc 1957,
    Windrose 1958, Syra 1962, Figaro IV 1962; early multihulls/FRP: Trimaran II 1956, FRP ketch Carina 1959, 52-ft cat Stranger
    1963. 12-Metres: Valiant 1970 (S&S, last wooden 12-Metre contender), Mariner 1974 (Britton Chance), Stars & Stripes 1986
    (Dennis Conner, Fremantle). IOR: Thunderhead 56 (1974), maxi ketch Ondine 80 (1974), One Tonner America Jane (1975).
    Finished the 88-ft carbon sloop Shaman (1997). Restores 12-Metres (Lionheart) with the 12 Metre Yacht Development
    Foundation. Sources: https://derecktor.com/history/ https://en.wikipedia.org/wiki/Derecktor_Shipyards
    https://derecktor.com/derecktor-built-vessels/ https://shipbuildinghistory.njscuba.net/us-yacht-large/derecktor/
    https://issuu.com/derecktorshipyards/docs/derecktor_book_final
    Derecktor notable sail builds (BJ Dec 2; for the story and a roster to match hulls by name + year + length):
      Brunonian 30 Gulfstream sloop 1949; Adios 30 Gulfstream (S&S) 1954 -> Plover; Kaikoura 42 yawl 1955; Antilles 46 ketch 1957
      (built for Percy Chubb); Revonoc 43 yawl 1957; Carina 38 FRP ketch 1959 -> Windrose; Salmagal III 47 yawl 1961; Figaro IV
      51 yawl 1962; Palawan 58 sloop 1965 -> Palawan III; Cruzan 65 motorsailer 1967 -> Amorosa; Salty Tiger 47 yawl 1969;
      Exact 69 motorsailer 1970 -> Rhapsody; Valiant 12-Metre 1971 (AC); Equation 61 racing yawl 1971 -> Pandion (lengthened
      to 68); Mariner 12-Metre 1974 (AC); Ondine 80 maxi ketch 1974; Boomerang 81 IOR maxi 1983; Unfurled 71 performance
      cruising sloop 1985; Stars & Stripes '85/'86 12-Metre; Altair 96 S&S aluminum cruising sloop 1996.
    Builders page has no "story" paragraph yet (only molds/plans links): add one per builder (Derecktor, Sabre, Bertram,
    Hatteras, Little Harbor, Lyman-Morse histories are all in these notes).
- TWO-YARD BUILDS (BJ Dec 2: hull molded at one yard, deck/interior at another; "arcane, but we might run into it"). Schema had
  it since migration 5 (`hull_completed_by`); the dossier now shows "Hull molded by / Finished by" (cf7d7a7). No data yet. Known
  cases to record as found: Little Harbor (Taiwan-molded hulls, US finish), Hinckley 38 (Hughes Boat Works hulls, per Wikipedia),
  Shaman 88 (molded elsewhere 1997, finished by Derecktor). Add a class-level note when a whole class was built this way.
- ASK NALA (BJ Dec 2, from xplor.io's "Ask Pilot"): an "ask about this boat / class" chat on the Class Profile and the dossier,
  answering ONLY from our own facts (cited, "not on file" when we don't know; never owners' identities). Needs the Claude API
  (running cost per question: decide free vs paid perk, e.g. included with a dossier, a few free questions a day for members).
  Persona and icon (BJ): Nala the AI as a friendly Caribbean woman in a classic nautical outfit (navy-and-white, captain's
  cap), an illustrated avatar in the site's look; professional and warm, not a cartoon pin-up. Art to be made or commissioned
  (see research/art_candidates.html for the art pipeline); BJ approves the final image.
- SIMILAR CLASSES on the Class Profile: built Dec 2 (same kind, within ~4 ft, overlapping years, other yards first).
- CHARTER WEAR FLAG (BJ Dec 2): vintage Swans and Hylas long based in the Caribbean are often ex-bareboat charter ("chartered
  by rich a-holes and trashed"); Hylas lean captained charter. Sharpen the dossier's charter signal: Caribbean home port /
  AIS seasons there + charter listings -> "ask for her charter history and a thorough survey". Hylas stays in (BJ debated:
  Taiwan, not the Maine-craftsman angle; many, big, nice): maybe a "Taiwan offshore cruisers" group on the Builders page.
- EGG HARBOR (BJ Dec 2): staging done (migration 65 + infra/envs/live/egg_harbor.sh: 19 classes 35-60 ft, +743 hulls; 30-34 ft
  groups are under the size rule). Story/videos: https://www.youtube.com/watch?v=LxZHi148UbA (Rise and Fall, Forgotten
  Outboards) https://www.youtube.com/watch?v=aourq1jLIis (closed with a full order book, Telltale Boats).
- CAPE DORY + ROBINHOOD (BJ Dec 2): staging done for the sail groups (migration 66, 25 ft floor; Cape Dory 25/26/27/30/31/33/36/45,
  Robinhood 33/36, +439 hulls). BJ: Cape Dory 40 and 42 are power (trawlers): done (infra/envs/live/cape_dory.sh, +110 hulls).
  STILL TO DO: split the Cape Dory 28 group (sail 28 + 28 Flybridge trawler from 1984) by HIN/year. Molds -> Robinhood (sail), Newport Shipyards (power)
  in data/builder_lineage.csv (accept on the References tab). Source: https://en.wikipedia.org/wiki/Cape_Dory_Yachts
- SUGGEST A CLASSIC (BJ Dec 2, member feature): a signed-in member suggests a class (or builder) we don't carry: builder, model,
  years, why it's a classic, optional link. Lands on a console tab for BJ (accept -> add builder/aliases/size floor and run the
  catalog, like Egg Harbor and Cape Dory today; or decline with a note). Show the member "Suggested by you: now on file" when
  added, and count votes when several members ask for the same one (a demand signal for what to add next). Reuse the inquiry
  form/notice-email plumbing.
- CURATORS TAB (BJ Dec 2, not a top priority): a discreet "Curators" link on the home page opens the curator console from the main app,
  password protected, for members of a curator security group only (BJ the first member). Today the console is local only, the public
  app never mounts its screens, and its web database login cannot curate. Proposed shape: a separate container app on its own
  subdomain (curators.yachtpedigree.com), Microsoft Entra sign-in with MFA restricted to the group, its own database role;
  CURATOR ("curator:bj", fixed in main.rs) becomes the signed-in person, so every decision records who made it. Loaders and
  one-click batch jobs stay local. Link hidden or plain to the public: BJ to choose.
- PARKED IDEA (BJ Dec 2): mass-market sister site, "doesyourboatfloat.com", a Carfax for production boats (Catalina, Hunter, Beneteau,
  Jeanneau ...). BJ not sure he wants to go there, least of all in power. Domain not checked.
- PARKED IDEA (BJ Dec 2): private aircraft, same paradigm (provenance, meticulous maintenance records). See "Extend the pedigree
  paradigm" above. To check first: what aircraft title/history sellers already offer; how open the FAA registry, ADs and NTSB data are.
- TO DO, not top priority (BJ Dec 3): a "Sailing Legends" tab on the public site: short bios and what each has done for yachting. To start:
  Ted Hood, Walt Schulz, Henry Hinckley, Ted Turner, Dennis Conner, Bill Koch, Nat Herreshoff, Captain Q. (Living people: public, sourced facts only.)

**THEODORA and boats like her (BJ Dec 3 2026: "boats like this have to be included").** Nothing loaded yet; live needs BJ's word.
- THEODORA is not on file. Lyman-Morse is her BROKER (title of the video BJ sent), not her builder. Built in New Zealand by Ian Franklin
  Boatbuilders, launched 2010, to Sparkman & Stephens design 602 (REVONOC, 1945): yawl, centerboard, cold-molded kauri, 45'3" x 12'.
  Builder's town disagrees (Christchurch / Picton): pending. 2019 refit "Brooklyn Boatyard" (Brooklin?): pending.
  Sources: classicyachtinfo.com/asp_yachts/theodora, unitedyacht.com listing 9585587, boats.com 9585587.
  Coast Guard: no. 1300803, 45.0 x 12.0, Northport MI, hull id ABM000034Q13, builder and year blank, hull recorded FRP, document expired;
  our load goes by builder, so it missed her. Match by name, length, beam and port (strong, not certain). NOT 1276901 (a 30.5 ft Theodora).
- BJ (Dec 3): "This goes in the lyman morse class" (Theodora) and "put wind walker in the lyman morse fleet". Windwalker is the Hood Custom 60,
  built 1999 by Lyman-Morse, 60.0 x 16.0, Newport RI, MJEH60018999, Coast Guard no. 1086426: NOT on file (the 3 Windwalkers on file are a Sabre,
  a Shannon and a Ta Shing). Designer Ted Hood per a broker brochure only. Sources: Coast Guard file; shestakovyachtsales.com (Windwalker II).
  To do as its own point release. ASK BJ before building: show Theodora on the Lyman-Morse page as sold by Lyman-Morse (she was not built there).
- BJ (Dec 3), RULE FOR CUSTOM BOATS: one-offs, one of each, and the work can be split: designed by one architect, hull built at one yard,
  interior and deck at another (Hinckley, Lyman-Morse, Derecktor). The database already has separate links hull_built_by,
  hull_completed_by, refit_by, designed (hull_completed_by: no rows yet; report.rs already reads it, class and builder pages do not). To build: show each on the dossier and
  class page, and list a boat under every yard that worked on it, with what it did. Each role needs its own source; unsure = pending.
  BJ says Theodora is an S&S design built by Lyman-Morse; the three sources say Franklin, NZ: open, pending.
- BJ DECIDED (Dec 3): the group is called "Designer Custom One-Offs" and is grouped BY NAVAL ARCHITECT, not by yard (Ted Hood: Windwalker;
  Sparkman & Stephens: Theodora). Yards that built, finished, refitted or sold her are links on the boat. Replaces the earlier
  "New builds to classic designs" group and the custom section on the Lyman-Morse page.
- BJ (Dec 3): LAMLASH "needs to be" in: Ted Hood, Little Harbor 59, 1990, 59' x 16'2", hull from Taiwan (exact yard not confirmed). Our research:
  research/hulls/lamlash.md (a Little Harbor 58/60 with 1 ft added aft and a shorter mast: one of a kind as built, from a series).
  Not in the Coast Guard file under that name; hull id unknown.
- BJ DECIDED (Dec 3): Lamlash is NOT her own class and not a one-off: she is a LITTLE HARBOR 58, customized (shallow underbody, extra foot).
  Replaces the one-off idea. Rule: a customized boat from a production run stays in its class, with the changes noted on the boat.
  There is no Little Harbor 58 class on file: the seven with hull ids LHB58001 to LHB58007 (1989-1991: Entertainer, Life Uncharted, Sugar,
  Integrity, Sovereignty, Magic, Tyche) are filed as Little Harbor 60, because the load groups by measured length (59.3 ft). Proposal,
  needs BJ's yes: new class Little Harbor 58, move those seven, add Lamlash; Beau Geste (1994) stays a 60.
  American Promise (LHB600001E58, 60.0 ft, 1985) is not on file.
- BJ SAID YES (Dec 3) to the Little Harbor 58 move: migration 89, built and rehearsed on a copy of live, NOT live. It also adds Lamlash and takes
  the 60's length and beam (59.3 x 16.2, the seven 58s' median) off the 60 page: show BJ that line at release.
- BJ (Dec 3): VERISSIMO, Alden 63, 1998, goes in Designer Custom One-Offs with Windwalker and Theodora, under John G. Alden Naval Architects.
  Facts: research/hulls/verissimo.md. New builder: Eric Goetz Custom Boats, Bristol RI (hull and deck; finished at Derecktor).
- BJ sent (Dec 3) youtube.com/watch?v=tspQn9_1zW4: Wellington, "1986 Little Harbor 50 Endeavor": NOT Lamlash. ENDEAVOR is on file twice (Curtis
  Stokes 2861321 and Wellington 1986-little-harbor-50-endeavor), likely one boat: merge only on BJ's yes. The seller's 2025 refit and new
  2026 engine are the broker's claims. Video to add to her once BJ confirms.
- Other Little Harbors on file twice, likely one boat each: Beau Geste (60), Brise de Mer (53), L'Equipe (53), Malamok (46), Tumblehome (51).
- Lyman-Morse: 32 hulls on file; the Coast Guard file holds more (Hoatzin, Kiwi Spirit, Nala 52, Pyxis, Ringleader, Seaborn, Windwalker,
  Yonder spelled "Lyman-Mores" and others; sail or power not checked one by one). Make the list for BJ first. Look at: Sarah Jane and
  Mystery twice (two brokers), two Fontaine 63 designs.
- Why such boats are missed: the load goes by builder, and 2000-on boats are set aside by the 1999 split. Proposal: a group
  "New builds to classic designs" (Theodora, Aquila S&S 56, Anna 65, LM46), each boat approved by BJ.

**Page and sales releases (BJ Dec 3), after release 1 (shorter class pages):** 2 dossier offers with the price; 3 Where in the World (home
panel, class maps); 4 class graphics; 5 search basics; 6 class text, five at a time (Bermuda 40, Cape Dory 36, Shannon 38, Sabre 38,
Valiant 40); 7 guides (centerboard or fixed keel; what to inspect on 1970s-1990s boats); 8 link gaps.

**Long releases (BJ Dec 3: "enduring long pushes is prob status quo for now but note it"): NOT NOW, nothing to build.** Release 1 took about 86
minutes: page check 51, before-backup 5, reading live pages 8, push and images 2, deploy 2, compare after 12, after-backup about 6.
Idea for later: page_check.sh without new migrations runs new code on the Mac against live over the internet; always use rehearse.sh's
local copy instead (about 4 min this morning). Cause is likely, not measured. Run old and new checks side by side before relying on it.
Also open: group small page/wording changes 2 or 3 at a time; data moves, migrations, login, payments and infrastructure stay one at a time.

**MacBook Pro as backup dev machine (BJ Dec 3: "put that on the list ... in case one of my cats knocks a beer over into my M4"): TO DO, a quiet day.**
Development stays on the M4 (not Azure). Standby only: never two machines developing or releasing at once. Steps: install the tools; restore
project, Claude memory and settings, and keys from a backup (proves a restore on another machine; BJ enters passwords and keys); one backup
set that does not sit on the M4 or beside it; guard_check.sh and one page check pass there. No release from it until BJ says so.
USB DRIVE ENCRYPTION: NO (BJ Dec 3: "no way i encrypt my drive that is just inviting disaster"). Don't raise it again.

**Offsite copy (BJ Dec 3: "build local now but don't encrypt my stuff locally"): LOCAL PART BUILT,** tools/offsite.sh: locks a complete backup set
into one encrypted file for upload; local backups stay plain. Tested on the 15:57 set (3.4 GB, 1 min 47 s, 49 files identical; opened in 56 s;
wrong password, damaged file and overwrite all refused). Nothing uploaded. Left: BJ types a password into ~/.nala_offsite_key and keeps it on
paper; upload to the existing private "backups" container (writes to live Azure: BJ's word; delete protection there not checked).
Leftover test folder for BJ to delete: /Volumes/yachtpedigree/offsite_test_40457.

**ChatGPT's business review (BJ pasted it Dec 3, "add to backlog"; it had not read the site, its own words).** In order:
1. Public sample dossier, linked from the home page. 2. Dossier: confidence by category (identity, build, history, refits; no single score),
evidence labels (primary, secondary, reported, unresolved), "open questions". 3. Search basics (release 5, move up?): sitemap has 301 addresses,
page check reads 601, reason not checked; Sabre 38 page has no structured data and no canonical link. 4. Year-by-year refit log; "send a
correction" form. 5. Broker package: show 2 or 3 friendly brokers a sample before building. Also: keep $29, test one hand-researched tier; say
how the human curation works. Not now: subscriptions, referral fees, "Verified"/"Documented" badges ("Researched" is safer). Owner names stay
private: offer number of owners, names, ports, dates. Not a marketplace.
Competitors (quick look Dec 3): Classic Yacht Info (closest: 2,000+ yachts, GBP 20/year, history members-only, free teaser); Classic Yacht
Register of Heritage (472 names, free, reader corrections); Sandeman (broker; refit logs, about 70 photos a boat); Yachtpedia (says 16 vessels,
sample dataset); Nautipedia (21,217 entries, Italian wiki). Not seen: sailboatdata (refused the reader), Classic Yacht Association register.

## OWNER AND BUILDER SCREENS (BJ Dec 12 2026: "owners builders first skip brokers different biz case")
Public-site screens to suggest facts. Every change waits in the curator's review queue; nothing goes public until accepted.
Reuse: email sign-in, "this is my boat" (myboat.rs), the curator editor (entry.rs). One small release each, not started:
**1 and 2 are TOP PRIORITY (BJ Dec 12 2026: "case 1 and 2 top priority"); 3 comes after.**
1. Owner edits a claimed boat: facts, refits, equipment. Owner's name never shown. Claiming is only a checkbox today: no proof of ownership.
2. Owner adds a missing boat (35 ft and $200K rules apply).
3. Builder account, approved by BJ: suggest changes to their history, classes, hull lists. To settle: proof they speak for the yard;
   no customer names taken from hull lists.
Brokers: SKIPPED for now, a different business case. The /services/brokers inquiry page stays as it is.

- SEGUINS (BJ Dec 12: new classes under BOTH Sparkman & Stephens and Lyman-Morse; he is sending a story). NOTHING LOADED, needs his yes.
  Sources: HINs in bronze.uscg_vessel (MJES44nn = Seguin 44 hull nn); yard list https://navalmarinearchive.com/sbh/shipyards/yachtlarge/lymanmorse.html
  (has private owners' names: do not copy them); MAGIC https://www.lymanmorse.com/sailing_yacht/magic/ ; S&S design 2396, 14 boats from one hull
  mold, 44 and 46 differ only in the transom (blog copy of the S&S text: https://boatkitsforbeginners.blogspot.com/2015/01/design-2396-seguin-series-44-and-46.html).
  Seguin 44/46, on file under "Lyman-Morse 45/46": 02 ALETHEIA 638496, 04 ASTRIS 657990, 06 MAGIC 654874, 07 GALAVANT 1085573, 09 FIRST LIGHT 663132,
  10 BOHEME 665380, 11 THISTLE 673305, 12 REBECCA 675806, 14 MYSTERY 913473, 15 LARK 938464.
  Not on file: 01 HOBNOB 637915 (1981, the first), 05 ALERT 680907, 08 FIDELIS 662105. 03 and 13: name unknown.
  Seguin 40: FLIRT 699019, NICHE 916562, ASTRAL WEEKS 902153, MISCHIEF 698336 (HIN MJES40nn). Seguin 49: CHEWINK 916613 (4901), INISHARON 961752 (4903,
  now under "52"); 49-02 NARNIA 935183 not on file. S&S as designer of the 40 and 49 NOT confirmed yet.
  Pending, not shown to be Seguins: MINKE 1041601 (1996), GRAY WOLF 1045079 (1995). MAGIC: yard page says 1983, Coast Guard 1982 (Coast Guard wins).
  MAGIC refit, yard page: new carbon spade rudder and bulb keel by Jim Taylor; LOA 45'10", LWL 34'10", beam 12'8", draft 5'11", 30,855 lb.
  BJ DECIDED (Dec 12): the 44 and 46 are ONE class, "Seguin 44/46" (S&S design 2396; link to S&S and Lyman-Morse).
  Correction: the Seguin 40 is credited to Craig V. Walters (sailboatdata, keelindex, sailboatlab), NOT S&S; he is also credited with the 48 (ANDI 695145,
  yard no. 48-01). Designer of the 49 not found: pending. One sailboatdata page also credits him with the "shoal draft centerboard Sequin line".
  Class moves to show BJ before loading: class "Lyman-Morse 46" becomes "Seguin 44/46" (all 8 boats stay); ALETHEIA and LARK come in from "45" (leaves MINKE alone there);
  FLIRT, NICHE, ASTRAL WEEKS, MISCHIEF go from "40" to Seguin 40 (leaves GRAY WOLF); CHEWINK from "49" and INISHARON from "52" to Seguin 49
  ("49" becomes Seguin 49; "52" keeps AOIFE, SOUTHERLY, WHIZZBANG). Add HOBNOB, ALERT, FIDELIS, NARNIA.

**Seguin classes: drafted and tested on a local copy (Dec 12 2026), NOT on live.** Files: data/curation/seguin_2026-12-12.sql, seguin_live.sh;
old class addresses kept by RENAMED in code/console/src/public.rs. Order: release the code first, then
`infra/envs/live/mutate.sh bash data/curation/seguin_live.sh`, only after BJ's yes to the class moves. RUMBLE is not a Seguin (picnic boat).
Still pending: designers of the 40 and the 49, NARNIA (49), ANDI (48).
**BJ Dec 12 2026, "Yes, load them":** the Seguin class moves above are approved (he saw the list). Run the load right after the next code
release is live (the release running on Dec 12, cc958b3, does not have the RENAMED code).
**BJ Dec 12 2026, "Yes, release it":** push + release the next code (Duesenberg essay, old Seguin addresses) once cc958b3 has finished; then the Seguin load.

## Added Dec 12 2026, evening
- Refit yard pages: Yacht Service Ltd (Amityville NY) first; Yachtwerft Glueckstadt (Germany, Swan 57 KAIROS) a candidate. Facts in data/curation/videos_batch5_2026-12-12.md.
- Life map: plan in business/LIFE_MAP_PLAN.md; release 1 "Her story page" is a saved patch.
- AIS numbers with from/to dates, so a number reissued to another boat does not mix tracks: parked by BJ until a real wrong track shows up.
- business/FIND_YOUR_OLD_BOAT.md says JESSICA is hull #172: unproven, fix the wording before any use.
