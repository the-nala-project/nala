# Event storming, pass 1 (draft for Bernard to correct)

Nov 25, 2026. Purpose: model the domain as **things that happen** (events) before tables. Tables become read views of these events later (see the modeling discussion: event log + bitemporal claims + medallion pipeline + graph + vectors, all in PostgreSQL).

Every event below is drawn from something we actually found on ANNA, NALA or LAMLASH (examples in brackets).

How to read it:
- **Event** (past tense): something that happened to a boat or in the market.
- **Actor**: who causes it or reports it.
- **Data**: what the event carries.
- **Hot spot**: a question or conflict to resolve.

---

## Area 1: Design and build (the boat's birth)
| Event | Actor | Data | Example |
|---|---|---|---|
| Design commissioned | Owner, designer | designer, brief, date | ANNA: owner approached Stephens Waring, summer 2015 |
| Design drawn / revised | Designer | design no., drawings, specs (designed basis) | S&S Seguin 52; Hood LH 58/60 lines |
| Design derived from another | Designer / builder | parent design, changes | LAMLASH: LH 58 + 1 ft aft deck |
| Builder selected | Owner, designer | yard, reason | ANNA: 5 Maine yards toured, Lyman-Morse chosen |
| Mock-up built | Builder | full-scale / partial | ANNA: full-scale mock-up, Mar 2016 |
| Hull laid up / planked | Builder or subcontract yard | method, laminate layers, yard, country | ANNA cold-molded layers; LAMLASH hull in Taiwan |
| Hull rolled / deck joined | Builder | date | ANNA video part 3 |
| Interior modules installed | Builder | CNC, modules | ANNA |
| Rig stepped | Builder, spar maker | mast/rigging material, maker | NALA carbon mast (Composite Solutions) |
| Launched | Builder | date, place | ANNA: Apr 2, 2018, Thomaston |
| Commissioned / delivered | Builder | date, delivered to | ANNA → Newport RI |

**Hot spots:**
- Launch-date conflicts (ANNA 2017 vs 2018) → "Launched" needs the claims model.
- Where is the line between brand and actual hull builder? (LAMLASH)

## Area 2: Identity
| Event | Actor | Data | Example |
|---|---|---|---|
| Named / renamed | Owner | name, from date | All three: no previous names found yet |
| Identifier assigned | Builder, USCG, class | HIN, USCG doc, sail no., MMSI | Unknown for all three: open questions |
| Flag / registry changed | Owner | flag state, duty status | LAMLASH: "not for sale to US residents in US waters" |

## Area 3: Ownership (loosely obfuscated)
| Event | Actor | Data | Example |
|---|---|---|---|
| Ownership transferred | Seller, buyer, broker | owner type, region, date, **no names** | NALA: private owner → maritime academy |
| Donated | Owner, institution | recipient type, date | NALA donated to Maine Maritime Academy |
| Home port changed | Owner | region/port | ANNA: Newport RI, winters at Lyman-Morse |

**Hot spot:** which ownership facts members may see (public / members / never), per MEMBER_FLOWS privacy rules.

## Area 4: Life afloat
| Event | Actor | Data | Example |
|---|---|---|---|
| Season sailed / passage made | Owner, captain | region, route | ANNA: RI, Maine, Nova Scotia |
| Raced | Race committee | regatta, class, result, rating used | ANNA: Spirit of Tradition wins |
| Rated | PHRF / ORC etc. | rule, value, fleet, date | None found yet for the three |
| Award won | Press, organizers | award, year | ANNA: design awards |
| Captain / crew changed | Owner | role | ANNA: captain Jim Murphy (2019–20) |

