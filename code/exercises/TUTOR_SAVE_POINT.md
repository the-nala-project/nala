# Rust tutor save point (Nov 27, 2026)

Say "resume tutor from save point" to pick up here.

## How
- BJ = Bernard ("Cypher"); tutor = "Agent Smith". Teaching + design help only: no edits under code/collector/src, code/console/src, db/, infra/ or docs; no commits; never post or send.
- PL/SQL terms, fast, answer first, short tables, at most one tiny optional exercise + a narration drill (Mercor-style). No flattery; lean sessions.
- Visuals: block diagram with code beside it (nala_map.html format). Inline widgets may not show for BJ, so save as .html here and send the file.

## Done
- Lessons 1-6: admit.rs (const array, enum with data, match/guards/arm order, tests); borrowing (& = IN, &mut = IN OUT NOCOPY); Option/Result/? (number(), text_at()); CSS selectors + scraper (label_pairs = cursor loop over XPath); JSON-LD + serde (text_at = JSON_VALUE); async/reqwest (Polite = package with state).
- Lesson 7 (Nov 27): sqlx in db.rs: DATABASE_URL + PgPoolOptions (pool of 1), pool.begin() = transaction, $1 binds = :1 binds, fetch_optional = SELECT INTO without NO_DATA_FOUND, INSERT ... RETURNING + fetch_one, execute = plain DML, &mut *tx = same session, --commit vs rollback = dry run.
- Open drills: text_at narration; why get() takes &mut self; why source() checks with fetch_optional first (idempotent load).
- Manifest header walk-through (manifest.jsonl written in main.rs fetch, read in db.rs saved_pages()).
- Config-vs-secrets answer; tfplan-in-git finding sent to the dev session.

## Design work handed to the dev session (all in the side-session notes folder)
- DOSSIER_SPEC.md v0.2 + additions: Hull Dossier (sold), Class Profile (free for registered users, no card), Architect Profile; blocks N1-N13 (N12 give-to-get yard reports with the 13-group job catalog, boat bucks, optional 100-char stories; N13 insurance/finance directory).
- Mockups here: owner_job_report.html (v3), dossier_blocks.html, nala_map.html (stale), infra_draft/.

## Other open items
- Launch posts + resume entry: ~/certification_path/Nala_prod_writeup_2026-11-27.md, ON HOLD until the site is live and BJ confirms it works (memory nala-launch-posts).
- iPhone app sidelined (memory iphone-app-sidelined).
- Morris with no LOA comes out EXEMPT, not REVIEW: question for the dev session.

## Next
Lesson 8: axum + htmx (code/console, the public web app going live). Then the iPhone reminder once the site works.
