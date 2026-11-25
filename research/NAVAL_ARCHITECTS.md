# Naval architects and design houses: entities, relationships, feeds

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

## 4b. Pass 2: added naval architects (Nov 25, 2026)
| Architect / firm | Lineage and facts | Status | Plans / archive |
|---|---|---|---|
| **Philip L. Rhodes** (1895–1974) | MIT 1918 (naval architecture); joined **Cox & Stevens** 1934, head naval architect 1935; firm renamed **Philip L. Rhodes** mid-1940s (1946/47, sources differ); closed 1974 at his death. Dinghies to large yachts, commercial and military vessels. **Bill Tripp worked for him** [MYS-RHODES], [WIKI-RHODES] | Defunct (1974) | **Mystic Seaport SP-Coll-080**: 369 tubes of plans + 26 manila designs (1916–1970), bequeathed by Rhodes; plus **MSS-Coll-312** records. Book: Henderson, *Philip L. Rhodes and His Yacht Designs* (1981) |
| **John G. Alden** (1884–1962) | Apprenticed with **B. B. Crowninshield** (1902; one source adds Starling Burgess); own Boston office **1909**; *Malabar* series made his name (1923–32); retired 1955; Sailing Hall of Fame 2013. **Carl Alberg worked for him.** Office continued to 2008 under **Niels Helleberg**, closed Jan 2014 [WIKI-ALDEN], [MIT-ALDEN], [ALDEN-DES] | Defunct (office closed 2014) | **MIT Museum, Hart Nautical Collection**, "John G. Alden Collection" 1909–2008: 45 linear ft + 13 drawers + 36 cu ft of plans; nearly complete design records; **1000+ numbered designs, index online** (aldendesigns.com); by appointment |
| **C. W. (Chuck) Paine** | First job **1971 with Dick Carter** (Nahant MA); **Morris Yachts** built his designs from 1974 (14+ designs, e.g. Apogee 51); also Lyman-Morse, Cabo Rico, **Able Marine** (Able 42, 1989), York, French & Webb; Paine Yacht Design to 2008, 1000+ yachts launched; retired. **Senior designer Mark Fitzgerald took over most design assets and rights** (Camden ME); book *My Yacht Designs and the Lessons They Taught Me* (2010) [CW-PAINE], [PAINE], [ON-PAINE] | Retired; successor Mark Fitzgerald | **Fitzgerald holds the Paine design archive and build rights** |
| **Dieter Empacher** | From Germany 1963; **Ted Hood design team 1964–1982 (18 yrs)**; own firm Dieter Empacher Inc., Marblehead, 1982. Designs for AMF, **Bristol**, Gulfstar, Hatteras, **Tartan**, **Hinckley**, Concordia, Dions, Cooper (Maine → BC) [USH-EMP], [SBD-EMP] | Active firm (status to confirm) | Own firm |
| **Joel White** (1930–1997) | Son of **E. B. White**; MIT 1953; founded **Brooklin Boat Yard 1960** (old herring plant); 25+ custom designs in 16 yrs; **WoodenBoat design review editor**; last design W-76 (1996–97). Son **Steve White** took over the yard (now employee-owned). Design office lineage → Stephens, Waring & White → **Stephens Waring** [WIKI-JWHITE], [BBY], [OCH-JW] | Defunct (1997); yard continues | Brooklin Boat Yard; biography *Joel White: Boatbuilder / Designer / Sailor* (2002, with drawings) |
| **Bill Tripp III** / **Tripp Design Naval Architects** | Son of Bill Tripp Jr.; U. of Michigan naval architecture; worked for **Doug Peterson**, became his chief designer; own firm 1981 or 1984 (sources differ), Norwalk CT + Amsterdam. Superyachts and performance sail: *Mystère* (Vitters), *Black Pearl* (Baltic); worked with Nautor's Swan, Derecktor, A&R [ITBOAT-TRIPP3], [GOB-TRIPP3] | Active | Firm holds its plans (and possibly his father's?) |
| **Olivier van Meer** / **Olivier van Meer Design B.V.** | Wijdenes NL; NBJA member, AMRINA; **Puffin** brand (registered trademark) since 1994, models 42/50/58 (2021); built under licence by **VMG Yachtbuilders**, Enkhuizen; **Goodvaer** line (steel) also his [OVM], [YACHT-PUFFIN] | Active | Firm |
| **Germán Frers** / **Frers Naval Architecture** | Born 1941, Argentina; father's Buenos Aires office; **Sparkman & Stephens 1965–68** (lead designer within 3 years); took over the family firm 1970; son Germán "Mani" Frers joined 1992. **Hallberg-Rassy from 1988, Nautor's Swan from 1989** (Swan 48, 55…); *Hyperion*, *Kialoa V*; 600 to 1,300 designs (sources vary) [WIKI-FRERS], [BI-FRERS] | Active | Firm |
| **C&C** (Cuthbertson & Cassian) | **George Cuthbertson** (mechanical engineer) + **George Cassian** (aircraft designer, laid off by the Avro Arrow cancellation 1959) formed **Cuthbertson & Cassian Ltd. 1961** (from Cuthbertson's Canadian Northern Co., 1952–60); *Red Jacket* (1965); merged **Sept 1969** with Belleville Marine, **Hinterhoeller** and **Bruckmann** to form **C&C Yachts**, which gave rise to **C&C Design**. **Andre Hoek spent a year there.** Ontario (Port Credit; plant at Niagara-on-the-Lake) [WIKI-CC], [GOB-CC], [CC27] | Brand revived several times; original design team long gone | Unknown (owners' associations) |

