# The Nala Project: architecture

**From raw sources to a curated, relational presentation layer, with AI agents doing the work and a human curator deciding.**

Nov 25, 2026. Decisions 20, 21 and 25. Open-source software on Microsoft Azure, provisioned entirely by Terraform.

---

## 1. The idea in one paragraph

Everything we learn about a yacht starts as **raw material**: a Lloyd's Register page, a builder's build video, a broker listing, a magazine article, an owner's note. We never edit that material. We **stream it into an append-only change log**, then refine it in stages:
1. Raw (**bronze**).
2. Extracted and matched claims (**silver**).
3. Curated facts (**gold**).

Each stage is a new, traceable layer, never an overwrite. **AI agents** do the heavy lifting: they fetch, read, extract, match, flag conflicts and draft summaries. They hand their work to a **human curator** (Bernard) who accepts, rejects or corrects it. The final layer is a familiar **relational (ER) presentation model** that the website, search, alerts and analytics read from. Because every gold fact can be traced back through silver to the exact raw source (down to a page line or a video timestamp), the system can always answer *"how do we know that?"*. For a provenance product, that answer is the product.

## 2. The layers

```
Sources ─▶ BRONZE ─▶ change log ─▶ SILVER ─▶ curator queue ─▶ GOLD ─▶ apps
            raw        (append)     claims     (human)          ER / graph / vectors
```

