# Database: The Nala Project data model (v1, Nov 25, 2026)

PostgreSQL 16 (Azure Flexible Server, `nala` database). Decision 25 implemented: **append-only, bitemporal write model; ER-style read model**.
**Status: APPLIED to dev on Nov 25, 2026 (migrations 1-8; 9 on Nov 26)** (Bernard's go), with `sqlx migrate run` via `db/apply_dev.sh`. History is in `_sqlx_migrations` (4 rows, all successful).
- **Verified:**
  - Schemas bronze (1 table), core (5 tables), ref (4 tables), gold (8 views).
  - Seed data: 76 attributes, 18 site policies, 5 banned brands, 6 origin regions.
  - Live guards refuse DELETE, UPDATE and TRUNCATE on the change log.
- **Data:** no entities or claims yet; the first data arrives with the first pipeline.
- **To apply future migrations:** `db/apply_dev.sh info` then `db/apply_dev.sh run` (Entra token sign-in, no stored password; sqlx-cli 0.9.1 is in `~/.cargo/bin`).

## Vocabulary (is it still an "entity"?)
| Term | Meaning here | Example |
|---|---|---|
| **Entity** | Something with identity that persists while its facts change. `core.entity` is a thin identity anchor | A hull, design, party (person/firm), listing, regatta, archive |
| **Claim** | One sourced assertion about one attribute of one entity, with **valid time** and **recorded time**; decided by the curator | "ANNA launched 2018-04-02 (Mainebiz, para 1)" |
| **Relationship** | A sourced, dated, decided edge between two entities | Stephens Waring *designed* ANNA; Taylor *worked_at* Hood 1974–78 |
| **Event** | Something that happened or was recorded; appended to the change log | `claim_decided`, `entities_merged`, `source_captured` |
| **Value object** | A value with no identity | 65.6 ft, `daterange '[2018-04-02,)'` |
| **Aggregate** | An entity plus what must stay consistent with it | ANNA and her claims |
| **Projection / read model** | Computed ER views for apps | `gold.hull`, `gold.party`, `gold.listing` |
| **Node / edge** | The same entities and relationships in the AGE graph | `(:Party)-[:DESIGNED]->(:Design)` |

## Schemas
| Schema | Role | Layer |
|---|---|---|
| `bronze` | `bronze.source`: metadata for every raw source (URL, hash, blob path, policy verdict at fetch, rights). Raw bytes live in Azure Blob `bronze` | Bronze |
| `core` | `entity`, `change_log` (append-only), `attribute_def` (typed vocabulary), `claim` (bitemporal), `relationship` (bitemporal) | Silver / write model |
| `ref` | Curated rules: `banned_brand`, `origin_region` + `origin_override` (Tartan), `site_policy` (18 confirmed verdicts) | Policy |
| `gold` | Views: `claim_current`, `relationship_current`, `party`, `design`, `hull` (ratios + business rules), `listing`, `lineage`, `curator_queue` | Gold / read model |
| `nala` (AGE graph) | Rebuilt from gold by `core.rebuild_graph()` | Graph |

## Guarantees enforced in the database (not just the app)
1. **Change log is append-only:** no UPDATE, DELETE or TRUNCATE (trigger).
2. **Claims are immutable:** value, attribute, entity, valid period and source can't change; corrections are new claims. Only decision fields change, and **every decision is logged**.
3. **Exactly one accepted, currently-believed value per entity + attribute for any moment in valid time:** a GiST exclusion constraint. Multi-valued attributes (aliases, former names, sail numbers) are exempt.
4. **Typed vocabulary:** 76 attributes in `core.attribute_def`; a claim's attribute must apply to the entity type and match its datatype.
5. **Accepting a claim retires the overlapping one** (`core.decide_claim`); history is kept (`recorded_to`).
6. **Time travel:** `core.claims_as_of(recorded_ts, valid_date)` = what we believed at time T about date D.
7. **Business rules in gold.hull:** origin rank (decision 30 + Tartan override), China/Hong Kong-1997 scope (7, 29), banned brands (23); sailing ratios computed.

## Smoke test (db/tests/run_smoke.sh → BEGIN … ROLLBACK)
Results, Nov 25:
- 4 guard checks **PASS**:
  - Overlapping accepted launch date refused.
  - Claim value immutable.
  - Change log append-only.
  - Datatype checked.
- **Bitemporal:** LOA "as of t1" = 65.5, "now" = 65.6 after a correction; the old claim was retired, not lost.
- **gold.hull for ANNA:** launched 2018-04-02 (2017 rejected with reason); designer Stephens Waring (lead); builder Lyman-Morse; "wood cold-molded, aramid-fiber infused" (curator-observed, video t=00:01:17).
  - Ratios: hull speed 9.27, D/L 233, SA/D 22.0, CSF 1.75, comfort 38.2.
  - Origin rank 1 (Maine); in scope; not banned.
- **Two ANNAs** (2007 Brooklin S&S 56 and 2018 Lyman-Morse) stay separate entities (UC-6).
- **Curator queue** shows OLINA II's four Lloyd's claims (line 37164–37166) waiting for Bernard.
- **AGE graph:** 9 vertices, 6 edges. A Cypher query returns designer → design → hull for ANNA and OLINA II.
- **Change log:** 79 events (claims proposed/decided/retired, entities, relationships, sources, graph rebuild).
- Afterwards: **no schemas left** in the database (rollback confirmed).

## Trade-offs (honest notes)
- Claims are a typed **entity-attribute-value** design: very flexible and bitemporal, but pivot views cost more than plain columns. Fine at our scale (thousands of hulls). Materialize `gold.hull` later if needed.
- `attribute_def` is the guardrail: new attributes are added deliberately, by migration.
- The graph is derived data: rebuilt, never edited.

## Files
- `migrations/20261125000001_core_entities_changelog.sql`
- `migrations/20261125000002_core_claims_relationships.sql`
- `migrations/20261125000003_bronze_ref_seed.sql`
- `migrations/20261125000004_gold_views_graph.sql`
- `tests/smoke_test.sql`, `tests/run_smoke.sh`

Names follow `sqlx migrate`, so the Rust app can apply them with `sqlx migrate run` once Bernard approves.

## Migration 5 — yards (APPLIED to dev Nov 25, 2026)
**The "three-body problem"** (builders / repair-restoration-refit yards / both, e.g. Brooklin, Hinckley, Lyman-Morse): a yard's role lives on the **relationship to a hull for a period**, not on the yard.
- New job edges: `hull_completed_by` (Taiwan hull, US finish), `restored_by`, `rebuilt_by`, `repaired_by`, `repowered_by`, `re_rigged_by`, `maintained_by`, `stored_at`, `surveyed_by`.
- New yard attributes:
  - `yard_capability` (multi, dated: build_wood, restoration_wood, refit, brokerage, design_office…).
  - `yard_material`, `max_loa_ft`, `travel_lift_tons`, `covered_sheds`.
  - `wood_authority` (decision 28; Bernard sets it).
- New views: `gold.yard_jobs` (full job **history** by hull and period) and `gold.yard` (current capabilities plus counts of builds, restorations, refits).
- Test `tests/test_0005_yards.sql` (rolled back): Brooklin shows build_wood + restoration_wood + brokerage (design office ended 2000, so it isn't current); jobs list a 2005–07 build, a 2014–15 restoration and storage since 2016.
- A bug was found and fixed in testing: the jobs view first showed only jobs still running today; it now shows full history.
- Apply with `db/apply_dev.sh run` on Bernard's go.

### Migration 5 addition — storage and preventive maintenance (Bernard: "storage yard is a big deal")
- **Storage per hull per winter:** a `stored_at` relationship whose role must be a `ref.storage_type`. Care weights:
  - climate-controlled 1.00, heated 0.85, unheated indoor 0.65
  - covered outdoor 0.40, shrink-wrapped 0.30, in water 0.20, uncovered 0.10
- **PM:** a `maintained_by` relationship (role `pm_program`) with the storage yard.
- **Yard service attributes:** `storage_type_offered`, `indoor_capacity_boats`, `pm_program`, `certified_techs`, `service_specialty`.
- **`gold.hull_care`:** last 10 winters → winters documented / indoor / climate-controlled / with PM, latest yard, and a **care score 0–100** (storage quality 70% + PM coverage 30%; undocumented winters count 0).
- **Test (rolled back):**
  - A B-40 in a Hinckley climate-controlled barn with PM since 2012 → **care score 100**.
  - A B-40 shrink-wrapped in a field since 2018 → **19**.
  - A boat with no records → **0**, with "winters documented = 0", so the UI must say **"no storage history on file"**, not "neglected".
  - An unknown storage type is refused.

## Migration 6 (APPLIED to dev Nov 25, 2026)
Adds the ref.site_policy row for https://hinckleybrokerage.com (YELLOW_OK, decision 39). ref.site_policy now has 19 rows.

## Migration 7 (APPLIED to dev Nov 25, 2026)
Archives (decision 41): adds verdict `RED_BOT` (bot wall or challenge) and 13 archive site verdicts (Mystic x3, MIT Libraries ArchivesSpace, Mass/SUNY Maritime, Nova Scotia museum + archives = YELLOW_OK; PEM = RED_TOS; MIT Museum, PEM digital, Harvard HOLLIS = RED_BOT; Memorial MHA = REVIEW). Maine Maritime was already YELLOW_OK (migration 3). ref.site_policy now has 32 rows, matching data/site_policy.csv.

## Migration 8 (APPLIED to dev Nov 25, 2026)
Clubs, races, rating rules, owner associations (decision 42): 17 site verdicts (12 YELLOW_OK confirmed by Bernard; ORC, NYYC, Issuu RED_TOS; 2 REVIEW). ref.site_policy now has 49 rows, matching data/site_policy.csv.

## Migration 9 (APPLIED to dev Nov 26, 2026 by BJ)
Adds Island Packet to ref.banned_brand (decision 45). ref.banned_brand now has 6 rows, matching BANNED_BRANDS in code/collector/src/admit.rs.

## Migration 10 (APPLIED to dev Nov 26, 2026 by BJ)
`ref.name_alias` (decision 47): page name -> canonical designer/builder (Chuck Paine = C.W. Paine = C. W. Paine; McCurdy & Rhodes = McCurdy and Rhodes; Hinckley Yachts = Hinckley; co-design "Chuck Paine and Tom Morris" -> both). 14 rows, all `proposed` except Tripp (`ambiguous`: Jr. vs III). Only BJ confirms (a CHECK requires confirmed_by). Tested in a rolled-back transaction: `db/tests/run_one.sh tests/test_0010_name_alias.sql`. Apply with `db/apply_dev.sh run`.

## Migration 11 (APPLIED to dev Nov 26, 2026 at BJ's "Confirm all 12")
Confirms 12 ref.name_alias rows (confirmed_by BJ). The 2 Tripp rows stay `ambiguous`. A built-in check refuses to finish unless exactly 12 rows are confirmed.

## Migration 12 (APPLIED to dev Nov 26, 2026 by BJ)
"Lookup tables" (decision 48):
- **Boat world (views over claims):** `ref.party_role` (13 roles; trigger refuses unknown `party_role` claims), new attributes `slips`, `moorings`, helper `gold.has_role()`, views `gold.naval_architect` (with aliases from ref.name_alias, designs count), `gold.builder` (aliases, hulls built), `gold.yacht_club`, `gold.marina`. `gold.yard` is from migration 5.
- **Business (schema `member`, plain tables):** `customer` (email only for guests), `purchase` (Pedigree Search, numeric money), `subscription` (Tracking), `watch` (what a subscriber follows), `payment_ref` (Stripe IDs only).
- **Guards:** no card-like digit runs in free text; payment_ref only accepts Stripe ID shapes (cs_/pi_/in_/re_); customer PII never in gold views.
- Tested in a rolled-back transaction: `db/tests/run_one.sh tests/test_0012_lookups_members.sql` (Chuck Paine shows his 3 aliases; Hinckley appears as builder AND marina; "pirate" role refused; "4242 4242 4242 4242" refused).

## Migration 13 (APPLIED to dev Nov 26, 2026)
7 more `proposed` ref.name_alias rows for names the first load could not link: designers Ted Gozzard, Van de Stadt, Hank Hinckley; builders Gozzard Yachts, Kanter Yachts, Shannon (-> Shannon Yachts), Ocean Cruising Yachts. BJ confirms.

## Loading listings (collector `load`, Nov 26, 2026)
`db/with_dev_db.sh cargo run -q --manifest-path code/Cargo.toml -- load` = dry run (one transaction, rolled back); add `--commit` to write. Writes bronze.source + listing/hull/design/party entities + PROPOSED claims and relationships (asserted_by `extractor:hinckley-v1`, basis/confidence `broker_claimed`). Links designers/builders only through CONFIRMED ref.name_alias rows. Re-running adds nothing twice (checked: second pass +0). Dry run on Nov 26: sources +36, entities +104, claims +520, relationships +112; Island Packet skipped (banned).

## Migration 14 (APPLIED to dev Nov 26, 2026 at BJ's go)
Confirms the 7 aliases from migration 13 (confirmed_by BJ). ref.name_alias: 19 confirmed, 2 ambiguous (Tripp).

## Migration 15 (written Nov 26, 2026; NOT applied yet)
`gold.brokerage`: per brokerage (party with role brokerage, or target of `listed_by`): listings, active, sold, lowest/highest ask, designs carried. Accepted facts only. Test: `db/tests/run_one.sh tests/test_0015_brokerage.sql` (not yet run: dev DB unreachable from the new IP, see below).

## Migration 16 (written Nov 26, 2026; NOT applied yet)
18 `proposed` builder aliases from Wellington pages (Lyman Morse = Lyman-Morse, Oyster = Oyster Yachts, Alerion = Alerion Yachts, Little Harbor, Hylas, Palmer Johnson, Royal Huisman, Sabre Yachts, Ta Shing, ...). BJ confirms.

## Dev DB firewall (Nov 26, 2026)
The PostgreSQL firewall allows only the IPs in Terraform `admin_ip_addresses` (was 47.198.227.221). On Nov 26 the Mac's public IP changed to 72.251.221.3, so connections were reset. Fix (BJ's call, it is a security setting): add the new IP to `admin_ip_addresses` in infra/envs/dev and `terraform apply`.
