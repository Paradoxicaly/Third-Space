#!/usr/bin/env python3
"""Clean the OpenStreetMap records in the bundled California candidate catalog (idempotent, no dependencies).

The OSM extract arrived as already-cleaned records (PR #2); its raw extraction step is not in this
repository yet. This pass fixes what can be fixed from the catalog itself and never invents a fact:

  * County: a record left in `us-ca-unassigned` gets a county only when its five nearest IMLS/San Diego
    records (government-assigned counties) all share one county and the nearest is within 15 km.
    Checked against the OSM records that already had a county: 4,628 agree, 1 differs (SFO, which is in
    San Mateo County as inferred), the rest abstain. Anything ambiguous stays unassigned for review.
  * Duplicates: an OSM library within 150 m of an IMLS library outlet is dropped (IMLS is authoritative);
    two OSM records with the same name within 50 m are reduced to the first by source record ID.
  * Addresses: malformed postal-code fragments (e.g. "95014-030") and fragments that are only "CA" or only
    a house number are removed. Missing cities are not filled in.
  * IDs are upper-cased to match the other sources (same UUID values).
  * Each source gets its own `retrieved` date, so the IMLS and San Diego records keep 2026-10-13.

Usage: python3 -I scripts/clean-osm-candidates.py
"""
from __future__ import annotations

import json
import math
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "ThirdSpace/Resources/OpenDataCandidates/california-candidates.json"
OSM = "openstreetmap-california-candidates"
UNASSIGNED = "us-ca-unassigned"
NEIGHBOURS, MAX_NEAREST_KM = 5, 15.0
LIBRARY_DUPLICATE_M, SAME_NAME_DUPLICATE_M = 150.0, 50.0
NOTICE = (
    "Open-data candidates for review. Not verified by Third Spaces; hours, access and amenities are unknown. "
    "OpenStreetMap records are unreviewed candidates (© OpenStreetMap contributors, ODbL 1.0). County assignment "
    "uses explicit OSM county tags, a curated city-to-county lookup, or agreement of the five nearest government-listed "
    "records; it is not a point-in-polygon boundary check. Records without a reliable county match are grouped under "
    "“County Not Assigned — Needs Review.”"
)
# Retrieval dates for sources added before per-source dates existed.
SOURCE_RETRIEVED = {"imls-pls-fy2023-outlets": "2026-10-13", "sandiego-recreation-centers": "2026-10-13", OSM: "2026-11-26"}
ZIP = re.compile(r"^\d{5}(-\d{4})?$")
STATE_ZIP = re.compile(r"^CA(\s+(?P<zip>\S+))?$")


def km(a: dict, b: dict) -> float:
    dy = (a["latitude"] - b["latitude"]) * 111.32
    dx = (a["longitude"] - b["longitude"]) * 111.32 * math.cos(math.radians((a["latitude"] + b["latitude"]) / 2))
    return math.hypot(dx, dy)


def clean_address(address: str) -> str:
    parts = [p.strip() for p in address.split(",") if p.strip()]
    kept = []
    for index, part in enumerate(parts):
        state = STATE_ZIP.match(part)
        if state:
            code = state.group("zip")
            kept.append("CA" if code is None or not ZIP.match(code) else f"CA {code}")
        elif re.fullmatch(r"[\d-]+", part):
            # A bare postal code is kept only when well formed and not the first part (a lone house number).
            if index > 0 and ZIP.match(part):
                kept.append(part)
        else:
            kept.append(part)
    # Only a state and/or postal code left: not an address.
    if all(STATE_ZIP.match(p) or ZIP.match(p) for p in kept):
        return ""
    return ", ".join(kept)


def infer_county(place: dict, reference: list[dict]) -> str | None:
    nearest = sorted(reference, key=lambda r: km(place, r))[:NEIGHBOURS]
    counties = {r["regionID"] for r in nearest}
    if len(counties) == 1 and km(place, nearest[0]) <= MAX_NEAREST_KM:
        return counties.pop()
    return None


def main() -> None:
    catalog = json.loads(CATALOG.read_text(encoding="utf-8"))
    places = catalog["places"]
    reference = [p for p in places if p["sourceID"] != OSM]
    imls_libraries = [p for p in reference if p["sourceID"] == "imls-pls-fy2023-outlets"]
    osm = sorted((p for p in places if p["sourceID"] == OSM), key=lambda p: p["sourceRecordID"])
    stats = {"countyInferred": 0, "libraryDuplicates": 0, "sameNameDuplicates": 0, "addressesCleaned": 0}

    kept: list[dict] = []
    for place in osm:
        place["id"], place["revisionID"] = place["id"].upper(), place["revisionID"].upper()
        if "librar" in place["name"].lower() and any(km(place, lib) * 1000 <= LIBRARY_DUPLICATE_M for lib in imls_libraries):
            stats["libraryDuplicates"] += 1
            continue
        name = place["name"].casefold()
        if any(k["name"].casefold() == name and km(place, k) * 1000 <= SAME_NAME_DUPLICATE_M for k in kept):
            stats["sameNameDuplicates"] += 1
            continue
        address = clean_address(place["address"])
        if address != place["address"]:
            stats["addressesCleaned"] += 1
            place["address"] = address
        if place["regionID"] == UNASSIGNED:
            county = infer_county(place, reference)
            if county:
                place["regionID"] = county
                stats["countyInferred"] += 1
        kept.append(place)

    places = reference + kept
    places.sort(key=lambda p: (p["regionID"], p["name"], p["id"]))
    used = {p["regionID"] for p in places}
    catalog["regions"] = [r for r in catalog["regions"] if r["id"] in used]
    catalog["notice"] = NOTICE
    # Each source carries its own retrieval date so adding a source never re-dates the others.
    for source in catalog["sources"]:
        source.setdefault("retrieved", SOURCE_RETRIEVED.get(source["id"], catalog["retrieved"]))
    catalog["retrieved"] = max(s["retrieved"] for s in catalog["sources"])
    catalog["places"] = places
    CATALOG.write_text(json.dumps(catalog, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    unassigned = sum(p["regionID"] == UNASSIGNED for p in places)
    print(f"wrote {CATALOG.relative_to(ROOT)}: {len(places)} places ({len(kept)} OSM), {unassigned} unassigned, {stats}")


if __name__ == "__main__":
    main()
