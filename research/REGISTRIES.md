# Vessel registries beyond the USCG (research, Nov 26, 2026)

BJ's ask: cast the net wider, like the USCG file: Canada, the Caribbean (BVI, Antigua, Grenada, Cayman, Bermuda…),
Mexico and the South American Gulf/Caribbean coast, and the European equivalents, for boats on our pedigree list.
Consolidate by region: **US · Canada · Caribbean/Mexico/Gulf South America · Europe**.

Rules that still apply: public data only, site-policy check before any automated access (decisions 33–35),
no outreach (decision 40), person names never stored, owner entities kept (decision 53).

## Verdicts (first pass: desk research only; each needs a site-policy check before use)

| Region | Registry | Public data? | How | First-pass verdict |
|---|---|---|---|---|
| US | USCG Merchant Vessels of the US | Yes, monthly bulk file | manual download | **in use** (decisions 53, 55) |
| Canada | Transport Canada: Canadian Register of Vessels | **Yes: open data CSV + API** (open.canada.ca, data.tc.gc.ca), Open Government Licence | bulk download | **GREEN candidate: next to build** |
| Canada | Pleasure Craft Licences (small boats) | No (not published) | none | out |
| Netherlands | Kadaster ships register (ownership) + ILT flag register | Public, but **paid extracts per vessel** | per vessel, on request | per-boat lookups only, when it matters |
| UK (Red Ensign) | UK Ship Register Part I / Part III | Open to inspection; **transcripts per vessel, for a fee**; no bulk | per vessel | per-boat only |
| Cayman (Red Ensign) | MACI / Cayman Islands Shipping Registry | Name check only; transcripts on request | none public | out for bulk |
| Bermuda (Red Ensign) | Bermuda Ship Registry (BSMA) | Register held; access via PATI request | formal request | out for bulk |
| BVI (Red Ensign) | VISR / VI Shipping & Maritime Authority | No public search found | none public | out for bulk |
| Antigua & Barbuda | ADOMS ship registry | No public list found | none public | out for bulk |
| Grenada | Grenada Ports Authority | **Closed (local) registry**: few yachts | none public | out |
| Mexico | Registro Público Marítimo Nacional (SEMAR) | No open data found | per act, on request | out for now |
| Colombia | DIMAR | asset register exists; not yet checked | ? | to check |
| **All flags** | **ITU MARS** (ship station radio database) | **Free public search**: name, call sign, MMSI, flag, ex-names | per vessel lookups | **strong cross-flag candidate**: needs terms + robots check |
| **All flags, historical** | Lloyd's Register of Yachts (printed annual volumes) | Archive copies (already a source: tag LRY-1980) | per volume | already in use; extend with more years |

## What this means

1. **Only the US and Canada publish bulk files.** The Caribbean "Red Ensign" registries (Cayman, Bermuda, BVI) and the
   Caribbean flags of convenience keep their registers private on purpose (privacy is part of what they sell).
2. **The cross-flag answer is ITU MARS.** Almost every cruising yacht has a VHF/DSC radio licence, so it is in the
   ITU database whatever its flag, with name, call sign, MMSI, flag and **former names**. One source covers BVI,
   Cayman, Bermuda, UK, Dutch boats alike. Per-vessel lookups only, so it fits "our pedigree boats", not a whole fleet.
3. **Historical depth comes from Lloyd's Register of Yachts** volumes: every flag, owner of record (era), builder,
   designer. Already a Nala source.

## Proposed build order

1. **Canada bulk file** (same pattern as USCG: loader + matcher + fleet register; monthly or as published).
2. **ITU MARS lookup** for each Nala boat (after a site-policy check): flag, call sign, MMSI, ex-names. Polite,
   one boat at a time, only boats already on our list.
3. **Generalize the registry layer**: one `bronze.registry_vessel` table (registry, region, snapshot, registry id,
   particulars, owner entity, hailing port) so US, Canada and later sources consolidate by region; uscg_vessel becomes
   the first registry in it.
4. Per-boat paid transcripts (UK, Netherlands) only when a specific boat's pedigree needs it: BJ's call each time.

## Sources

