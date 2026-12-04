# California open-data candidate catalog

**Status (2026-12-03): unreviewed candidates, DEBUG-only.** These records are *not* approved catalog content. They load only with the DEBUG launch flag `--candidates`; Release builds stay fail-closed. Publishing any of them requires the coordinate/seed-rights decision in `docs/decisions/0002-map-provider-and-coordinate-rights.md`, human review of each record, and the backend gates in `0003`.

Bundled file: `ThirdSpace/Resources/OpenDataCandidates/california-candidates.json` — 12,085 places: 1,168 public-domain records across all 58 California counties, plus 10,917 OpenStreetMap records (merged from PR #2 on 2026-12-03). 1,319 OpenStreetMap records have no reliable county and sit under “County Not Assigned — Needs Review”.

## Sources

| Source | Records | Licence | Citation / link |
|---|---|---|---|
| IMLS Public Libraries Survey FY 2023, Public Library Outlet Data File | 1,107 library outlets | Public domain (U.S. federal work); **citation required** | Pelczar, M., Li, J., Alhassani, S., Barr, K., & Mabile, S. (2025). *Data File Documentation: Public Libraries in the United States Fiscal Year 2023.* IMLS. Data: https://www.imls.gov/sites/default/files/2025-08/pls_fy2023_csv.zip |
| City of San Diego, Recreation Center Locations | 61 recreation buildings | ODC Public Domain Dedication and License (PDDL) | https://data.sandiego.gov/datasets/recreation-center-locations/ |
| OpenStreetMap California extract (retrieved 2026-11-26) | 10,917 cafés, bookstores, museums and similar (8,957 Social, 730 Study, 1,230 Other) | Open Database License (ODbL) 1.0: **attribution and share-alike** | © OpenStreetMap contributors. https://www.openstreetmap.org/copyright |

The IMLS and San Diego licences were read from the publishers' own documentation on 2026-10-13. This is an engineering reading, not legal advice; the rights owner named in 0002 must still confirm use of these coordinates.

### OpenStreetMap: open licence gate

OpenStreetMap data is **not public domain**. ODbL requires attribution wherever the data is shown and, if we publish a database built from it, that database must be offered under ODbL too. The candidates stay DEBUG-only, and every OSM record carries the attribution in its citation. Before any OSM record goes into the shared Supabase catalog, the rights owner in 0002 must decide whether the Third Spaces catalog can accept share-alike data or must keep OSM-derived records in a separate database. Until then:

- `scripts/export-candidates-sql.py` leaves OSM records out by default; `--include-odbl` exports them only as `pending`, never with `--status approved`.
- The raw OSM extraction step (query, tags, cleaning) is **not in this repository yet**; the owner of PR #2 should add it so the extract can be reproduced and refreshed.

## What the importer keeps and drops

- **Kept per record:** name (title-cased from the source's capitals), category (library → Study, recreation centre → Social), county region, coordinates, published address, source record ID, geocode method, licence and citation.
- **Dropped:** bookmobiles; IMLS outlets marked deleted (10), temporarily closed (23) or survey non-respondent (25); geocodes matched only to a street name. Interpolated street-address geocodes are marked `approximatePublic`.
- **Never added:** practical facts (cost, hours, Wi-Fi, access), photos, ratings or "open now". Neither dataset has dated observations, so every candidate shows these as unknown. IMLS annual service hours are not a current schedule and are not used.
- IDs are UUIDv5 of `source:recordID`, so re-imports keep the same IDs and saved places stay attached.
- Each source records its own `retrieved` date; adding a source does not re-date the others.

## OpenStreetMap cleaning (`scripts/clean-osm-candidates.py`)

Run after any import; it is idempotent and only uses the catalog itself.

- **County:** a record with no county gets one only when its five nearest IMLS/San Diego records (government-assigned counties) all agree and the nearest is within 15 km. Checked against the 4,629 OSM records that already had a county: 4,628 agree and 1 differs (an SFO café tagged San Francisco; SFO is in San Mateo County, as inferred). This assigned 4,262 more records; the rest stay unassigned for review.
- **Duplicates:** 18 OSM libraries within 150 m of an IMLS outlet and 42 same-name records within 50 m of each other were dropped.
- **Addresses:** malformed postal-code fragments (for example `95014-030`) and fragments that are only `CA` or a house number were removed (220 records). Missing cities are not filled in; 3,566 OSM records have no address.

## Re-running the import

Download into a fresh folder outside the repo, then:

```sh
python3 -I scripts/import-open-candidates.py \
  --imls-outlets <folder>/CSV/pls_fy23_outlet_pud23i.csv \
  --sd-rec-centers <folder>/Recreation_Centers_SD.geojson
python3 -I scripts/clean-osm-candidates.py
```

The importer carries the OpenStreetMap records forward from the existing file rather than dropping them. San Diego coordinates arrive in EPSG:2230 (California zone 6, US feet) and are reprojected in the script; it stops if the published CRS changes. `ThirdSpaceTests/OpenDataCandidateTests.swift` checks the output: ≥250 places, all inside California, unique stable IDs, provenance on every record, no facts or media, per-source retrieval dates, no OSM library duplicating an IMLS outlet, well-formed postal codes, and under 15% of places without a county.

## Gaps

Cafés, bookstores and other commercial third spaces have no public-domain open dataset. On 2026-12-03 the PM chose to merge the ODbL OpenStreetMap extract as DEBUG-only candidates; it is community-mapped open data, not map-provider POIs, but it is not a substitute for the licence decision above. Public records should still come through human review, and rights-cleared community submissions remain the path for anything published.
