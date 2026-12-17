# OpenStreetMap (OSM) Candidate Data Pipeline

## Overview

This pipeline extracts and cleans potential Third Space locations from OpenStreetMap (OSM) data for California.

The goal is to create an unreviewed candidate dataset containing cafes, museums, bookstores, and coworking spaces.

**Important:** These records are unreviewed candidates. They are not verified or approved for public display.

## OSM Categories

The pipeline filters for the following OpenStreetMap tags:

| Location type | OSM tag |
|---|---|
| Cafes | `amenity=cafe` |
| Museums | `tourism=museum` |
| Bookstores | `shop=books` |
| Coworking spaces | `office=coworking` |
| Coworking spaces | `amenity=coworking_space` |

## Requirements

- Python 3
- Osmium Tool
- Python package: `shapely`
- A California OpenStreetMap `.osm.pbf` extract

Install Shapely:

```bash
python3 -m pip install shapely
```

## Pipeline Steps

### 1. Obtain the California OSM extract

Start with a California `.osm.pbf` extract.

The input used during development was:

`california-latest.osm.pbf`

Record the extract provider, download URL, and retrieval date when refreshing the dataset.

### 2. Filter OSM data using Osmium

Run:

```bash
osmium tags-filter -t california-latest.osm.pbf \
  nwr/amenity=cafe \
  nwr/tourism=museum \
  nwr/shop=books \
  nwr/office=coworking \
  -o thirdspace-final-filter.osm.pbf
```

This extracts matching nodes, ways, and relations.

### 3. Export to GeoJSON with OSM identifiers

Run:

```bash
osmium export \
  --add-unique-id=type_id \
  --attributes=type,id \
  thirdspace-final-filter.osm.pbf \
  -o thirdspace-with-ids.geojson
```

This produces GeoJSON while retaining OSM object identifiers.

### 4. Clean the candidate data

Run:

```bash
python3 scripts/clean-osm-candidates.py
```

The cleaning script:

- Keeps the requested OSM categories.
- Removes unnamed locations.
- Skips missing or invalid geometries.
- Converts geographic shapes into representative point coordinates.
- Preserves OSM object types, IDs, and source tags.
- Removes repeated OSM objects with the same type and ID.
- Adds normalized category, latitude, and longitude fields.

Output:

`thirdspace-candidates-clean.geojson`

### 5. Identify possible duplicates

Run:

```bash
python3 scripts/find-osm-duplicates.py
```

This script normalizes place names and identifies matching names within 50 metres of one another.

Output:

`possible-duplicates.csv`

These are potential duplicates only. They are not automatically removed.

### 6. Export duplicate review details

Run:

```bash
python3 scripts/export-osm-duplicate-details.py
```

This generates additional information for manual review, including addresses, websites, phone numbers, and coordinates.

Output:

`duplicate-review-details.csv`

## Duplicate Handling

The pipeline removes repeated OSM object IDs during cleaning.

However, different OSM objects with similar names and nearby coordinates are retained as separate candidates. The duplicate scripts identify these records for later human review.

## Geographic Coverage and County Lookup

The input is intended to be a California OSM extract.

The current cleaning and duplicate scripts do not perform county boundary lookup or assign California county IDs.

County assignment should be implemented as a separate, documented step before relying on county-level grouping.

## OpenStreetMap Attribution and Licensing

OpenStreetMap data is provided by OpenStreetMap contributors.

Attribution must be retained when using or redistributing the data:

https://www.openstreetmap.org/copyright

OpenStreetMap data is licensed under the Open Database License (ODbL). Review its attribution and share-alike requirements before redistributing derived datasets.

## Outputs

| File | Description |
|---|---|
| `thirdspace-final-filter.osm.pbf` | Filtered OSM extract |
| `thirdspace-with-ids.geojson` | Exported GeoJSON with OSM identifiers |
| `thirdspace-candidates-clean.geojson` | Cleaned candidate dataset |
| `possible-duplicates.csv` | Potential duplicate pairs |
| `duplicate-review-details.csv` | Details for manual duplicate review |

## Important Notes

- All imported locations remain unreviewed candidates.
- OSM records should not automatically become approved public listings.
- Possible duplicates are retained for manual review.
- Preserve OSM identifiers and source attribution.
- Record the extract retrieval date and source whenever refreshing the dataset.
