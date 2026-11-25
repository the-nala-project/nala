# Decision log

| # | Date | Decision | Why |
|---|---|---|---|
| 1 | 2026-11-24 | Two tracks: Demo (portfolio) first, Product (market) gated behind validation | Demo helps the job search now; product needs evidence before money/time |
| 2 | 2026-11-24 | Rust is the primary language | Ties to the Rust learning plan; strong portfolio signal for DB/AI infra roles |
| 3 | 2026-11-24 | Oracle 23ai (Autonomous Database, Always Free) is the database | Bernard's core expertise; showcases vector search, JSON duality, property graph; no local DB server |
| 4 | 2026-11-24 | MVP class: Hinckley Bermuda 40 | ~200 hulls, famous history, active owners; vintage focus |
| 5 | 2026-11-24 | Three browsable categories: builders, designers, refit/restoration yards | A hull links to all three; designers span builders; restoration quality drives vintage value |
| 6 | 2026-11-24 | Vintage focus: originality score, restoration grade, last major structural work | Most target hulls are vintage |
| 7 | 2026-11-24 | Exclude hulls built in mainland China, judged per hull by build country | Bernard's curation rule; brands moved production over time |
| 8 | 2026-11-24 | No YachtWorld scraping; licensed feeds or partnerships | Terms of service and legal risk |
| 9 | 2026-11-24 | Every vessel fact must carry a source; human review before publishing | Accuracy and defamation risk |
| 10 | 2026-11-24 | End product: subscription service for high-end classic yacht buyers | Bernard's business goal |
| 11 | 2026-11-24 | Price floor $200K (ask price, or estimated value when off-market) | Target market is high-end buyers; open question on a classic exception for pedigree vintage hulls |
| 12 | 2026-11-24 | Core flow: subscribe → questionnaire → buyer profile → matching over on- and off-market hulls → alerts → concierge; purchase via licensed broker | See PROCESS_FLOW.md |
| 13 | 2026-11-24 | Floor measured all-in (price + estimated restoration); pedigree classes always included; restoration candidates are their own category | Distressed vintage classics (e.g. Bermuda 40s) sell below $200K but a high-end buyer funds the restoration; Bermuda 40 is the reference class |
| 14 | 2026-11-24 | Restoration costs as ranges blended from 8 signals (bottom-up model, listing claims, market differential, yard ranges, anonymous owner data, surveys, public liens, published diaries); aggregate-only display with ≥5 observations per cell | Invoices aren't available; owners need privacy; flagship feature |
| 15 | 2026-11-24 | One member account with buyer and owner roles; owners can register boats and keep an optional private maintenance/cost log; watchlists on hulls/classes/designers/builders/yards/saved searches; alerts + weekly/monthly digest + quarterly report | Customer inputs feed the catalog and cost model; give-to-get keeps owners sharing |
| 16 | 2026-11-24 | Multimedia catalog: assets attach at hull, mark, class, designer/builder/yard or event level; files in OCI Object Storage, third-party video link/embed only; transcripts and images embedded for vector search | Many yachts have video archives; shared vs unique content; copyright |
| 17 | 2026-11-24 | Design evolution modeled explicitly: class → marks/variants with spec deltas; each hull linked to its mark and rig | Value, issues and restoration costs differ by mark |
| 18 | 2026-11-24 | **Scope freeze**: v1 scope = everything in OUTLINE, PROCESS_FLOW, RESTORATION_COST_MODEL, MEMBER_FLOWS, MEDIA_AND_EVOLUTION as of today. New ideas go to BACKLOG "Parked (post-v1)" unless they replace something | Stop scope creep; get the demo built |
| 19 | 2026-11-24 | Specs typed per mark/hull with basis and source; ratios (hull speed, D/L, SA/D, ballast ratio, CSF, comfort ratio, LWL/LOA) computed in the DB; AVS when sourced; ratings (PHRF by region/fleet, ORC, ORR, IRC, historic CCA) kept as history | Clarifies existing spec scope; core buyer comparison data |
| 20 | 2026-11-24 | Cloud platform moves from Oracle OCI to **Microsoft Azure** (subscription details in AZURE.md; no secrets stored). Database choice: Azure PostgreSQL proposed, pending Bernard's OK; supersedes Oracle 23ai in decision 3 once confirmed | OCI sign-in/security friction; Azure account active with free credit |
| 21 | 2026-11-24 | **Database = Azure Database for PostgreSQL Flexible Server** (pgvector + DiskANN, azure_ai → Azure OpenAI, Apache AGE graph, JSONB); media in Azure Blob Storage; Rust access via `sqlx`. Supersedes Oracle 23ai (decision 3). Cosmos DB considered and rejected (no cross-document joins; weak analytics; fine later for agent memory, post-v1) | Relational model + SQL analytics fit; free 12-month B1MS; strong Rust support; Postgres/pgvector common in target job listings |
