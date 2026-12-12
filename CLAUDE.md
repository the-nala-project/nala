# Standing rules (BJ). Mandatory, every session, no exceptions

1. **Every mutation of the live environment has a complete backup of the ENTIRE environment after it** (BJ, Dec 3 2026; Dec 9 2026: no backup before, only after).
   Deploys, pushes, Terraform, Azure changes, migrations, data loads, SQL writes, the curator console: all of them, however small.
   - Change live ONLY through `infra/envs/live/mutate.sh <command>` or a script in `infra/envs/live` (they call it themselves).
   - The "after" backup is taken even when the change fails. Azure's 35-day point-in-time restore covers the moment before.
   - Enforced three ways: the scripts, the database connection (`admin_url` opens live READ-ONLY outside mutate.sh), and the hook
     `.claude/hooks/live_guard.py`. Never go around them, weaken them, or reuse an older backup. New live script: add `mutate_guard "$@"`;
     `infra/envs/live/guard_check.sh` must pass.
   - Done means: the after "BACKUP COMPLETE" line was seen and reported to BJ. Never delete a backup without BJ's yes.
     The one standing yes (BJ Dec 12 2026): `tools/roll_backups.py --auto` after a backup. Majors are kept for good in archive/, plus the newest 10,
     the last of each day for 14 days and the last of each month. Anything else, or more than 3 in one run: show BJ the list first.
2. No push, image build or live change without BJ's word.
3. Nothing drops off a public page unless BJ saw the list and said yes.
4. Never wipe, reload, refresh or replay data without BJ's exact permission. Releases are `POINT=1`.
5. Read SAVEPOINT.md first. After a release: savepoint and commit.

Not covered by the Mac's guard: the weekly scraper job in Azure, changes made by hand in the Azure/Cloudflare/Stripe websites, and
what visitors do on the site (sign-ins, purchases). Azure's own 35-day point-in-time restore covers the database for those.
