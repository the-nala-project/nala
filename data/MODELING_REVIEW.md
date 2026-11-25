# Data modeling review: current state vs the modern approach

Nov 25, 2026. Starting point for moving from "ER first" to the approach agreed in conversation:
- domain events first;
- event log plus bitemporal claims as the source of truth;
- a bronze → silver → gold pipeline with LLM extraction and a curator step;
- a graph for lineage;
- vectors for text and media;
- relational read views on top.

All of it in one Azure PostgreSQL database.

## What exists today
| Artifact | What it is | Lines / size |
|---|---|---|
| data/schema_v0.sql | Relational catalog schema: 21 tables + 1 view, PostgreSQL, admission tables, banned brands | 274 lines, never run |
| data/DATA_DICTIONARY.md | Earlier table list incl. member, media, specs/ratings tables not yet in the SQL | 55 lines |
| EVENT_STORMING.md | ~50 domain events in 9 areas, from ANNA / NALA / LAMLASH | 121 lines, **awaiting Bernard's corrections** |
| research/hulls/*.md (3), research/classes/bermuda_40.md | Hand-researched provenance files: facts with source tags, conflicts kept side by side | ≈ "silver" data, in Markdown |
| research/COMPARISON_ANNA_NALA_LAMLASH.md | 15 distinguishing attributes (D1–D15) that drove schema v0 | |
| data/rosters/bermuda_40_roster.csv | 9 B-40 hulls with per-row source and confidence | First structured data |
| research/sources/LLOYDS_REGISTER.md | Lloyd's as a permanent source; extractor notes | Decision 24 |
| ADMISSION_STANDARD.md | Tiers, hard rules, points, banned brands | Decision 23 |
| code/ | README only; no Rust yet | |
| Azure | Subscription upgraded; budget alert set; **no PostgreSQL server yet** | |

## Scorecard against the target approach
| Technique | Status | Where it shows up now | Gap |
|---|---|---|---|
| **1. Domain events / event storming** | 🟡 Draft | EVENT_STORMING.md | Needs Bernard's corrections (5 questions at the end); boundaries between areas not final |
| **2. Event log (event sourcing)** | 🟡 Partial | `event`, `observation` and `claim` tables in schema_v0 behave event-like | No single append-only `hull_event` log; most tables are still "current state" (spec, construction, rig_detail) that get updated, not appended |
| **3. Bitemporal facts** (valid time + recorded time) | 🔴 Missing | Some tables have `effective_from` or dates | No `valid_from/valid_to` + `recorded_at/superseded_at` pattern; corrections would overwrite history |
| **4. Claims with confidence and curator decision** | 🟢 Designed | `claim` table (confidence enum, one accepted claim per field); conflicts are kept in research files | Not linked to events; no "rejected because…" audit; the curator's identity and time are not stored |
| **5. Medallion pipeline: bronze** (raw sources) | 🟡 Partial | `source` table (url, hash); Lloyd's OCR downloaded to scratch | No raw-content storage plan (Azure Blob for page and PDF snapshots); files not kept |
| **5. Medallion: silver** (extracted, resolved) | 🟡 Manual | Research Markdown files are hand-made silver | No extractor (LLM structured output); **no entity resolution** (one hull across renames, syndicated listings, official numbers) |
| **5. Medallion: gold** (curated read views) | 🟡 Designed | schema_v0 tables ≈ gold read model | Should become views or projections built from silver/events, not the place facts are first written |
| **6. Graph (Apache AGE)** | 🔴 Missing | Relationships exist as foreign keys (design → parent design, hull_party roles) | No graph layer; lineage queries (designer → derived designs → hulls → yards) are awkward in SQL |
| **7. Vectors (pgvector)** | 🔴 Missing (extension declared only) | `CREATE EXTENSION vector` | No document/chunk table, no embeddings, no press library |
| **8. Provenance vocabulary (W3C PROV)** | 🔴 Missing | Source tags in Markdown | Map source → activity (extraction) → entity (claim) to PROV terms; cheap to adopt |
| **9. Privacy by design** | 🟢 Good | Owner names never stored; ownership_period by type; ≥5-observation rule for costs | Visibility levels (public/members/never) not yet in the schema |
| **10. Admission and curation** | 🟢 Good | model_admission, admission_evidence, banned_brand | Should also be events ("model admitted") for the audit trail |

Key: 🟢 in place · 🟡 partial · 🔴 missing

## What carries over vs what changes
**Keeps its value:**
- All the research.
- The D1–D15 distinctions.
- The claims idea.
- The admission rules and privacy rules.
- Most of schema_v0's columns: they become the **gold read model**.

**Changes:**
- Where facts are *first written*: an append-only event/claim log with two time axes, not updatable current-state tables.
- Current state becomes a computed projection.

## Proposed order of work
1. **Close the event storming:** Bernard answers the 5 questions; freeze the event list v1.
2. **Core log design (bitemporal):** one `hull_event` table (type, payload JSONB, valid_from/to, recorded_at, source_id, claim status), plus the `claim` table re-based on it.
3. **Bronze storage:** decide raw storage (Azure Blob container `nala-bronze`, path by source/date/hash); keep Lloyd's OCR files there permanently.
4. **Silver extraction for one source end to end:** Lloyd's Register → claims for the B-40 (official no., name, ex-names, dimensions, engine, sails, home port) → entity resolution by official number. This is the first real demo of the pipeline, in Rust.
5. **Gold projections:** rebuild today's hull/spec/listing tables as views or materialized projections from the log.
6. **Graph layer** (AGE): designer, design, hull, yard, regatta.
7. **Vectors:** press library and documents with embeddings.
8. **Stand up Azure PostgreSQL** before step 4 (free B1MS), since everything above needs it.

## Open decisions for Bernard
1. OK to change how facts are written (append-only events with two time axes), keeping schema_v0 as the read layer?
2. Bronze storage in Azure Blob: OK to create a storage account once the database exists (small monthly cost within the $20 budget)?
3. First pipeline source: Lloyd's (structured, authoritative), or broker listings (messier, more market data)?
