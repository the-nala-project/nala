# Rust tutor save point (Nov 26, 2026)

Say "resume tutor from save point" in a new session to pick up here.

## Who and how
- BJ = Bernard ("Cypher"); tutor = "Agent Smith". Teaching only: no Nala feature work, no edits under code/collector/src, db/ or docs, no commits.
- Explain in PL/SQL terms. His cheat sheet: code/RUST_FOR_PLSQL.md (append only when he says so).
- PACE: fast. Answer first, short tables, at most one tiny exercise. He said he "feels like a chimp at the keyboard, bananas not coming fast enough".
- He LOVED the block diagram with code beside it: nala_map.html in this folder. Use that format again.

## Done
| Lesson | Key points |
|---|---|
| 1. admit.rs review | const fixed array `[&str; 3]`; enum with data `Exempt(String)`; `match` as an expression (CASE expression); `.iter().any(\|e\| ...)` = EXISTS; `eq_ignore_ascii_case` = UPPER()=UPPER(); guard `_ if exempt`; arm order: first match wins (swapping arms makes Morris 26 ft FAIL); tests: `#[cfg(test)]`, `assert_eq!` vs `matches!`; exhaustive match forced the Exempt arm in main.rs |
| Map | 12-block pipeline: 1-6 collector running, 7-10 SQL written not applied, 11-12 planned |

Results on Nov 26: cargo test 8/8 passed; parse --summary 30 PASS / 6 EXEMPT / 1 FAIL (Island Packet 29).

## Open
- RESUME HERE (BJ asked, Nov 26): lesson 2 ownership/borrowing was taught (& = IN, &mut = IN OUT NOCOPY, no & = hand over; E0507 when & removed from `match &l.make`; `.to_string()` makes an owned copy). Quick recap, then Option/Result and `?` with listing.rs.
- Exercise code/exercises/arm_order.rs (type it, swap arms). Optional; he may skip.
- Bonus question for the dev session: a Morris with NO LOA comes out EXEMPT, not REVIEW. Is that wanted?

## Reminders
- iPhone app idea is sidelined (Nov 26): remind BJ once the main Nala work (API / report page) is further along. See memory iphone-app-sidelined.
- Progress Nov 26: lessons 3 (Option/Result/?), 4 (selectors/scraper) and 5 (JSON-LD/serde) done. text_at narration drill is open. Next: async + reqwest (fetch.rs).
- BJ goal: Mercor gig, narrating real dev tasks; add a narration drill to each lesson.

- Open project (Nov 26): buy yachtpedigree.com + yacht-pedigree.com (BJ to do); infra_draft/ (private DB behind web tier) waiting for the dev session.

- Nov 27 design work (BJ-driven, system design): DOSSIER_SPEC.md v0.2 in the side-session notes folder (Hull Dossier sold, Class Profile free for registered users, N1-N12 incl. give-to-get yard reports + 13-group job catalog); diagram dossier_blocks.html here. Handed to the dev session. Tutorial resumes at lesson 7: sqlx + PostgreSQL (lesson 6 async/fetch.rs done; its &mut self drill is open).

- Late Nov 27: owner job report mockup v3 (owner_job_report.html here: header, 13-group job checklist, boat bucks, optional 100-char story per job) + N13 insurance/finance idea; all sent to the dev session. Spec: DOSSIER_SPEC.md (v0.2 + additions) in the side-session notes folder. tfplan cleanup request sent to the dev session.
- NEXT when BJ returns: lesson 7 sqlx + PostgreSQL (or more design if he steers).

## Curriculum (next first)
1. Rust basics: ownership and borrowing `&` (started Nov 26), Option/Result, `?`, closures, iterators
2. HTML + CSS selectors + scraper (bronze_local/hinckleybrokerage.com, read-only)
3. JSON / serde / JSON-LD
4. async + reqwest + polite fetching (fetch.rs)
5. sqlx + PostgreSQL (read db/migrations; never apply)
6. axum + htmx (curator console)
