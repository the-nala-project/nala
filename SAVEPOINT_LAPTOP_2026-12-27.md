# Laptop savepoint, Dec 27 2026, 8 PM Eastern

Development moves to the Mac mini from here. Fold this into SAVEPOINT.md there. This branch sits on top of next/sell (9837ce0). It adds drafts only: no code changed and nothing was released.

This replaces the Google Doc savepoint of the same date, which was written before the mini's work today was seen.

## First: Azure is NOT on the low-cost settings yet

main.tf says B_Standard_B1ms (b5bdc01), but Azure itself, read Dec 27 about 8 PM Eastern, still shows:

- Database psql-nala-live-20da7d: Standard_B2s, running
- ca-web-nala-live: no minimum set, maximum 2 copies
- job-scrape-nala-live: every 30 minutes

BJ approved Standard_B1ms, one always-on web copy, and the data job on manual. From the project folder on the mini, with the SSD plugged in:

```
infra/envs/live/mutate.sh bash -c 'az postgres flexible-server update -g rg-nala-live -n psql-nala-live-20da7d --sku-name Standard_B1ms --tier Burstable --yes && az containerapp update -g rg-nala-live -n ca-web-nala-live --min-replicas 1 --max-replicas 1'
```

Not tested from the laptop. Check that no release or load is running first: the site drops out briefly while the size changes. Finished means "BACKUP COMPLETE". Then read the size back from Azure, switch the data job to manual, and match the web and job settings in Terraform.

## Drafts on this branch

- outreach/2026-12-25_boat_stories.md: Bristol 38.8 page, Swan 41 and Tartan 41 replies, Hinckley, Morris and Sabre posts
- outreach/2026-12-25_facebook_thread_swan41_tartan41.md: the full Facebook thread behind those replies
- outreach/2026-12-27_refit_article.md: refit article and sail area notes

## Still to do

- Bristol 38.8 page: dec27.sh already checks for the Bristol class and its video (AFxtxsrLWpA). Use the draft here.
- Owner stories for Swan 41 and Tartan 41.
- Refit article: BJ to say whether it is a Facebook post or a page.

Little Harbor 58 and Sabre 38 are being handled on the mini (dec27.sh). The laptop did not check whether that script has run on live.
