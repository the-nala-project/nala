# Membership, sign-in and paid access (draft v0.1, BJ Nov 27, 2026)

BJ: "non-paying members who can look at general things like class or architects and then pay 1 or 3 pack fees to get dossier
on 1 boat or subscribe if they have a boat for say 3 dollars and then can get all info on the class including maint data,
and if he adds his maint data he gets ...?"

Builds on PRICING.md (decision 44), MEMBER_FLOWS.md, DOSSIER_SPEC N10/N12, RESTORATION_COST_MODEL §3.

## Tiers
| Tier | Who | Pays | Sees |
|---|---|---|---|
| Visitor | anyone | nothing | landing page, sample dossier, list of classes |
| Member (free) | signed up, email verified, no card | nothing | Class Profiles, naval architect profiles, public fleet facts |
| Dossier pack | any member | 1 dossier or 3 dossiers (credits, used when they choose) | full Hull Dossier for each boat unlocked, kept for good |
| Owner | member who registers their boat | small monthly fee (BJ: ~$3) | everything on their class: full maintenance and yard aggregates, price trend, equipment, all hull dossiers of the class? (BJ to decide), their own boat's private log |
| Contributor (owner who adds maintenance records) | owner | same fee | the give-to-get rewards below |

## Give-to-get: what an owner gets for adding maintenance records (BJ chose 1, 2 and 4: decision 73, migration 34)
1. Unlocks the yard and job-cost benchmarks across all classes (N12), not only their own class.
2. Dossier credits: e.g. one free dossier per N verified job reports.
3. Fee waived or reduced while they keep contributing (e.g. a month free per verified report).
4. "Owner-verified history" on their boat's dossier, their choice to show it, which helps resale value.
5. Maintenance reminders (rigging age, keel bolts, survey due) from their own log.

## Sign-in (recommendation)
Do not build our own password store. Use a managed identity service (Azure Entra External ID: email + password, passkeys,
Google/Apple, 2-factor; free tier covers early growth). Nala keeps only the service's member id, email and what they bought.
If BJ prefers our own: passwords stored only as Argon2id hashes, never in plain text, plus email verification and lockout.

## Payments
Stripe Checkout for packs and subscriptions. Nala never stores card data (standing rule); only Stripe customer and payment ids.

## Database (new schema `member`, kept apart from boat data; owners are never named in boat records)
| Table | Holds |
|---|---|
| member.account | member id, sign-in service id, email, display name (optional), status, created |
| member.product | product code (dossier_1, dossier_3, owner_monthly), what it grants; prices live in Stripe |
| member.purchase | member, product, Stripe ids, date, refund status |
| member.entitlement | member, kind (dossier credit / dossier unlocked for hull X / owner access to class Y), credits left, valid until |
| member.boat | member <-> hull they own, verification status (owner says / document checked) |
| member.contribution | link from a member to their maintenance / job reports (N10/N12), private or shared |
| member.access_log | who opened which dossier, staff access to private entries |

## Open for BJ
- Does decision 44 still hold (a one-boat Pedigree Search with no sign-up, guest checkout)? Or is sign-up now required?
- Prices: 1-pack, 3-pack, owner monthly (~$3).
- Does the owner fee include every hull dossier in their class, or only class-level data?
- ~~Which give-to-get rewards~~: 1, 2 and 4 (decision 73).

## Classic Buyer's Guide (wizard) (BJ, Nov 27)
A short questionnaire that points a buyer to the classes that suit them, each answer explained, each result linking to its
Class Profile. Free for members: it is the front door to dossier purchases.

| Question (plain, a little wry) | What it filters on | Data we have? |
|---|---|---|
| How do you feel about varnish? (love it / some / none) | brightwork, wood vs glass hull, teak decks | hull_material yes; brightwork, teak deck: no (design attribute) |
| Who sails with you, and do they need a real galley and a hot shower? (good sport / needs comfort) | galley, heads, headroom, cockpit comfort | no (design attribute) |
| Sugar-scoop / open transom a must, a no, or don't care? | transom style | no (design attribute) |
| Where do you sail? (thin water / coastal / offshore) | draft, centreboard, comfort ratio, D/L | draft yes; centreboard partly; ratios need LWL + sail area |
| Who handles the boat? (singlehanded / couple / crew) | length, displacement, rig | yes |
| Race, cruise or both? | rating history, rig | partly (races are N6) |
| All-in budget to get her sailing (price + first-year work) | asking prices, cost model | asking yes; refit costs later (N12) |
| Sloop, cutter, yawl or ketch? | rig | partly |

Needs: a small set of design attributes curated per class (transom, brightwork level, galley/heads, headroom, rig options),
sourced from brochures and class data. The wizard ranks classes, says why ("shoal draft for the Chesapeake; little
varnish"), and offers "track this class" or "buy a dossier on one of these hulls".
