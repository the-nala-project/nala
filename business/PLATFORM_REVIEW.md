# Nala 1.0 platform review (Nov 27, 2026)

Architecture, products, gaps, backup and recovery, maintenance window, legal pages. Figures for prod come from
`infra/envs/prod/*.tf` as planned on Nov 27 (48 resources).

## 1. How the site is put together

```text
 Visitor ──► yachtpedigree.com (Cloudflare DNS) ──► Azure Container App "console --public" (HTTPS, managed certificate)
                                                         │  managed identity (no passwords)
                                                         ├──► PostgreSQL 16 (private network only, no public address)
                                                         ├──► Key Vault (Stripe keys)
                                                         └──► Stripe Checkout (cards never touch Nala) ──► webhook back
 BJ's Mac ──(tunnel via jump host)──► PostgreSQL: data loads, curation replay, curator console
 Blob storage "bronze": the saved source files (pages, registry files, images), versioned
```

| Piece | Prod setting (planned) | Notes |
|---|---|---|
| Web app | Container Apps, 0-2 copies, scales to zero | first visit after a quiet spell takes a few seconds to wake |
| Database | Burstable B1ms, 32 GB, private only | smallest size; fine for 1.0 traffic |
| DB backups | 7 days point-in-time, same region only | see section 4: raise to 35 days |
| Blob storage | LRS (3 copies, one datacentre), versioning + delete retention on | see section 4 |
| Key Vault | 90-day soft delete, purge protection on | good |

## 2. What we sell (1.0)

| Product | Price (placeholder) | Status |
|---|---|---|
| Landing page + preamble, class list | free | built |
| Class Profile | free (decision: registered members; 1.0 has no sign-in, so open) | built |
| Hull Dossier, 1 boat | $29 | built: preview, Stripe, paid return link, sparse guard (40%) |
| Hull Dossier 3-pack | $69 | checkout built; credits recorded, but no sign-in to spend them yet |
| Owner membership | $3/month | checkout built; no owner pages yet |
| Pedigree Search (guest, decision 44) | = 1-boat dossier | covered by the 1-boat flow |
| Tracking subscription, Buyer's Guide, give-to-get reports (N12), insurance directory (N13) | | specified, not built (1.x / 2.0) |
| Classic power (2.0) | | decision 76 |

## 3. Gaps, in the order they bite

**Before taking real money (live Stripe):**
1. **Legal pages:** Terms of Service, Privacy Policy, Refund policy, Disclaimer ("not a survey, not financial or insurance
   advice"), Credits & copyright page, contact address. Drafts by us, **reviewed by a lawyer** (LEGAL_CHECKLIST.md).
2. **Business set-up:** LLC and errors & omissions insurance (LEGAL_CHECKLIST.md); Stripe live account details; Stripe
   public business name shows "BERNARD": change to Nala.
3. **A bought dossier must not be lost:** today the only key is the return link. Needs either an emailed link (transactional
   email) or member sign-in (planned: Azure's managed sign-in, MEMBERSHIP.md).
4. **3-packs and Owner membership** take money but have nothing to spend it on until sign-in exists: keep them hidden in 1.0.

**Soon after launch:**
5. **Monitoring:** uptime check on /healthz, error alerts, an Azure budget alert (e.g. $50/month).
6. **Refresh jobs in prod:** monthly Coast Guard file, broker re-fetches (today they run by hand from the Mac).
7. **Curating prod:** the curator console runs on BJ's Mac through the tunnel (`with_prod_db.sh` + console), never public.
8. **Search engines and sharing:** page titles/descriptions, a sitemap, robots.txt for our own site.
9. **Abuse:** rate limiting on /buy and /dossier (Cloudflare in front, or app limits).

**Later:** member accounts, tracking alerts, Buyer's Guide, owner records (N10/N12), 2.0 power.

## 4. Backup and recovery

Two layers. The data is rebuildable (decision 71: bronze files + loads + curation replay), and the database is backed up.

| What | Today (planned) | Recommendation | Why |
|---|---|---|---|
| PostgreSQL point-in-time restore | 7 days, same region | **35 days**, and **geo-redundant backup** (must be set when the server is created) | a mistake found after a week can still be undone; a regional outage doesn't lose the data |
| Independent copy of the database | none | **weekly `pg_dump` to Blob**, kept 12 weeks | Azure keeps a deleted server's backups only a few days; a dump survives that |
| Bronze source files | Blob LRS, versioning on | **GRS** (copy in a second region) + the Mac copy | they are what the whole rebuild starts from |
| Curation decisions | `data/curation/replay.json` in GitHub | **re-export after every curating session** | the replay file is the record of BJ's judgement |
| Owner/member data (when it exists) | in Postgres | covered by PITR + dumps; **not rebuildable**, so this is where backups matter most | |
| Code, Terraform | GitHub; Terraform state in Blob | versioning on the state container | |
| Secrets | Key Vault, 90-day soft delete | good | |

**Targets:** lose at most 5 minutes of data (point-in-time restore), back online within 4 hours.
**Restore drill:** once a quarter, restore last night's backup into a scratch server and open the site against it.

## 5. Maintenance window

| What | When | How |
|---|---|---|
| Azure database patching | **Sundays 02:00–03:00 US Eastern** (custom maintenance window on the server) | Azure patches inside it; a short blip at most |
| Site releases | any evening; Container Apps switches to the new version with no downtime | roll back = switch to the previous revision |
| Data loads (monthly USCG, broker refresh) | first Sunday of the month, after the database window | dry run, check counts, then commit |
| Planned longer work | announced on the site a week ahead | a one-line notice at the top of every page |

## 6. Legal pages to draft (for lawyer review)
| Page | Covers |
|---|---|
| Terms of Service | what a dossier is and isn't; sources and accuracy; no reliance for purchase decisions without a survey; acceptable use; no scraping of Nala |
| Privacy Policy | what we keep (email, purchases via Stripe), what we never keep (card data, owner names), cookies (none for tracking), deletion requests |
| Refund policy | dossiers are digital and non-refundable once opened; never charged for a sparse dossier (decision 74); errors corrected |
| Disclaimer | not a survey, appraisal, legal, financial or insurance advice |
| Credits & copyright | image credits (credits.csv), data sources, Telltale Boats link, Wikipedia/Lloyd's citations |
| Corrections | how anyone can report an error in a dossier (no outreach from us; they come to us) |
