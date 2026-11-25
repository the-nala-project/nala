# ANNA vs NALA vs LAMLASH: the range of boats The Nala Project covers

Nov 25, 2026. Built from research/hulls/anna.md, nala.md and lamlash.md (sources are in each file).
Why these three: Bernard says together they represent the range of boats the project focuses on. Each one stresses the data model in a different way.

## At a glance
| | ANNA | NALA | LAMLASH |
|---|---|---|---|
| Archetype | **One-off custom** "Spirit of Tradition" | **Semi-custom series** performance cruiser | **Customized production model**, bluewater centerboarder |
| Designer | Stephens Waring (+ Martha Coolidge interior) | Sparkman & Stephens | Ted Hood |
| Brand / builder | Lyman-Morse, Thomaston ME | Lyman-Morse, Thomaston ME | Little Harbor Yachts (RI) |
| Hull actually built in | USA (Maine) | USA (Maine) | **Taiwan** (Lien Hwa or similar; unconfirmed) |
| Year | 2018 (launched Apr 2) | 2004 | 1990 |
| Age in 2026 | 8 | 22 | 36 (vintage) |
| LOA | 65'6" | 52' | 59' |
| LWL | 47'10" | unknown | ~47'9" (class proxy) |
| Beam | 16'10" | 14'7" | 16'2" |
| Draft | 7'6" fixed | 7'8" fixed | **4'6" / 11'6"** centerboard |
| Displacement | 57,000 lb | 40,475 lb | 70,500 lb |
| Hull | Wood cold-molded, aramid-fiber infused (vacuum-bagged; aramid seen in build video) | SCRIMP vacuum-infused vinylester FRP, CNC-milled mold | Solid fiberglass |
| Rig | Sloop; carbon shrouds; furling boom; self-tacking jib | Sloop; carbon triple-spreader mast; rod rigging; in-boom furling | Masthead sloop, **shortened for 75' bridges** |
| Engine | Steyr 160/164 hp | Yanmar 110/125 hp | Perkins 135 hp |
| Staterooms | 3 (sleeps 6) + crew | 2 + pilot berths | 3, each with its own head |
| D/L | 233 | n/a | 289 |
| CSF | 1.75 | 1.70 | 1.57 |
| Comfort ratio | 38.3 | n/a | 51.9 |
| Market status (Nov 2026) | Never listed | Listed via a maritime academy, lease-to-own; ask $795K → $625K | Listed $795K–$875K; now "not for sale" |
| Media | 6-part build video, coffee-table book, WoodenBoat and Yachting World features | Broker photos | Broker photos and video |
| Data quality | **High**: builder, designer and press all agree, with minor conflicts | **Medium**: one broker listing | **Low**: syndicated listings that conflict; class proxies needed |

## What all three share (the common core)
1. Identity: name, designer, builder/brand, year, rig, build country.
2. Principal dimensions: LOA, beam, draft, displacement (LWL and sail area are often missing).
3. Construction: hull material and method; deck; spars.
4. Propulsion and tanks: engine make, model, hp, hours-at-date; fuel, water, holding.
5. Accommodation: staterooms, heads, berths.
6. Derived ratios computed from specs, which need LWL and SA to be complete.
7. Market history: listings, brokers, asks, status.
8. Sources: every fact came from 2–6 sources, and **every hull had at least one conflicting fact.**
9. All clear the all-in $200K floor and the no-PRC rule.

## What distinguishes them (these drive the schema)
| # | Distinction | Example | What the schema needs |
|---|---|---|---|
| D1 | **Build type**: one-off vs semi-custom series vs production model | ANNA / NALA (Seguin series) / LAMLASH (LH 58/60 family) | `build_type` enum on hull; design_class optional |
| D2 | **Customization against the base design** | LAMLASH: +1 ft aft deck, shortened mast | `hull_deviation` rows (field, base value, hull value, reason) |
| D3 | **Brand ≠ the yard that built the hull** | Little Harbor brand, Taiwan hull yard | `hull_party` with roles (brand, hull_builder, finisher, designer, interior_designer, project_manager) |
| D4 | **Construction varies completely** | Wood layers / infused FRP / solid FRP | `laminate_layer` table (order, material, thickness, orientation) plus a `construction_method` tag list (cold_molded, infused, cnc_mold, cnc_modules) |
| D5 | **Keel type changes draft** | Fixed keel vs centerboard | `draft_min` / `draft_max` and `keel_type` (fin, full, keel_cb, pure_cb) |
| D6 | **Rig detail matters to buyers** | Carbon mast/shrouds, furling boom, self-tacker, air draft | `rig` table: spar maker, mast/rigging material, furling type, air draft, headsail type |
| D7 | **Hidden systems are selling points** | Hydraulic anchor, boarding platform, lithium, A/C | `equipment` rows (category, make/model, installed_on) |
| D8 | **Facts conflict, and both values must be kept** | Launch 2017 vs 2018; 160 vs 164 hp; 110 vs 125 hp; LOA 59' vs 58'10" | **Claims model**: each fact is a claim with source, confidence and a resolved flag; current value = best claim |
| D9 | **Proxies are not facts** | LAMLASH LWL and ballast from the LH 58/60 | `spec.basis` adds `class_proxy`; the UI must label it |
| D10 | **Unusual sale terms** | NALA lease-to-own from an institution; LAMLASH "not to US residents in US waters" | `listing.sale_terms`, `listing.restriction`, and `hull.flag_state` / `duty_status` |
| D11 | **Owner type without owner identity** | Maritime academy vs private owner | `ownership_period(owner_type, from, to)`, no names |
| D12 | **Rich vs thin media** | ANNA's book and videos vs broker photos | media tables already planned; add `media_asset.kind = book` |
| D13 | **Racing record** | ANNA's Spirit of Tradition wins | `event` type = race, with a `result` |
| D14 | **Hours and condition are point-in-time** | Engine hours "as of listing" | `observation(hull, field, value, observed_on, source)` |
| D15 | **Data-quality score per hull** | High / medium / low | Computed `completeness` + `conflict_count` per hull |

## Buyer view (why someone would pick each)
- **ANNA:** newest, most beautiful, push-button easy, classic looks with modern tech. A daysailer and occasional passagemaker, with the most media. Never for sale, so she belongs on a watchlist.
- **NALA:** S&S pedigree, Maine-built, a lighter and quicker coastal and offshore cruiser. Well maintained and documented in refits (2016–2022). The most attainable at about $625K.
- **LAMLASH:** the most comfortable at sea (comfort ratio 52, CSF 1.57), with ICW/Bahamas shoal draft and bridge clearance and huge tankage. Downsides: built in Taiwan, 36 years old, and possible flag/duty complications.
