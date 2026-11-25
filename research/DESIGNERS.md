# Designers and design houses: entities, relationships, feeds

Nov 25, 2026. First pass: S&S, Ted Hood, Crealock, Tripp, Taylor, Hoek, Alberg, plus the people and firms their lineage pulls in.

## 1. Why designers are hard to model
- **People move.** Ted Fontaine apprenticed under Hood, became chief designer in 1985, then bought the design group's assets. Jim Taylor did 5 years at Hood, then started his own firm. Bill Tripp worked for Phil Rhodes and then S&S before going solo.
- **Firms outlive, split, rename and get sold.** Hood's design group went to Hinckley (1999) and then to Fontaine (2001). Brooklin Boat Yard Design Associates became Stephens, Waring & White, then Stephens Waring. Tripp & Campbell split.
- **Credit is shared.** "Sabre Design Team with Jim Taylor". A firm name vs the person who drew it (S&S: Olin Stephens vs later staff).
- **Plans live somewhere else entirely.** S&S plans at Mystic Seaport; Alberg plans at the Peabody Essex Museum; for many others it's unknown.

So a designer is a **node in a graph** (Apache AGE), not a row with a "designer name" column.

## 2. Entities
| Entity | Examples | Key attributes |
|---|---|---|
| **Person** | Olin Stephens, Ted Hood, Bill Tripp Jr., Carl Alberg, W.I.B. Crealock, Jim Taylor, Andre Hoek, Ted Fontaine, Bob Stephens, Paul Waring, Joel White | Full name and aliases (W.I.B. = William I. B.; "Bill"); born/died; birthplace; nationality; training (school, apprenticeship); also a sailor/racer/author/sailmaker?; Hall of Fame and awards; famous boats |
| **Firm (design house)** | Sparkman & Stephens; Ted Hood Design Group; Fontaine Design Group; Jim Taylor Yacht Designs; Hoek Design Naval Architects; Stephens Waring Yacht Design; Tripp & Campbell | Legal/trading names over time; founded/closed; locations over time; **status** (active / defunct / absorbed / renamed); successor firm; principals; design-number scheme; plans-sales policy |
| **Design** | S&S design #…, Bermuda 40-1/2/3, Triton, LH 58/60, Truly Classic 56 | Design number; firm; credited people (role); year; type; derived from (parent design); builders licensed |
| **Archive / plans holder** | Mystic Seaport (S&S), Peabody Essex Museum (Alberg), MIT Hart Nautical (Herreshoff) | Institution; collection ID; coverage (designs, years); access (on-site, by request, online index); catalog status; contact |
| **Award / recognition** | Sailing Hall of Fame (Alberg), Cruising World "40 best" (Columbia 50 #17), America's Cup | Body, year, citation |

## 3. Relationships (graph edges, each dated and sourced)
| Edge | From → to | Example |
|---|---|---|
| `worked_at` (role, from, to) | Person → Firm | Tripp → Philip Rhodes (pre-WWII); Tripp → S&S (post-war); Taylor → Ted Hood Yacht Design 1974–78 |
| `apprenticed_under` | Person → Person | Fontaine → Hood; Crealock → (ship-design office, Glasgow) |
| `principal_of` / `founded` | Person → Firm | Taylor founded JTYD Nov 1978; Hoek founded Hoek Design 1986 |
| `partner_of` (from, to) | Person ↔ Person | Tripp ↔ Bill Campbell (Tripp & Campbell, 1952 → dissolved); Stephens ↔ Waring ↔ Steve White |
| `successor_of` / `acquired` / `renamed_to` | Firm → Firm | Ted Hood Design Group → (Hinckley, 1999) → Fontaine Design Group (2001); Brooklin Boat Yard Design Associates → Stephens, Waring & White → Stephens Waring |
| `designed` (role: lead / co / team / interior) | Person or Firm → Design | Jim Taylor + Sabre Design Team → Sabre 362/402/452 |
| `derived_from` | Design → Design | Bermuda 40 ← Block Island 40; LH 59 ← LH 58/60 |
| `built_by` (licence, years) | Design → Builder | Triton → Pearson; Alberg designs → Cape Dory |
| `archived_at` (collection, coverage) | Firm or Person → Archive | S&S → Mystic Seaport SP-Coll-041; Alberg → Peabody Essex Museum |
| `family_of` | Person ↔ Person | Bill Tripp Jr. → son Bill Tripp III (designer); Ted Hood → son Chris Hood (builder, CW Hood Yachts) |
| `alumni_cluster` | Person → Place/Org | "Hood alumni in Marblehead": Taylor, Dieter Empacher (designers); Robbie Doyle, Jud Smith… (sailmakers) |

## 4. First-pass facts (sources at bottom; to verify before publishing)
| Designer / firm | Lineage and facts | Status | Plans / archive |
|---|---|---|---|
| **Sparkman & Stephens** | Formed Oct 28, 1929 with five partners; Olin and Rod Stephens [WIKI-SS]. Design #1 dated 1929 [MYS-SS]. Alumni include Bill Tripp [WIKI-TRIPP]; NALA (Seguin 52) is an S&S design | Active (firm continues under later owners) | **Mystic Seaport, Collections Research Center, SP-Coll-041**: plans from design #1 (1929) onward, chronological; online finding aid "in progress", no design-number index online [MYS-SS]. Also S&S work inside other Mystic collections (Schock, Deveau) |
| **Ted Hood** (person) / **Ted Hood Design Group** / Little Harbor | Sailmaker, designer, builder; Little Harbor 1959 → Hinckley 1999 (design group included) [WIKI-HY], [SCUTT-HOOD]. **Alumni:** Jim Taylor (1974–78), Dieter Empacher, Ted Fontaine; production head Bruce Livingston (Taiwan/Singapore/US) [SCUTT-HOOD], [SOUND] | Design group continued as Fontaine Design Group | **Not found.** Leads: Fontaine Design Group (bought the Hood Design Group assets in 2001, so likely holds drawings); Hinckley; Herreshoff Marine Museum |
| **Ted Fontaine** / **Fontaine Design Group** | Apprenticed to Hood; **chief designer of Ted Hood Design Group 1985**; 20+ years with Hood; lead designer on American Promise and Savannah; **bought the Hood Design Group assets 2001** → Fontaine Design Group, Portsmouth RI; Friendship Yacht Co. (Friendship 36/40/53, Surfari) [ITBOAT-F], [CW-F] | Active | Probably holds **Hood design archive** (to confirm) |
| **Bill Tripp Jr.** (1920–1971) | Worked for **Philip Rhodes** pre-WWII, then **S&S** post-war; **Tripp & Campbell** (1952, 10 Rockefeller Plaza) → dissolved → own office, Port Washington NY. Pioneer of fiberglass. Designs: Block Island 40, **Bermuda 40**, **Columbia 50**, many Columbia/Coronado. Killed by a drunk driver, 1971. Son Bill Tripp III also a designer [WIKI-TRIPP] | Defunct (died 1971) | Unknown; ask Tripp Design (Bill Tripp III), Mystic, Hinckley |
| **Jim Taylor** / **Jim Taylor Yacht Designs** | Born 1949; **Ted Hood Yacht Design 1974–78** (COURAGEOUS upgrade, 1977 America's Cup); founded JTYD Nov 1978, Tuckers Wharf, Marblehead; ~140 designs; 20-year Sabre collaboration (362, 402, 426, 452 with the Sabre Design Team) [JTYD], [SBD-TAYLOR] | Active | Firm holds its own plans |
| **Carl Alberg** (1901–1986) | Born Gothenburg, Sweden; worked for **John Alden**; US Coast Guard career; Triton (1958/59; 675 built) launched **Pearson**; Alberg 30/35/37, Bristol 27, Ensign, Pearson Ariel, **Cape Dory** designs; Sailing Hall of Fame [WIKI-ALBERG], [NSHOF] | Defunct (died 1986) | **Peabody Essex Museum, Salem MA**, owns his yacht plans and drawings [WIKI-ALBERG], [GOB-ALBERG] |
| **W.I.B. (Bill) Crealock** (1920–2009) | British-born; evening yacht-design classes in Glasgow while apprenticing in a ship-design office; Southern California from 1959; Westsail 42, Crealock 34/37, **Pacific Seacraft** 31/36, Dana 24; author (*Vagabonding Under Sail*, *Cloud of Islands*) [WIKI-CREALOCK], [WESTSAIL] | Defunct (died 2009) | **Not found.** Leads: Pacific Seacraft (builder holds tooling/plans), Westsail owners' association |
| **Andre Hoek** / **Hoek Design Naval Architects** | Marine engineer 1980; a year at **C&C** (Canada); shipping-company job; classic Dutch boats (Lemsteraak) on the side; founded Hoek Design **1986** (Amsterdam attic) → Edam 1988; Ruurt Meulemans partner from 1999 (source misspells the name). Truly Classic / Classic / Semi Classic ranges; yards Claasen, Holland Jachtbouw, Vitters, Royal Huisman, Dutch Built Yachts [YW-HOEK], [YNL-HOEK], [ITBOAT-HOEK] | Active | Firm holds its plans |
| **Stephens Waring Yacht Design** (Bob Stephens, Paul Waring) | Lineage: **Brooklin Boat Yard Design Associates** (founded 1960 by **Joel White**) → **Stephens, Waring & White** (with Steve White) → White leaves for Brooklin Boat Yard → **Stephens Waring**, moved Brooklin → Belfast ME. Spirit of Tradition; ANNA [USH-SW], [TOT-SW] | Active | Firm holds its plans; Joel White designs (WoodenBoat archives?) |

### Bernard's claim: "Waring has connections to S&S"
- **Not found in sources so far.** Searches show Paul Waring (grew up sailing in Oregon) and Bob Stephens at Stephens Waring. Bob Stephens appears **unrelated** to Olin and Rod Stephens of S&S (shared surname only).
- Status: **open claim, curator to supply the source.**
- This is a good live example for the claims model: an expert's claim with no source yet → `claim.asserted_by = curator`, confidence `single_source` / `curator_observed`, open question attached.

## 5. Data feeds and archives (candidate sources)
| Source | Type | Covers | Access | Priority |
|---|---|---|---|---|
| **Mystic Seaport Ships Plans** (SP-Coll-041 S&S + other collections) | Archive | S&S designs from #1 (1929); Rhodes, Alden and others in other collections | ArchivesSpace finding aids online; plans on request | High (S&S, NALA lineage) |
| **Peabody Essex Museum** | Archive | Carl Alberg plans and drawings | By request | Medium |
| **MIT Hart Nautical / Haffenreffer-Herreshoff** | Archive | Herreshoff Mfg designs | Online + request | Later (traditional wood track) |
| **Council of American Maritime Museums, Ship Plans Directory** | Index | Which museum holds which designer's plans | Online | **High**: the map of archives |
| **Designer firm sites** (S&S, Fontaine, JTYD, Hoek, Stephens Waring, Tripp Design) | Primary | Design lists, numbers, bios | Public pages (polite fetch) | High |
| **Sailing Hall of Fame** (thesailingmuseum.org / nshof.org) | Recognition | Inductee bios | Public | Medium |
| **Wikipedia + Wikidata** | Secondary, structured | Bios, design lists, dates | API | Medium (cross-check only) |
| **sailboatdata.com / Good Old Boat sail data** | Secondary | Design ↔ designer ↔ builder, specs | Public | Medium (low trust, proxies) |
| **Owners' associations** (Alberg 30, Westsail, Concordia, Pacific Seacraft…) | Community | Hull lists, designer history | Public / members | Medium |
| **Obituaries and trade press** (Scuttlebutt "Eight Bells", Soundings, Yachting, Sail) | Secondary | Careers, alumni, dates | Public | Medium |
| **Lloyd's Register of Yachts** (decision 24) | Registry | "Designer(s)" column per yacht, per year | archive.org | **High**: designer per hull at scale |

## 6. Schema additions (to fold into the event/claims design)
- `party` gains: `kind` (person / firm), aliases, born/died or founded/closed, `status` (active / defunct / absorbed / renamed), nationality/country.
- New **`party_relationship`** (from_party, to_party, type, role, valid_from, valid_to, source_id). This is bitemporal like every other claim, and is mirrored into the **AGE graph** for lineage queries.
- **`design_credit`** (design_id, party_id, role: lead / co / team / interior / engineering, source_id), replacing a single `designer_id`.
- **`archive_holding`** (party_id or design_id, institution, collection_id, coverage, access, catalog_status, source_id).
- Example graph query: *"every hull designed by someone who worked at Ted Hood Design Group"* → Taylor's Sabres, Fontaine's Friendships, Hood's own LHs.

## 7. Open questions
1. Source for the Waring–S&S connection (Bernard).
2. Where Hood's and Tripp's drawings ended up (Fontaine Design Group? Hinckley? Mystic?).
3. Crealock plans: Pacific Seacraft, or a museum?
4. Next designers to add: Philip Rhodes, John Alden, Chuck Paine, Dieter Empacher, Joel White, Bill Tripp III, Olivier van Meer, German Frers, C&C.

## Sources
- [WIKI-SS] Wikipedia, Sparkman & Stephens: https://en.wikipedia.org/wiki/Sparkman_%26_Stephens
- [MYS-SS] Mystic Seaport, Sparkman & Stephens Collection (SP-Coll-041): https://archivesspace.mysticseaport.org/repositories/3/resources/354 ; Ships Plans Collections: https://research.mysticseaport.org/ships-plans-collections/
- [CAMM] Council of American Maritime Museums, Ship Plans Directory: https://councilofamericanmaritimemuseums.org/?p=16445
- [WIKI-TRIPP] Wikipedia, William Tripp Jr.: https://en.wikipedia.org/wiki/William_Tripp_Jr.
- [WIKI-HY] Wikipedia, Hinckley Yachts: https://en.wikipedia.org/wiki/Hinckley_Yachts
- [SCUTT-HOOD] Sailing Scuttlebutt, "Carrying on the Hood family legacy": https://www.sailingscuttlebutt.com/2014/04/22/carrying-hood-family-legacy/
- [SOUND] Soundings (Hood obituary, Bruce Livingston): https://soundingsonline.com/?p=20766
- [ITBOAT-F] itboat, Fontaine Design Group: https://itboat.com/companies/1129-ted-fontaine
- [CW-F] Cruising World, Friendship 36 (Ted Fontaine): https://www.cruisingworld.com/sailboats/friendship-36-new-sailboat-ted-fontaine/
- [JTYD] Jim Taylor Yacht Designs (Sabre page and bio): https://tayloryachtdesigns.com/designs/sabre-yachts/
- [SBD-TAYLOR] sailboatdata, Jim Taylor: https://sailboatdata.com/designer/taylor-jim
- [WIKI-ALBERG] Wikipedia, Carl Alberg: https://en.wikipedia.org/wiki/Carl_Alberg
- [NSHOF] Sailing Hall of Fame, Carl A. Alberg: https://thesailingmuseum.org/inductee/carl-a-alberg/
- [GOB-ALBERG] Good Old Boat, Carl Alberg: https://goodoldboat.com/carl-alberg/
- [WIKI-CREALOCK] Wikipedia, W. I. B. Crealock: https://en.wikipedia.org/wiki/W._I._B._Crealock
- [WESTSAIL] Westsail.org, W.I.B. Crealock 1920–2009: https://westsail.org/billcrealock
- [YW-HOEK] Yachting World, Andre Hoek interview: https://www.yachtingworld.com/?p=164312
- [YNL-HOEK] yachtsnl.com, Naval Architect profile: https://yachtsnl.com/node/4886
- [ITBOAT-HOEK] itboat, Hoek Design: https://itboat.com/en/designers/471-hoek-design-naval-architects-b-v?tab-sort=year
- [USH-SW] US Harbors, Stephens Waring Yacht Design: https://www.usharbors.com/business/stephens-waring-yacht-design/
- [TOT-SW] Trade Only Today, "Designers team up for new firm": https://tradeonlytoday.com/industry-news/designers-team-up-for-new-firm/
