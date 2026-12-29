# Demo: DEV database to mission critical on Azure PaaS
Follows BJ's 7 steps. Nothing is built yet. Prices: Azure public list, Central US, read Dec 3 2026; ~ = estimate.

**Management's requirements:** budget $8,000/month; lose at most 4 h of work (RPO); down at most 6 h (RTO); 30 users at once; 90% of queries under 3 minutes.

**Starting point:** PostgreSQL 16, B1ms (1 vCore, 2 GB), 64 GB disk (P6, 240 IOPS), 7-day backup. Azure takes daily snapshots plus continuous logs, not a weekly full: correct this in the talk.
**Ready around it:** Blob Storage (`exports`, `restore`), Backup vault, Key Vault, managed identities with their roles, all in `rg-dba-demo`.

## Before the audience
1. Build: `infra/envs/live/mutate.sh bash infra/envs/demo/up.sh`
2. Portal: scale to D4ds_v5, then `bash infra/envs/demo/load.sh` (loading on B1ms would use up its CPU credits), then scale back to B1ms. Portal: add the password to Key Vault.
3. Rehearse every step once. The load and the first baseline can take a couple of hours.

## The demo
**1. pgAdmin4 (LOOKUP): baseline.** Run `3_poor` and `4_poor` (CPU) and `5_disk` (disk): 1, 5, 10, 30 copies. `bench.sh` starts the copies and records p90 in `results.csv`; pgAdmin shows the sessions, waits and EXPLAIN (or run it in several pgAdmin tabs).

**2. Azure Portal (LOOKUP): review.** Compute + storage, Metrics (CPU percent, CPU credits remaining, Disk IOPS consumed percent, Read IOPS, Memory), Backup and restore at 7 days.

**3. Azure Portal (MODIFY): backup and maintenance.**
- Retention 7 to 35 days; maintenance window Sunday 03:00.
- Backup vault: weekly policy, assign the server, run a backup now, restore it to the `restore` blob container as files.
- Point-in-time restore to a new server: time it. That number is the RTO evidence.
- Retention is not RPO. RPO: continuous log backup, minutes. RTO: the timed restore, and the standby in step 5. Vault backups are weekly: long-term keeping, not RPO.
- Blob: from the database, `azure_storage` extension with the server's managed identity; list and export to `exports`.

**4. Azure Portal (CREATE): alerts.** Action group (email), then: CPU > 80% for 10 min; Disk IOPS consumed > 90%; storage > 80%; active connections > 80% of the limit; Is database alive < 1; Resource Health. Diagnostic settings to a Log Analytics workspace; Query Store on (feeds step 7). Run step 1 again so an alert fires.

**5. Azure Portal (MODIFY): scale, 3 times, bench after each.**

| Stage | Size | RAM | VM IOPS cap | Disk | Expect |
|---|---|---|---|---|---|
| Start | B1ms, 1 vCore | 2 GB | 640 | P6 240 | CPU 100%, poor queries pile up |
| Scale 1 | D2ds_v5, 2 | 8 GB | 3,750 | P6 | CPU queries faster, disk query much less |
| Scale 2 | D4ds_v5, 4 | 16 GB | 6,400 | P6 | CPU faster again; disk query flat: **bottleneck moved to disk** |
| Scale 3 | D4ds_v5, same CPU | 16 GB | 6,400 | raise the performance tier (P6 to P30, 5,000 IOPS) | disk query drops, no CPU added |
| Production | E16ds_v5 plus zone-redundant standby | 128 GB | 25,600 | as needed | meets 30 users |

Why disk: `bronze.ais_big` is 21 GB, larger than memory through 16 GB. Evidence: CPU low, IOPS at 100%, wait event `IO / DataFileRead`.
**Burst warning:** small premium disks burst above their 240 IOPS for a while, so early runs look better than the limit. Run the disk query until the IOPS graph settles, then record.
Compute scaling restarts the server: say so, it is a maintenance-window job.

**6. pgAdmin4 (LOOKUP): re-run.** Same copies. Then the tuned `1_good`, `2_good` at 30 copies. Show four numbers: untuned small, untuned large, tuned small, tuned large.

**7. Azure Portal (LOOKUP): verify.** Metrics steady, Query Performance Insight top queries, alerts closed, forced failover timed.

## Results (fill from results.csv)
| Stage | 3_poor p90 x1 / x30 | 4_poor p90 x1 / x30 | 5_disk p90 x1 / x30 | CPU % | IOPS % |
|---|---|---|---|---|---|
| B1ms | | | | | |
| D2 | | | | | |
| D4 | | | | | |
| D4 + disk tier | | | | | |
| E16 + standby | | | | | |
| Tuned SQL on D2 | | | | | |

## Cost
- Demo: ~$25 to $35 (mostly E16 with standby, $4.61/h for about 4 h). Left on at that size: about $111 a day. Delete the same day.
- Production: ~$5,220/month: E16 $1,682, standby $1,682, replica East US 2 $1,460, storage/backup/monitoring ~$400. Leaves ~$2,780 of $8,000. A 5,000+ IOPS disk may add to the ~$400.

## Tear down
Remove the server from the Backup vault first, then delete `rg-dba-demo`, on BJ's word and through mutate.sh.