- Canadian Register of Large Vessels (open data): https://open.canada.ca/data/en/dataset/bf00b7f4-e370-46b7-94e4-0bdedc98531b
- Small Commercial Vessel Registry (open data): https://open.canada.ca/data/en/dataset/5cb32773-e7b1-4681-b82a-43cc39778c1a
- Transport Canada vessel registration: https://tc.canada.ca/en/marine-transportation/vessel-licensing-registration
- Kadaster ship registration: https://www.kadaster.nl/registering-ship-ownership-in-the-netherlands
- ILT pleasure-craft registry certificate: https://english.ilent.nl/topics/shipping/pleasure-crafts/certificate-of-registry-for-pleasure-craft
- UK Ship Register privacy notice (what is public): https://ukshipregister.service.mcga.gov.uk/privacy-policy
- UK Ship Register transcripts: https://ukshipregister.co.uk/registration/other-registration-services/transcripts-registry
- Cayman Islands Shipping Registry: https://www.cishipping.com
- Bermuda (Red Ensign Group): https://www.redensigngroup.org/member-registers/category-1/bermuda/
- BSMA PATI information statement: https://www.gov.bm/sites/default/files/2025-02/BSMA-PATIInformationStatementDecember2024.pdf
- BVI (Red Ensign Group): https://redensigngroup.org/member-registers/category-1/british-virgin-islands
- Antigua & Barbuda registry: https://abregistry.ag/vessel-registration/yachts/
- Grenada Ports Authority statement (closed registry): https://nowgrenada.com/?p=104220
- SEMAR RPMN procedure: https://www.gob.mx/cms/uploads/attachment/file/913675/SEMAR-2021-070-012-D.pdf
- DIMAR (Colombia): https://www.dimar.mil.co/registro-de-activos-de-la-informacion
- ITU MARS: https://www.itu.int/en/ITU-R/terrestrial/mars
- ITU MARS FAQ: https://www.itu.int/ITU-R/terrestrial/mars/help/faq.html

## Images (BJ Nov 26, 2026: sail plan, line drawing, sailing shot, interior per design; public + properly licensed only)
| Source | Policy | Verdict |
|---|---|---|
| Wikimedia Commons API | Bots welcome via api.php with a descriptive User-Agent **with contact info**, serial requests (API:Etiquette, User-Agent policy). robots.txt blocks /w/ for crawlers | **OK once BJ gives a contact** (project email/site); probe got blocked without one |
| Openverse | robots.txt blocks anthropic-ai by name | out |
| Flickr | robots.txt blocks all; API needs an account + key | human step (BJ signs up) if wanted |
| Library of Congress | allowed except /search; Crawl-delay 5 | possible for historic (public-domain) photos |
Probe (Commons, 14 queries): real hits only for famous models: "B40 brochure cover 01/02.jpg" (Hinckley B-40), "Valiant 40 rigging/deck/bow.jpg", several "Tartan 34-2" photos. Sabre, Morris, Shannon, Baba: nothing useful. Interiors: none seen. Commons will cover a handful of famous designs, not the catalog.
Other legal routes: old US brochures published without a copyright notice can be public domain (1928–1977 without notice; 1978–1989 without notice and unregistered): needs a human check per item. Owner-contributed photos with a licence grant (members) later. Licensed stock for hero images.
Full title search (Nov 26, contact UA = github.com/the-nala-project, 1 req/s, metadata only): 133 sail models searched, real hits for ONE model: Sabre 28 ("Sabre 28 sailboat Divine Wind", 10 photos). Everything else was noise (F-100 Super Sabre, parks, rivers). Earlier full-text hits: B40 brochure covers (2), Valiant 40 (3), Tartan 34-2 (several): models not all in our catalog. Conclusion: Commons is not a bulk source for this niche.

## ITU MARS (Nov 27, 2026): RED_TOS
robots.txt allows /mmsapp/, but ITU's terms allow only personal, educational or non-commercial use; commercial use needs
ITU's prior written permission. Nala is commercial, so MARS data can't go into it without a licence. Asking ITU is outreach
(decision 40): BJ's call. No lookups were made. Caribbean flags therefore have no free source today; options: Equasis
(free with BJ's signup; check its terms too; IMO-numbered ships only), paid data (S&P Global Sea-web, Lloyd's List Intelligence),
Bermuda PATI requests (outreach), or owner-reported flag (members, later).

## EMSA Central Ship Database (CSD), checked again Nov 27 with BJ's download
BJ downloaded "CSD Dataset v3.0 public.xlsx" + "CSD Quick Start Guide-version 3.0.pdf" (bronze_local/uscg/).
- The xlsx is the DATA DICTIONARY (459 data elements + 728 code-list rows), not ship records: no vessels in it.
- The guide: access "from the EMSA Portal, after log-in" (Member State authorities). Sources: EU LRIT (EU-flagged ships),
  THETIS port-state inspections, EU Fleet Register (fishing), RFMO fishing lists, S&P Global commercial ships > 100 GT, banned ships.
- Verdict: no pleasure-yacht data, records behind an authority login: OUT. The field list is a useful reference model only
  (IMO, MMSI, call sign, flag, port of registry, ex-names, ship type codes).

## Trades and organisations that may hold boat records (BJ Nov 27): brokers first, then these
- **Sailmakers** (BJ: they boast about their work and run clinics on yachts like ours): Doyle Sails (https://www.doylesails.com/lofts-america/),
  North Sails (https://www.northsails.com/en-us/pages/sailloft-san-diego-california-us), Elvström (https://elvstromsails.com/elvstroem-sails-north-america/).
  Look for blogs, case studies, clinic write-ups naming boats (name, model, refit, new sails). Site-policy check first.
- Riggers, marine diesel centers, surveyors (defect knowledge), yacht clubs, class associations' public rosters, race results
  (Newport Bermuda Race, CCA, SORC already YELLOW_OK), rating certificates.
- Florida brokers: https://www.yachtmann.com/best-yacht-brokers-in-florida-our-top-20/ (to extract + check, like the Newport/SpinSheet lists).
