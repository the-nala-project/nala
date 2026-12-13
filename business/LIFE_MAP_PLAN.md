# The life map: the next big feature (BJ, Dec 12 2026)

"The trackers show dots; we'd show her story."
Mock-up: `business/mockups/life_map_actaea.html` (ACTAEA, Bermuda 40, 1970; facts from our own database).

## What it is
One page per boat: a map and her story beside it, in date order, with a Play button. It replaces the AIS-only voyages page.
Page name (proposed): **"Where has she been?"** in place of "Where in the world…", with "US waters so far" beside the AIS part.

## What we hold (live, Dec 12 2026)
| Her story | On file | What is missing |
|---|---|---|
| Where she was built | builder known by class | a checked town for each building yard, with years where a builder moved |
| Home port | 11,844 boats | map positions for the towns; only one Coast Guard list is loaded, so today's port only, no history |
| Races | 49 boat-to-race links | start and finish places for each race; more results |
| AIS | 906 boats shown (3,405 have an MMSI) | US receivers only; more days to load |
| Her films | 24 | where each was filmed, only when the film says so |
| For-sale listings | 362 boats have a location on file | check that each is really a listing place and date |
| Stops her owner adds | none | a new form |

## Releases, one at a time
1. **Her story page.** Built, home port, races, AIS and films, for every boat with at least two of them. New name. No new data sources.
   Needs: yard towns, port positions, race start and finish places.
2. **For-sale places**, after the 362 are checked.
3. **Stops her owner adds**: place, date, a line of text, a photo. Waits on proof of ownership.
4. **More AIS**: more NOAA days; then AISHub (needs our own receiver) or aisstream.io (free live feed, no history; read its terms first, BJ signs up).
5. **Coast Guard list kept each time it comes out**, so changes of home port build up into a history.

## Rules
- Never an owner's name. Owner-added stops appear only as the owner chooses.
- Every entry carries its source. A doubtful one goes pending, off the page.
- Race lines join start and finish and say so; they are not her track.
- Nothing now on the voyages page is lost: every boat and every AIS stop stays.
- A boat with little on file gets a short page that says what we know, and invites her owner to add to it.
- Distances in nautical miles.

## First boats to show off
- **ACTAEA**: ten ocean races and her summer 2026 cruise.
- **GOLDEN EYE** (Sou'wester 42, 1996): Maine, the Hudson, Oswego, the Welland Canal and on to Lake Huron in 2026, plus a film.

## Check before building
- Place names in the mock-up (Plum Gut, near Oxford, and so on) were read off rounded AIS positions. The real page needs a place-name list.
- The 1970 Southwest Harbor yard town, against a source, along with the other yards.

## Where it stands (Dec 12 2026)

- BJ: the free page shows races as event and year only. Places and divisions stay in the dossier.
- Release 1 is built and tested, not live: `data/curation/next_site_release_story_page.patch`. It goes out with the fleet page split, on BJ's word.
- 10,505 of the 11,209 boats with a home port get a pin. The rest show the port without one (`tools/port_places.py`).
