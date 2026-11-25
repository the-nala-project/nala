# Yacht brokers: the main raw source of pedigree candidates

Nov 25, 2026. Brokers matter less for their own backgrounds than as the **feed**: most pedigree hulls surface first as listings. This file covers how to identify brokers, how to model them and their listings, and how to collect listing data **legally**.

> Not legal advice. The collection policy below is a working rule set. Have a lawyer review it before the product launches (business/LEGAL_CHECKLIST.md).

## 1. Who the brokers are (start list, East Coast pedigree)
| Type | Examples (sources below) | Why they matter |
|---|---|---|
| **Builder- or designer-affiliated brokerages** | **Hinckley Yacht Brokerage** (in-house since 1970; CPO warranty for listed Hinckleys) [HY-BRK]; **Sparkman & Stephens brokerage**, Newport RI [SS], [ITB-SS]; **Concordia Company brokerage**, South Dartmouth MA (Concordias, Hinckley Pilots) [CONC-BRK]; **Brooklin Boat Yard brokerage**, Maine to Mid-Atlantic, "personally vetted" classics [BBY-BRK] | Highest-quality pedigree listings; they know hull histories; natural first partners |
| **Classic and wooden-boat specialists** | Rockport-area brokers (e.g. Concordia GOLDEN EYE, Alden/Lyle Harrington yawl refastened by Rockport Marine, 2018) [BW-GE], [BW-ALDEN]; **Artisan Boatworks** (Rockport) [BBY/ARTISAN]; **Sandeman Yacht Company** (UK, world-class classic specialist) [BI-SAND] | Wood and restoration expertise (feeds decision 28's authority list) |
| **Large general brokerages with pedigree inventory** | Denison Yacht Sales, Worth Avenue Yachts, United Yacht Sales, Brewer Yacht Sales (YBAA members), Wellington Yacht Partners, Stonington Yacht Sales, Nest Seekers | Volume; many syndicated duplicates |
| **Bernard's named brokers (Nov 25)** | **East Coast Yacht Sales**: Bernard calls them "the Chevy dealer", i.e. the high-volume Northeast dealer. Founded Yarmouth ME 1986; offices in Belfast (at Front Street Shipyard), Camden, Portsmouth RI, Mystic CT, Manchester MA, Annapolis and more; dealer for J/Boats, Grand Banks/Eastbay, MJM, Axopar [USH-ECYS], [TOT-ECYS], [AXO-ECYS]. **Berthon USA**: Newport RI arm of Berthon International (Lymington UK, brokerage since 1935); East Coast Newport → Florida/Keys; **the go-to for pre-owned Swans** and Scandinavian yachts [BERTHON-USA]. **Wellington Yacht Partners**: Portsmouth RI (Melville) + Portland ME satellite; ~9 long-tenured brokers; classic inventory, e.g. a **1936 Rhodes 53 Bermuda cutter** ($795K), a 1992 Hinckley Sou'wester 51, LAMLASH (2026), and a W46 *Mustang* (Joel White W-class) [YBR-WELL], [SYI-WELL]. **Stonington Yacht Sales**: 194 Water St, Stonington CT; e.g. a 1999 Hinckley Sou'wester 52 [BSK-STON] | High-value pedigree flow; Wellington and Berthon are strong first partner candidates |
| **Donated-yacht programs** (non-broker sellers) | **Maine Maritime Academy** sells donated yachts through YATCO brochures on its giving pages (e.g. *Kirawan*, *Triumph*; NALA was an MMA donation) [MMA-KIR] | Often pedigree boats at motivated prices; other academies and sail-training programs to check |
| **Individual brokers (people)** | Named on each listing | Move between firms like naval architects do; licensed per state (e.g. Florida yacht and ship broker licence) |

## 2. Entity model (extends `party` and `listing`)
- **Brokerage firm** (`party` kind = firm, role = broker):
  - Offices and regions.
  - Type (builder-affiliated / specialist / general).
  - Associations (**YBAA**, **IYBA**, CYBA…).
  - **MLS memberships** (YBAA MLS, IYBA/YachtBroker.org MLS, YATCO).
  - Specialties (classic, wood, sail, power).
  - Status, website, robots/ToS status (see §4).
- **Broker (person):** name, licences (state, number, expiry), firm history (`worked_at` edges, same as architects), specialties.
- **Listing** (already in schema v0, extended):
  - Canonical listing + **listing appearances**: platform, platform listing id (e.g. YATCO 272424), URL, first/last seen.
  - Asking-price history.
  - Status (active / pending / sold / withdrawn / "not for sale").
  - Sale terms and restrictions (e.g. LAMLASH "not to US residents in US waters").
- **Syndication:** one boat → one listing contract → **many appearances** (LAMLASH appeared on 6+ sites). Entity resolution merges appearances into one listing, and listings into one hull.

## 3. How to identify candidate brokers and listings
1. **Start from admitted models and pedigree builders:** search each builder-affiliated brokerage (Hinckley, Concordia, Brooklin, S&S, Lyman-Morse, Morris) and specialist classic brokers.
2. **Association and MLS directories:** YBAA and IYBA member lists give firms, regions and licences.
3. **Owners' associations' "for sale" pages** (Concordia, Bermuda 40, Alberg, Little Harbor owners): often the earliest signal.
4. **Classic-boat marketplaces with permission:** WoodenBoat classifieds, Off Center Harbor.
5. **Backtracking from hull research:** every listing found while researching a hull (ANNA, NALA, LAMLASH, B-40s) adds its broker.
6. **Members and owners:** owners register boats; buyers report listings they find.

## 4. Collection policy: legal routes only (decision 33)
**Principles:**
1. **Facts** (price, LOA, year, builder, location, status) are generally not copyrightable.
2. **Photos and descriptive text are** copyrighted, by the broker or the photographer.
3. **Terms of use are contracts.** If a site forbids automated access, we don't automate it, whatever we think of their hypocrisy.

| Route | Status | How |
|---|---|---|
| **Licensed MLS feeds** | **Green (preferred)** | IYBA/YachtBroker.org and YBAA MLS share listing data under signed feed agreements with member firms (IYBA's "YBR data feed authorization" covers display including other brokerages' listings) [IYBA-FEED], [YBR-MLS], [YBAA-MLS]. Route: a **partner member brokerage** authorizes a feed to us, or we qualify as a licensed data vendor. Read every clause on re-display, sub-licensing and fees (the NAR syndication checklist is a good template) [NAR-SYND] |
| **YATCO** | Green if licensed | Large broker listing network (LAMLASH 272424). Ask about a data licence or partner-broker feed |
| **Broker direct feeds / partnerships** | **Green** | A broker sends its own listings (XML/CSV/email) under a short written agreement. In return: hull provenance pages, leads, "verified history" badges that help them sell. This is the trade segment of business/PLAN.md |
| **Owner submissions** | Green | Owners add their own boat and documents (MEMBER_FLOWS) |
| **Public registries and archives** | Green | Lloyd's (decision 24), USCG documentation search, class registries |
| **Polite fetch of individual broker sites** | **Yellow (case by case)** | Only where robots.txt allows **and** the ToS don't forbid it. Identify our crawler; rate-limit; facts only; store the raw page in bronze privately for provenance; **never republish photos or descriptions**; link back to the listing; honor removal requests within 5 business days. Log each site's robots/ToS check (date, result) |
| **YachtWorld / Boats Group sites (YachtWorld, boats.com, BoatTrader)** | **Red: never** (decision 8 stands) | Their terms prohibit it. Manual reading for research is fine; no automated collection, no copying |
| **Any site whose ToS forbid automated access; logins or paywalls; CAPTCHA bypass** | **Red** | Never |
| **Republishing listing photos or text without a licence** | **Red** | Never; link or license instead |

**Why the legal route is also the better business:** brokers are the **trade customers** in the business plan. A broker who gives us a feed and gets verified-provenance pages and leads is a paying partner, not an adversary. Scraping them would burn the most valuable relationships before the product exists.

## 4a. Site policy check results (Nov 25, 2026; tools/site_policy_check.py → data/site_policy.csv)
| Verdict | Sites | What it means |
|---|---|---|
| **YELLOW_OK** (6) | Hinckley Yacht Brokerage, United Yacht Sales, Captain's Market (ex-Brewer), Blue Water Yacht Sales, Artisan Boatworks, Maine Maritime Academy | robots.txt allows our crawler, no bot wall, no anti-scraping clause found: **polite, fact-only fetch permitted** |
| ~~REVIEW (8)~~ → **human-read Nov 25 by Claude, **confirmed by Bernard**** | Denison, Worth Avenue → **RED_TOS**; Concordia, Brooklin, Wellington, Berthon, East Coast Yacht Sales, Sandeman → **YELLOW_OK** (no terms of use found; robots allows) | See data/site_policy.csv for the clause quotes. **Lesson:** Denison's terms sit in a Termly iframe that the automated checker can't see, so **every 'no terms found' result needs a human or browser check** |
| **REVIEW** (8, original) | Concordia Co., Brooklin Boat Yard, Wellington, Berthon, East Coast Yacht Sales, Denison, Worth Avenue, Sandeman | robots allows, but **no terms page found** automatically. Bernard (or Claude, for Bernard to confirm) reads the site's terms before any fetch |
| **RED_ROBOTS** (1) | Sparkman & Stephens | robots.txt disallows: **never automate**; partnership/feed only |
| **RED_MANUAL** (3) | Stonington Yacht Sales, Lyman-Morse, Nest Seekers | Bot protection: **manual reading or partner feed only** |

Crawler identity: `NalaProjectBot/0.1`, 2-second delay, robots.txt honored. The checker reads only robots.txt, the home page and the terms page; it collects **no** listing data.

## 4b. YouTube and broker videos
- **Public on YouTube ≠ public domain.** The broker (or videographer) keeps the copyright.
- **Allowed:**
  - Link to the video, or embed it with **YouTube's own player** (the uploader permits embedding unless they disable it), credited to the broker, on the hull page.
  - Store the video id, title, channel and date as facts.
  - The **YouTube Data API** (official, free quota) can list a channel's videos and metadata; it needs a Google Cloud API key (Bernard's account, key in Key Vault).
