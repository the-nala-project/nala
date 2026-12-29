# Sorting rules for 20,000+ hulls (BJ raised Dec 13 2026; APPROVED for building Dec 13 2026, built locally, not on live)
Why: hand curating will not scale. Most boats must sort correctly without BJ vetting them.

Measured Dec 13 2026 on the local copy with tools/check_sorting.sql: each sorted boat's class hidden, then guessed from boats of the same yard
with length and beam within 0.3 ft and build year within 4. 10,744 boats had the figures to test.
- Clear (3+ look-alikes, 95% agree): 9,776 boats (91%). Agrees with BJ's own decisions 716 of 720 (99.4%); with the rules' 9,048 of 9,056.
- Few look-alikes: 310, about 98%. Look-alikes disagree: 335, about 71%. No look-alikes: 323, no guess possible.
Caution: the earlier rules also used length and beam, so the test is partly checking itself. A hand-checked random sample is the real proof.

Waiting on live: 222 class links and 9,798 facts; nearly all the facts are broker-listing details on roughly 200 to 300 listings.

Plan: 1) clear = sorted automatically; 2) new group = one decision per class, not per boat; 3) disagree or failed check = exception list.
Checks: power vs sail, size and builder rules, yard location, number already used, year outside production run, contradiction of a BJ decision.
Sample: random 50 per load for BJ to look at; more than one wrong stops the load. Broker equipment stays marked as the broker's word, not vetted one by one.


## Built Dec 13 2026 (BJ: "Yes, build them"). Local only, not on live: needs his go
- `db/migrations/20261213000095_sorting_checks.sql`: `core.sort_check()` (verdict and reasons, reads only), `core.auto_sort()` (accepts waiting links
  of clear boats only, never changes an accepted link), `core.sort_sample()` (50 random boats for the curator; more than one wrong stops the load).
- Tested on the local copy: agrees with the curator on 808 of 814 boats he decided himself (99.3%). 9,930 boats on file are clear.
- Waiting boats: 41 sorted by itself, 376 wait on a class decision, about 215 need a look (197 are Tartan 37 with only 1 or 2 look-alikes so far).
- Found: 620 boats filed in two or three classes at once (accepted from the review queue, Nov 30 to Dec 3; nearly all power, such as Hatteras 65 / 66).
  Look-alikes settle 133 of them. The rest are a decision per pair of classes. Nothing changed; taking a boat off a class page needs his yes.
- Not in it yet: HIN maker codes (all still unconfirmed), automatic mainland China block, the power builder list.