| Layer | What it holds | Rules | Where it lives |
|---|---|---|---|
| **Sources** | Lloyd's registers, builder and designer pages and videos, press, broker listings, regatta results, owner submissions | Polite fetching (robots.txt, rate limits); no YachtWorld scraping; licensed feeds where needed | Outside |
| **Bronze** (raw) | Exact copies: HTML, PDF, OCR text, video references, images | **Immutable**; stamped with fetch time, URL and content hash; re-fetches create new versions | Azure Blob Storage container `bronze` (lifecycle to cool tier) |
| **Change log** | One row per thing that arrived or happened: *source captured*, *claim extracted*, *claim decided*, *hull matched*, *listing changed*… | **Append-only**, ordered, never updated; the system's memory | PostgreSQL table `change_log` (later: logical-replication / CDC stream) |
| **Silver** (claims) | Individual facts extracted from bronze ("OLINA II, official no. 520884, LOA 40'8"") with source, locator (page line, video timestamp), extractor, confidence; entity matches (same hull across names and sites) | **Bitemporal**: *valid time* (when true of the boat) and *recorded time* (when we learned or changed it); nothing deleted | PostgreSQL schema `silver` |
| **Curator queue** | Claims needing a human: conflicts, low confidence, new hulls, proposed matches, admissions | Every decision is itself a log event with who, when and why; agents can't overwrite curator decisions (CURATION_USE_CASES UC-1) | PostgreSQL + a small curator web screen |
| **Gold** (presentation) | The **ER model** (schema_v0: hull, design, party, spec, construction, rig, listing, event, ownership_period, admission…) as projections of accepted claims | Rebuilt from silver and the log, never written to directly; current state = latest accepted claim per field | PostgreSQL schema `gold` (views / materialized views) |
| **Graph** | Lineage and relationships: designer → design → derived design → hull → yards / regattas | Built from gold | Apache AGE inside PostgreSQL |
| **Vectors** | Embeddings of press, surveys, transcripts and photos for meaning-based search and agent retrieval (RAG) | Built from bronze/silver text and media | pgvector (+ DiskANN) inside PostgreSQL |
| **Apps** | Member site, hull pages, alerts, trends, curator console, public demo API | Read gold, graph and vectors only | Rust (axum) API on Azure Container Apps |

Oracle analogies:
- The change log is the **redo log**.
- Bitemporal silver is **Flashback / Total Recall**.
- Gold views are **materialized views**.
- Bronze is the **archive log destination**.

## 3. The AI agents (they do the work; the curator decides)

| Agent | Job | Input → output | Human checkpoint |
|---|---|---|---|
| **Collector** | Fetch sources on a schedule or on request; respect robots.txt and rate limits | URL / feed → bronze object + `source_captured` log event | Source list approved by curator |
| **Reader / extractor** | Turn raw text, OCR, tables and transcripts into structured claims (LLM structured output + parsers for structured sources like Lloyd's) | Bronze → silver claims with locator and confidence | Low-confidence claims go to the queue |
| **Matcher** (entity resolution) | Decide that records refer to the same hull (official number, HIN, sail number, name history, builder + year + dimensions) | Claims → proposed `same_hull` links | Every new match or split is confirmed by the curator |
| **Conflict detective** | Find disagreeing claims, classify them as contradiction vs silence, propose the likely winner with reasons | Silver → conflict cards | Curator accepts / rejects / rewrites (UC-1, UC-3) |
| **Media analyst** | Transcribe build videos, caption photos, flag frames worth a look (e.g. "laminate being vacuum-bagged at 1:17") | Media → transcript chunks, tags, suggested observations | Curator confirms observations |
| **Admission scorer** | Score a model against ADMISSION_STANDARD (tiers, 6 pedigree points) with evidence | Design + sources → admission proposal | Bernard's call is final (UC-5) |
| **Writer** | Draft hull-page summaries and digests from gold facts only, with citations | Gold → draft text | Curator edits before publishing |

**Agent rules:**
- Agents never write to gold.
- Every agent action is a log event.
- Every claim carries its source.
- Agents use the project's own data through retrieval (pgvector), not guesses.
- Model calls go through Azure OpenAI (or another provider), behind one adapter so the model can be swapped.

## 4. Technology (open source first)

| Concern | Choice | Open source? |
|---|---|---|
| Database | **PostgreSQL 16** (Azure Database for PostgreSQL Flexible Server, managed) | Yes (PostgreSQL); Azure manages it |
| Vectors | **pgvector** (+ DiskANN on Azure) | Yes |
| Graph | **Apache AGE** | Yes |
| Language | **Rust**: `sqlx` (database), `axum` (API), `tokio` (async), `serde` (JSON), `reqwest` (fetching) | Yes |
| Raw storage | Azure Blob Storage | Service (data in open formats) |
| Agents | Rust workers + LLM via Azure OpenAI; prompts and schemas in the repo | Code yes; model is a service |
| Transformations | SQL in the repo (versioned migrations with `sqlx migrate`); dbt optional later | Yes |
| Infrastructure as code | **Terraform** (azurerm provider), state in Azure Storage; **OpenTofu**-compatible | Yes (OpenTofu); Terraform BSL |
| CI/CD | **GitHub Actions** with OIDC login to Azure (no stored cloud secrets) | Service |
| Secrets | Azure Key Vault | Service |
| Runtime (later) | Azure Container Apps (scale to zero) | Service (runs open containers) |

## 5. Data flow example (Bermuda 40 from Lloyd's)
1. **Collector** stores the Lloyd's Register of Yachts 1980 OCR text in `bronze/lloyds/1980/…` (hash, URL, time) → log event `source_captured`.
2. **Extractor** finds the entry "OLINA II (ex ARCTURUS) … 520884 … Henry R. Hinckley & Co. … William H. Tripp, Jr. 1969 …" → silver claims: name, former name, official no., LOA, LWL, draft, sail area, engine, sailmaker, home port, each with line number 37164.
3. **Matcher** links official no. 520884 across the 1976, 1977, 1979 and 1980 volumes into one hull → the curator confirms.
4. **Conflict detective**: nothing conflicts; the home-port series becomes an *ownership/home-port* event history (valid-time ranges).
5. **Gold** projection updates the hull page; the **graph** links Tripp → Bermuda 40 → OLINA II → Hinckley; the hull appears in B-40 search.

## 6. Security and privacy
- Owner names are never stored (decision 15 and Lloyd's rule).
- Private owner data is shown only as aggregates (≥5 observations).
- Least-privilege identities: agents get write access to bronze and silver only; the curator console gets decision rights; apps are read-only on gold.
- Database: TLS required; Entra ID authentication; firewall limited to known IPs at first (see infra/RUNBOOK.md); private networking later.
- No secrets in the repo; Key Vault + GitHub OIDC.

## 7. What this shows employers
- Event-sourced, bitemporal data design and a medallion pipeline on PostgreSQL.
- AI agents with a human-in-the-loop curation workflow (exactly the AI-evaluation and data-quality skills in demand).
- Entity resolution, provenance (W3C PROV-style lineage), graph and vector search.
- Rust services, Terraform-managed Azure infrastructure, CI/CD with keyless cloud login.
