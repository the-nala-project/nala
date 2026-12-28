# Standing rules (BJ). Mandatory, every session, no exceptions

1. **Backups: major point releases, and before anything destructive** (BJ, Dec 14 2026; replaces "a complete backup after every change").
   - Major point release (typically 4-5 different changes together): one complete backup of the ENTIRE environment after it. Done means the "BACKUP COMPLETE" line was seen and reported to BJ.
   - Between majors (BJ, Dec 15 2026): back up only the unit affected, the rest of the environment is left intact. A small page or code
     change goes out with `infra/envs/live/quick.sh [/page ...]`: it saves the code and the version that was live, and refuses anything
     that touches the database, the scraper or Azure. `release.sh` is for majors.
   - Potentially destructive change (deletes, drops, overwrites, merges, schema changes that remove or rewrite data, database resize or
     restore, Terraform replace/destroy): FLAG it to BJ first, and take a complete backup BEFORE it. In doubt = destructive.
   - Small changes that only add or hide (boat loads, links, notes, films): no backup of their own. The next release backup covers them;
     Azure's 35-day point-in-time restore covers the time between.
   - Change live ONLY through `infra/envs/live/mutate.sh <command>` or a script in `infra/envs/live` (they call it themselves).
     Enforced by the scripts, the database connection (`admin_url` opens live READ-ONLY outside mutate.sh), and the hook
     `.claude/hooks/live_guard.py`. Never go around them. New live script: add `mutate_guard "$@"`; `infra/envs/live/guard_check.sh` must pass.
   - `mutate.sh` does this itself (Dec 14 2026): small data loads get none, releases and anything unrecognised get one after, and anything that
     looks destructive is refused until BJ has been told and `BEFORE=1` is set. `PLAN=1 mutate.sh <command>` shows which.
   - Never delete a backup without BJ's yes.
     The one standing yes (BJ Dec 12 2026; Dec 27 2026: plain rolling): `tools/roll_backups.py --auto` after a backup. Majors are kept for good
     in archive/, plus the newest 10; as a new backup is made, the oldest one goes. Anything else, or more than 3 in one run: show BJ the list first.
2. No image build or live change without BJ's word. Commits are pushed to GitHub automatically (BJ, Dec 27 2026): `.githooks/post-commit`,
   turned on once per machine with `git config core.hooksPath .githooks`. Work never stays on one machine only.
3. Nothing drops off a public page unless BJ saw the list and said yes.
4. Never wipe, reload, refresh or replay data without BJ's exact permission. Releases are `POINT=1`.
5. Read SAVEPOINT.md first. After a release: savepoint and commit.

Not covered by the Mac's guard: the weekly scraper job in Azure, changes made by hand in the Azure/Cloudflare/Stripe websites, and
what visitors do on the site (sign-ins, purchases). Azure's own 35-day point-in-time restore covers the database for those.
