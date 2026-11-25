# Lloyd's Register of Yachts: permanent data source

Decision 24 (Nov 25, 2026): Lloyd's registers are a **permanent, first-class source** for hull identity and history.

## Why
- The annual registers carry per-yacht entries:
  - Name and former names ("ex-").
  - Rig and construction.
  - Official number, sail number and call sign.
  - Dimensions: LOA, LWL, beam, draft, sail area.
  - Builder and year, designer, sailmaker and year, engine and year, home port.
- Successive years give a **time series**: renames, owner changes, home-port moves, re-powers, new sails. That is exactly the event history The Nala Project tracks.
- They are printed reference books, so they sit at high confidence, above broker claims.

## Where (archive.org)
| Series | Years online | Access | Use |
|---|---|---|---|
| Lloyd's Register of Yachts (international, London) | 1878–1980 (gaps) | **Open**, full OCR text (`lloyds-register-of-yachts-YYYY`) | Automated extraction |
| Lloyd's Register of Classed Yachts | 1981–2001 (gaps) | Open | Classed yachts only, few B-40s expected |
| **Lloyd's Register of American Yachts** | 1958, 1961, 1968, 1971 | **Borrow-only** (lending library; text not downloadable) | The main US source; read manually via an archive.org loan (Bernard's account) or a library copy |
| Lloyd's Register sail numbers of racing yachts | 1964, 1966–68, 1976 | Open | Sail-number cross-check |

## Privacy rule
Owner names appear in the registers. **Do not store them.** Record only owner type and home port, per the project's ownership rule.

## Pipeline notes (bronze → silver)
- **Bronze:** store each volume's `_djvu.txt` with archive.org identifier, year and file hash. Never edit it.
- **Silver:**
  - Extract entries where the builder is "Henry R. Hinckley & Co." and the designer is "William H. Tripp".
  - Keep the line number as the citation.
  - OCR errors are common: `$43190` should be `543190`, `HenryR.` should be `Henry R.`. Confidence is `lloyds_register` with an OCR-check flag.
- **Matching across years:** the official number is the stable key, since names change.

## Bermuda 40 results so far (international register, 1960–66 and 1974–80)
- 2 hulls found: **OLINA II (ex ARCTURUS), 1969, O.N. 520884, sail 2491** and **PHANTOM, 1973, O.N. 543190**. Rows are in data/rosters/bermuda_40_roster.csv.
- **The international register lists few US yachts.** The full B-40 fleet (about 203) needs the **American Yachts** volumes (1961, 1968, 1971 cover hulls 1959–1971) plus other sources for 1972–1991 (USCG documentation search, class and owner records, Hinckley).

## Next
1. Bernard borrows the 1961, 1968 and 1971 American Yachts volumes on archive.org (free account; 1-hour or 14-day loans). Search inside for "Hinckley" and "Tripp", then record the entries (I can help read the pages).
2. Cross-check official numbers against the US Coast Guard documentation database (public vessel search).
3. Use the same extractor for other classes (Little Harbor/Hood, S&S, Concordia, Swan).
