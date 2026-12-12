# Owner screens 1 and 2: plan (Dec 12 2026, draft, nothing built)

BJ: "case 1 and 2 top priority". Builders later, brokers skipped. Every change waits for BJ; the owner's name is never shown.

## What is there already
- Email sign-in (`journal.rs`), "this is my boat" (`myboat.rs`, /dossier/<hull>/mine), photo upload (`photos.rs`).
- `member.owned_boat.verification` already has `owner_says` and `document_checked`; nothing sets the second one yet.
- The curator editor (`entry.rs`): `set` retires the old fact and adds the new one; `create` checks for duplicates; `flags` checks size and odd values.
- The public site's login can read boat data but cannot write facts (`infra/envs/live/app_grants.sql`). Suggestions therefore go in a
  `member` table, and only the curator console turns them into facts.

## To watch
- The public site's login can UPDATE every `member` table, `verification` included. Take that right away for `verification` and for the decision
  columns of the new tables, so only the console can approve.
- A proof photo carries a name and address. It must NOT go in `bronze.image`, which the public site can read. Own table: the site may add, not read.
  It will also be inside the full backups.
- An accepted fact's source reads "her owner", never a name or email.

## Releases, one at a time
1. **Proof of ownership** (needs BJ's yes on what counts). Upload on the "my boat" page; console queue: approve or reject with a reason.
   Proposed proof: a photo of the Coast Guard document, or of the hull number on the transom; state registration also fine.
2. **Owner edits her boat** (proven owners only). Form shows today's values; only changed ones become suggestions, each with "how do you know?".
   Refits: system, year, what was done, yard. Equipment: maker, model. BJ accepts or rejects line by line.
   Accepted facts go through `entry::set`; refits become `system_refresh` facts and equipment `gear` facts, which the boat page already reads.
   Not editable by owners: class, builder, HIN, official number (they can send a note).
3. **Owner adds a missing boat.** Class picked from the list, name, year, HIN or official number, proof photo. Duplicate check first.
   Under 35 ft (with the named exceptions) is turned away politely. $200K rule: BJ judges it in the queue. Accepted boats go through `entry::create`.

Each needs a migration, an image build and a release, all on BJ's word.

## For BJ to decide
- What proof counts (above).
- Whether the proof photo is deleted once approved (it would remain in older backups), or kept private.
