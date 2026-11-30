# Class journal (BJ, Nov 30 2026)

Owners and sailors share, per class: **regattas and events** (date, place, results), **stories and cruises**, and **yard and
service tips** (which yard, where, what work, cost range, when). These owners pay yards rather than doing the work themselves,
so tips are about who did good work and what it cost, not DIY. Yard tips also build the class's maintenance and yard figures
that the Owner membership promises (MEMBERSHIP.md).

Decisions (BJ approved 1-5):
1. **Who posts:** anyone with a free account and a proved email (one-time sign-in link, no passwords). Owner badge later.
2. **Moderation:** every post waits in the curator console's **Journal** tab until BJ approves it; a rejection reason is shown
   to the poster. Protects against spam and defamation (yard reviews must be factual).
3. **Owner names:** posters appear under a display name they choose; email never shown; no person is linked to a boat.
4. **Three post types**, each with its own fields (migration 42, `member.journal_post`).
5. **Where:** the full journal at the foot of each Class Profile; the latest three on each boat's dossier.

Built: migration 42; `code/console/src/journal.rs`; terms and privacy updated (journal rules, sign-in cookie).
Staging: `infra/envs/live/stage.sh` (database `nala_stage`; sign-in link shown on the page). 24-step end-to-end test passed Nov 30.

Before it goes live:
- **Email service** for sign-in links (e.g. Azure Communication Services Email, or Resend / Postmark), which needs DNS records
  for yachtpedigree.com in Cloudflare (BJ). Until then the live site says "Sign-in opens soon" and never fakes a sent link.
- Apply migration 42 to live (`up.sh` runs migrations), then deploy the image, both when BJ says push.

Next release (with the database photo storage parked on branch next/images, migration 45):
- **Member photo uploads (BJ Nov 30):** a signed-in member uploads photos of their own boat from its dossier page (credit + "these are
  mine to share" confirmation, size limits, image files only). Each waits in the curator console like journal posts; once BJ approves,
  it joins that boat's gallery under the class header. BJ's curated class photos (add_images.sh) come first.
- Then: photos on stories (upload, storage, BJ approval of each image), Owner badge (`member.owned_boat` verified),
email when a post is approved.
