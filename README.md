# The Nala Project

(Working name; earlier docs call it "Yacht Provenance". Named Nov 25, 2026.)

**Separate workspace:** this folder (`~/nala-project`) is its own git repository with its own git identity (`~/.gitconfig-nala` via `includeIf`). It is kept apart from job-search, contract and demo work in `~/certification_path`. On GitHub it belongs in its own organization, never in the personal account's contract/demo repos.


A curated provenance directory for fine (mostly vintage) sailing yachts: builders, designers, refit yards, and the full history of every hull. Built in Rust on Azure Database for PostgreSQL (pgvector) with AI research agents.

## Two tracks, one codebase

| | **Track D: Demo** (tech portfolio) | **Track P: Product** (app to market) |
|---|---|---|
| Purpose | Show Rust + PostgreSQL/pgvector on Azure + AI agents + DB design to employers | Subscription service for high-end classic yacht buyers |
| Audience | Hiring managers, Mercor/Alignerr reviewers, LinkedIn | Wealthy buyers, brokers, surveyors, refit yards |
| Scope | One class (Hinckley Bermuda 40), 20–30 hulls, public | All target builders/designers, curated, members-only |
| Success | Public GitHub repo, README, 3-min video, interview story | Paying members, broker/yard partnerships |
| Timeline | 6 weeks, paced by Rust_Curriculum.md | After demo; gated by validation (see ROADMAP) |
| Public? | Yes: code + sample data | Data and brand private until launch |

Rule of thumb: **the Demo is the first slice of the Product.** Build demo pieces so they can carry into the product, but never let product scope delay the demo.

## Where things live
| File / folder | What |
|---|---|
| OUTLINE.md | Full concept, scope, data sources, architecture, data model, risks |
| PROCESS_FLOW.md | Subscriber journey, questionnaire, agents, matching, business rules |
| RESTORATION_COST_MODEL.md | How restoration costs are estimated without invoices (flagship feature) |
| MEMBER_FLOWS.md | Registration, subscription, owner boat registration, maintenance log, watchlists, alerts and digests |
| MEDIA_AND_EVOLUTION.md | Multimedia library (photos, video, plans) and class/mark evolution |
| AZURE.md | Azure account, subscription, free-credit dates, planned services (no secrets) |
| SPECS_AND_RATINGS.md | Specs, derived ratios (CSF, D/L, SA/D, comfort), PHRF and other ratings |
| ROADMAP.md | Milestones for both tracks and the go/no-go gates |
| BACKLOG.md | Task list tagged [D] demo, [P] product, [B] both |
| DECISIONS.md | Decision log (what was decided, why, date) |
| business/ | Market, competitors, pricing, legal checklist (Track P) |
| research/ | Builder, designer, yard and class research notes |
| data/ | Seed data (CSV) and data dictionary |
| code/ | Rust Cargo workspace (set up later) |

## Weekly rhythm (suggested)
- **Study and build (Track D):** 5–7 hrs, one Rust lesson + matching project piece, one commit per session.
- **Research (shared):** 1–2 hrs, hand-research hulls into research/ and data/.
- **Business (Track P):** 1 hr, one market or legal item from the backlog.
- **Friday 15-min review:** update BACKLOG statuses, add decisions to DECISIONS.md, note blockers.

## Ground rules
- Every fact about a vessel carries a source.
- No YachtWorld scraping; licensed feeds or partnerships only.
- No PRC-built hulls.
- Owner names private unless consent.
- Nothing published (repo, site, posts) without Bernard's OK.
