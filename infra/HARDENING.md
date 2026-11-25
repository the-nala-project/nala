# Hardening addendum (for any deployment beyond POC/dev)

Status (Nov 25, 2026, Bernard): the current environment is a **proof of concept / dev**.
- Cross-region latency (DB in Central US, the rest in East US 2) is **accepted**.
- The current security model (public endpoints + firewall + Entra RBAC) is **accepted for POC**.

A real deployment goes either into a **pre-hardened corporate landing zone** (which supplies most of the below) or applies these steps first.

## Network
- Put PostgreSQL, Storage and Key Vault behind **private endpoints** in `snet-pe`, with private DNS zones; set `public_network_access_enabled = false` on all three.
- Remove the home-IP firewall rule; reach the environment through **VPN (point-to-site or site-to-site), Bastion, or a jump host**.
- Add **NSGs** on `snet-apps` and `snet-pe` (deny by default; allow only app → DB 5432 and app → storage/KV 443).
- Co-locate everything in **one region** (or pair regions deliberately for DR); remove the dev region split.
- Route outbound app traffic through an **egress firewall / NAT gateway** with an allow-list (LLM endpoint, source sites).

## Identity and access
- **Disable PostgreSQL password auth**; Entra only. Agents and apps use **managed identities**, mapped to least-privilege DB roles (agents write bronze/silver only; curator console decides; apps read gold only).
- Use **Entra groups**, not individual users, for admin roles; require **PIM (just-in-time)** elevation for Owner/Contributor.
- Wire CI with **GitHub OIDC** (runbook §6), scoped to the resource groups, not the whole subscription; protect `apply` with required reviewers (GitHub Team/Enterprise environments).
- **Break-glass account** documented, monitored, credentials in Key Vault with access alerts.

## Data protection
- Key Vault: **purge protection on**, soft delete 90 days, RBAC only, and diagnostic logs on.
- Storage: **immutability policy** (time-based retention) on `bronze`, GRS/ZRS replication, versioning kept, soft delete ≥30 days.
- PostgreSQL:
  - **Geo-redundant backups**, backup retention 35 days.
  - **High availability (zone-redundant)** on a General Purpose SKU.
  - Customer-managed keys (CMK) if policy requires.
- TLS 1.2+ enforced everywhere (already on); consider requiring TLS 1.3 for PostgreSQL.

## Monitoring and audit
- **Log Analytics workspace** with diagnostic settings on PostgreSQL (incl. pgaudit), Key Vault, Storage, and the activity log; set a daily ingestion cap.
- **Microsoft Defender for Cloud** plans for Storage, Key Vault and open-source relational databases.
- Alerts:
  - Failed sign-ins.
  - Firewall/network rule changes.
  - Key Vault secret reads.
  - Budget thresholds.
  - DB CPU/storage.

## Governance
- **Azure Policy** baseline:
  - Allowed regions.
  - Require tags.
  - Deny public network access.
  - Require diagnostic settings.
- **Resource locks** (CanNotDelete) on state storage, Key Vault and the database.
- Bring the **budget under Terraform**; separate subscriptions for dev / prod.
- Terraform:
  - Factor into **modules**.
  - One state file per environment.
  - State storage with private endpoint and lock.
  - `terraform plan` reviewed in PRs.
  - Drift detection on a schedule.

## Application and data
- Secrets only in Key Vault, referenced by managed identity; no keys in app settings.
- Row-level or schema-level separation of private owner data; the ≥5-observation aggregate rule enforced in SQL views, not just the app.
- Regular **restore tests** of PostgreSQL backups; documented RPO/RTO.