### Lineage highlights (the network is the point)
- **S&S is a hub:** Bill Tripp Jr. and **Germán Frers** both passed through it.
- **Rhodes → Tripp:** Tripp worked for Rhodes before S&S.
- **Alden → Alberg:** Alberg worked for Alden.
- **Hood's shop:** **Empacher (1964–82)**, Taylor (1974–78) and Fontaine (to 2001, then bought the group).
- **Dick Carter → Chuck Paine → Mark Fitzgerald** (successor holding the Paine archive).
- **Doug Peterson → Bill Tripp III**, son of Bill Tripp Jr. (the `family_of` and `worked_at` chains cross).
- **C&C → Andre Hoek** (one year).
- **Joel White → Brooklin Boat Yard design office → Stephens, Waring & White → Stephens Waring** (ANNA's designers).
- **Builders shared across architects:** Tartan (Empacher; Bernard's "Maine boost" builder), Bristol (Empacher; Tier 3 candidate), Hinckley (Tripp Jr., Empacher), Swan (Frers, Tripp III), Morris (Paine), Lyman-Morse (Paine, Stephens Waring, S&S/NALA).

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
| **Mystic Seaport SP-Coll-080 + MSS-Coll-312** | Archive | Philip Rhodes plans 1916–1970 (bequeathed) | Finding aid online; on request | High |
| **MIT Museum Hart Nautical: John G. Alden Collection** | Archive | 1000+ Alden designs, 1909–2008; **online index at aldendesigns.com** | By appointment | High (index is a ready-made design list) |
| **Mark Fitzgerald (Camden ME)** | Successor firm | Chuck Paine archive and build rights | Ask | Medium |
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
4. Added in pass 2 (Nov 25). Next candidates: Dick Carter, Doug Peterson, Mark Fitzgerald, Bob Perry, Ron Holland, Bruce King, Starling Burgess, B. B. Crowninshield, Nathanael and L. Francis Herreshoff, Olin and Rod Stephens as individuals.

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
- [MYS-RHODES] Mystic Seaport, Biography of Philip L. Rhodes: https://research.mysticseaport.org/?p=1758 ; SP-Coll-080: https://archivesspace.mysticseaport.org/repositories/3/resources/127
- [WIKI-RHODES] Wikipedia, Philip Rhodes: https://en.wikipedia.org/wiki/Philip_Rhodes
- [WIKI-ALDEN] Wikipedia, John Alden (naval architect): https://en.wikipedia.org/wiki/John_Alden_(naval_architect)
- [MIT-ALDEN] MIT Museum, John G. Alden Collection: https://mitmuseum.mit.edu/collections/collection/john-g-alden-collection
- [ALDEN-DES] Alden Designs, About John G. Alden: https://aldendesigns.com/aboutus.html
- [CW-PAINE] Cruising World, "Chuck Paine, His Stories and Designs": https://www.cruisingworld.com/chuck-paine-his-stories-and-designs
- [PAINE] Chuck Paine Yacht Design, About: https://www.chuckpaine.com/about/
- [ON-PAINE] Ocean Navigator (Paine retires; Fitzgerald takes over): https://oceannavigator.com/?p=45862
- [USH-EMP] US Harbors, Dieter Empacher Designs: https://usharbors.com/business/dieter-empacher-designs
- [SBD-EMP] sailboatdata, Dieter Empacher: https://sailboatdata.com/designer/empacher-dieter
- [WIKI-JWHITE] Wikipedia, Joel White: https://en.wikipedia.org/wiki/Joel_White
- [BBY] Brooklin Boat Yard, Our Story: https://www.brooklinboatyard.com/our-story-brooklin-boat-yard
- [OCH-JW] Off Center Harbor, "The Influence of Joel White": https://www.offcenterharbor.com/2012/03/06/the-influence-of-joel-white-by-doug-hylan
- [ITBOAT-TRIPP3] itboat, Tripp Design Naval Architects: https://itboat.com/companies/468-tripp-design-naval-architects
- [GOB-TRIPP3] Good Old Boat, William H. Tripp III: https://goodoldboat.com/saildata/designer/686/
- [OVM] Olivier van Meer Design: https://oliviervanmeer.com
- [YACHT-PUFFIN] YACHT (yacht.de), Puffin 42 review: https://www.yacht.de/en/yachts/cruising-yachts/puffin-42-unrivalled-for-individualists-with-vision/
- [WIKI-FRERS] Wikipedia, Germán Frers: https://en.wikipedia.org/wiki/Germ%C3%A1n_Frers
- [BI-FRERS] Boat International, yacht designer Germán Frers: https://www.boatinternational.com/yachts/yacht-design/yacht-designer-german-frers--685
- [WIKI-CC] Wikipedia, C&C Yachts: https://en.wikipedia.org/wiki/C%26C_Yachts
- [GOB-CC] Good Old Boat, The history of C&C Yachts: https://goodoldboat.com/the-history-of-cc-yachts/
- [CC27] C&C 27 Association, History of C&C Yachts: https://www.cc27association.com/history.html