- **Not allowed:**
  - Downloading or re-hosting the video.
  - Ripping frames or audio.
  - Pulling captions from third-party videos outside the API terms.
- Each broker's channel goes in `media_channel` (schema) and the roster; each video is a `listing_appearance` (platform 'YouTube') and/or a `media_asset` (link-only, decision 16).

## 5. Use case: name collision (adds to CURATION_USE_CASES as UC-6)
- **ANNA (A):** Stephens Waring / **Lyman-Morse**, 65'6", launched **2018**, never listed (Bernard's #1).
- **ANNA (B):** **Brooklin Boat Yard**-built **S&S 56** sloop, **2007**, listed at **$995,000** (Brooklin brokerage; also on Brewer Yacht Sales) [BBY-BRK], [BREWER-ANNA].
- Same name, different hulls, both pedigree. The matcher must **never** merge on name alone; it needs builder + year + LOA (+ official number / HIN).
- Side effect: ANNA (B) is a new admitted-tier candidate (Tier 1, Maine-built S&S design).

## 6. Next steps
1. Build the broker roster (firm, type, region, associations, MLS) starting with the §1 list.
2. Draft a **one-page broker partnership offer**: feed for provenance pages and leads.
3. Ask a partner broker (Hinckley, Concordia or Brooklin) about an IYBA/YBAA MLS feed authorization.
4. Write the **robots/ToS checker** into the collector agent (log per site, block on "no").
5. Add `listing_appearance` and broker licence fields to the schema.