## Area 5: Condition, maintenance, refit, incidents
| Event | Actor | Data | Example |
|---|---|---|---|
| Maintenance performed | Owner, yard | job, yard, date, cost band (private) | NALA: bottom paint, varnish, zincs 2022 |
| Equipment installed / replaced | Owner, yard | category, make/model, date | NALA: Axiom plotter, watermaker, A/C |
| Refit completed | Yard, naval architect | scope, yard, dates, cost range | NALA: 2016–2022 refit list |
| Sails replaced | Sailmaker | sails, maker, date | NALA: North Norlam main + 125% genoa 2017 |
| Surveyed | Surveyor | date, type, findings (restricted) | NALA: survey Dec 2024 |
| Engine hours recorded | Broker, owner | hours, as-of date | LAMLASH 3,560 hrs; NALA 2,402 hrs |
| Incident occurred | Owner, insurer, press | type, severity, outcome | None found yet |
| Stored / hauled | Yard | yard, season, indoor/outdoor | NALA: indoor at Hinckley, Southwest Harbor |

**Hot spot:** owner cost data stays private and is shown only as aggregates (≥5 observations), per RESTORATION_COST_MODEL.

## Area 6: Market
| Event | Actor | Data | Example |
|---|---|---|---|
| Listed for sale | Broker | broker, location, ask, terms, restriction | LAMLASH $795K Portsmouth; $875K Stonington |
| Price changed | Broker | new ask, date | NALA: $795K → $695K → $625K |
| Sale terms set | Seller | lease-to-own, auction, standard | NALA: lease-to-own |
| Listing syndicated | Broker network | other sites, listing ID | LAMLASH: YATCO 272424 on 6+ sites |
| Listing withdrawn | Broker | date | LAMLASH: "not for sale" now |
| Sold | Broker | date, (price if public) | None confirmed yet |

**Hot spot:** syndicated listings repeat the same listing on many sites, so entity resolution has to merge them into one listing.

## Area 7: Knowledge (how we learn about the boat): the provenance layer
| Event | Actor | Data | Example |
|---|---|---|---|
| Source captured | Pipeline (bronze) | URL, publisher, date, raw content, hash | Every source in the three hull files |
| Claim extracted | LLM extractor (silver) | field, value, source, confidence | "Launched 2017" from Stephens Waring |
| Claims conflicted | System | field, values, sources | ANNA launch year; NALA 110 vs 125 hp |
| Claim accepted / rejected | Curator (Bernard) | decision, reason | Kevlar/carbon hull removed for ANNA |
| Proxy applied | Curator | class-level value used | LAMLASH LWL from the LH 58 |
| Press published | Publisher | outlet, date, author, type, hulls mentioned | ANNA: WoodenBoat, Yachting World, Mainebiz |
| Media added | Curator, owner | type, rights, links | ANNA: 6-part build video, Langley book |

## Area 8: Curation (admission)
| Event | Actor | Data | Example |
|---|---|---|---|
| Model proposed | Bernard / member | design, reason | Cal 39, Sabre models |
| Model scored | Curator | tier, points met, evidence | Columbia 50: P1, P2, P3 |
| Model admitted / rejected | Bernard | decision, date | Columbia 50 admitted |
| Brand banned | Bernard | brand | Hunter, Catalina, Beneteau, Jeanneau, Bavaria |
| Hull admitted | Curator | hull, tier, checks (35 ft, $200K all-in, build country) | ANNA, NALA, LAMLASH |

## Area 9: Members (later)
Member joined · Boat registered by owner · Watch added · Alert sent · Digest sent · Cost entry shared anonymously · Buyer profile updated

---

## What the events tell us about the design
1. **Time matters on every event:** both when it happened and when we learned it, which is the bitemporal model.
2. **Area 7 (Knowledge) is the heart of the product.** Every other event arrives *through* a source → claim → curator decision.
3. **Areas 1, 2 and 3 suit a graph:** designer → design → derived design → hull → builder/yard → owner type.
4. **Areas 5 and 6 drive trends:** price over time, refit spend against resale, days on market.

## Questions for Bernard (correct me)
1. What events are missing? For example: haul-out inspections, insurance claims, charter history, keel or rudder replacements, re-rigs, repowers.
2. Which events matter most to buyers, and which to owners?
3. Should "Restoration started / finished" be its own event, separate from refit?
4. How much of Area 3 (ownership) should members see?
5. Anything about classic racing (CCA history, Bermuda Race, Newport–Bermuda) we should treat specially?
