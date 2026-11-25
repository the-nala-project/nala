# Azure account (NALA / Yacht Provenance cloud platform)

**No passwords, keys or connection strings in this file or anywhere in the repo.** Sign-in is Bernard's (browser / Azure CLI login). App secrets go in Azure Key Vault or a local `.env` that is git-ignored.

Recorded 2026-11-24 from the Azure portal.

| Item | Value |
|---|---|
| Sign-in | Bernard's Microsoft account on the bjl_sailor Yahoo address (private, don't share) |
| Directory (tenant) | Default Directory (bjlsailoryahoo.onmicrosoft.com) |
| Subscription | Azure subscription 1 |
| Subscription ID | 19d1777b-c39c-4404-a944-909fe23d33c9 |
| Plan | Azure Plan (free account) |
| My role | Owner |
| Status | Active |
| Free credit | **$186.57 left, expires 2026-11-27** (30-day $200 credit) |
| After 11/27 | Upgrade to pay-as-you-go to keep the 12-month free services; set a budget alert first ($10–20) |
| Budget | **monthly-20**: $20/month, created 2026-11-24; email alerts to blachance99@gmail.com at 80% actual ($16) and 100% forecast ($20). Evaluation starts within a few hours |
| Upgrade | **Done by Bernard by 2026-11-25** (portal showed "Get started with your upgraded account"); pay-as-you-go, Basic support $0. Subscription Active, Azure Plan. Spend to date $8.73 |
| Azure CLI | Not installed on the Mac yet (`brew install azure-cli`, then `az login`) |

## Existing resources (from earlier tests, not part of NALA)
Seen in cost breakdown: `azureora` VM (public IP `azureora-ip`, OS disk), `azuretest777`, 2 virtual networks, 2 network security groups, 5 SSH public keys. About $8.70 spent so far.
**DONE 2026-11-24:** deleted resource groups azureora_group, azureoratst_group, azuretest777_group (public IP, NIC, NSGs, vnets, SSH key entries) with Bernard's OK. Only NetworkWatcherRG (auto-created, free) remains.

## Planned NALA services (PostgreSQL confirmed 2026-11-24, decision 21)
| Need | Service | Free-tier note |
|---|---|---|
| Database | Azure Database for PostgreSQL Flexible Server (pgvector, DiskANN, azure_ai, Apache AGE) | 12 months: 750 hrs/month B1MS + 32 GB storage + 32 GB backup |
| Media files | Azure Blob Storage | Free allowance in 12-month offer |
| LLM / embeddings / agents | Azure OpenAI | Pay per use; small at demo scale |
| Photo similarity, OCR | Azure AI Vision | Free tier |
| Video transcripts | Azure AI Speech | Free tier |
| Secrets | Azure Key Vault | Low cost |

Naming: resource group `rg-nala-dev`, region **East US 2** (East US is restricted for new PostgreSQL servers on this subscription, checked Nov 25), suffix `csn8` (e.g. `psql-nala-dev-csn8`). Everything is built by Terraform (infra/).

## Built Nov 25, 2026 (Terraform, infra/)
| Resource | Name | Region |
|---|---|---|
| State store | rg-nala-tfstate / nalatfstatecsn8 (container tfstate) | East US 2 |
| Resource group | rg-nala-dev | East US 2 |
| Network | vnet-nala-dev (10.40.0.0/16): snet-apps, snet-pe | East US 2 |
| Key Vault | kv-nala-dev-csn8 (secret pg-admin-password; break-glass login `nalaadmin`) | East US 2 |
| Storage | stnaladevcsn8 (bronze, exports; Entra-only) | East US 2 |
| **PostgreSQL** | **psql-nala-dev-csn8-cus.postgres.database.azure.com**, PG 16.15, B1ms, 32 GB, db `nala`, zone 1 | **Central US** (East US / East US 2 refused the free size) |

Firewall: 47.198.227.221 only. Sign-in: your Microsoft account via `az account get-access-token --resource-type oss-rdbms`.