## Sources
- [USH-ECYS] US Harbors, East Coast Yacht Sales (Yarmouth): https://www.usharbors.com/business/east-coast-yacht-sales-yarmouth/
- [TOT-ECYS] Trade Only Today, "East Coast Yacht Sales adds Maine office": https://tradeonlytoday.com/dealers/east-coast-yacht-sales-adds-maine-office/
- [AXO-ECYS] Axopar dealer page, East Coast Yacht Sales: https://www.axopar.com/dealers/east-coast-yacht-sales
- [BERTHON-USA] Berthon International, Berthon USA review 2025: https://www.berthoninternational.com/berthon-publications/yacht-market-report/berthon-usa-review-2025/
- [YBR-WELL] YachtBroker.org, Wellington Yacht Partners: https://www.yachtbroker.org/professional-yacht-brokers/wellington-yacht-partners/portsmouth/wellington-yacht-partners
- [SYI-WELL] Superyacht Intelligence, Wellington Yacht Partners: https://superyachtintelligence.com/broker/?id=905556
- [BSK-STON] boatseekr, 1999 Hinckley Sou'wester 52 (Stonington Yacht Sales): https://boatseekr.com/boats/1999-hinckley-sou'wester-52-stonington%2C-ct%2C-us-6a48ae2d7d6e32f44b339964
- [MMA-KIR] Maine Maritime Academy, Kirawan YATCO brochure: https://mainemaritime.edu/giving/wp-content/uploads/sites/41/2025/01/Kirawan_Yatco_Brochure.pdf
- [HY-BRK] Hinckley Yacht Brokerage (example listing page): https://www.hinckleyyachts.com/brokerage/allegro-3725583/
- [SS] Sparkman & Stephens: https://sparkmanstephens.com
- [ITB-SS] itboat, Sparkman & Stephens broker (Newport RI): https://itboat.com/brokers/2829-sparkman-stephens
- [CONC-BRK] Concordia Company brokerage: https://www.concordiaboats.com/brokerage
- [BBY-BRK] Brooklin Boat Yard brokerage: https://www.brooklinboatyard.com/bby-brokerage ; https://brokerage.brooklinboatyard.com/
- [BW-GE] Blue Water Yacht Sales, 1960 Concordia GOLDEN EYE: https://bluewateryachtsales.com/mls/yachts-for-sale/concordia-1960/2823472
- [BW-ALDEN] Blue Water Yacht Sales, 1974 Alden Lyle Harrington 42 yawl: https://bluewateryachtsales.com/mls/yachts-for-sale/alden-lyle-harrington-42-yawl-1974/2828483
- [BI-SAND] Boat International broker directory, Sandeman Yacht Company: https://www.boatinternational.com/yachts/luxury-yacht-broker-directory/sandeman-yacht-company
- [BREWER-ANNA] Brewer Yacht Sales, 2007 Brooklin Boat Yard 56 ANNA: https://breweryacht.com/listings/2007-brooklin-boat-yard-56-ft-anna/2837209
- [IYBA-FEED] IYBA, YBR data feed authorization: https://iyba.org/ybr-data-feed-auth
- [YBR-MLS] YachtBroker.org MLS authorization agreement: https://info.yachtbroker.org/mls-authorization-agreement/
- [YBAA-MLS] YBAA MLS announcement: https://associationdatabase.com/aws/YBAA/pt/sd/news_article/419662/_PARENT/layout_details_benefits/false
- [BG-TERMS] Boats Group terms and agreements: https://boatsgroup.com/?p=6778
- [NAR-SYND] NAR, checklist for syndication agreements: https://www.nar.realtor/syndication/checklist-of-issues-to-address-in-a-syndication-agreement
