import json
from collections import Counter
from shapely.geometry import shape

INPUT = "thirdspace-with-ids.geojson"
OUTPUT = "thirdspace-candidates-clean.geojson"

wanted = {
    "amenity": {"cafe"},
    "tourism": {"museum"},
    "shop": {"books"},
    "office": {"coworking"},
}

def get_categories(p):
    categories = []

    for key, values in wanted.items():
        if p.get(key) in values:
            categories.append({
                "cafe": "cafe",
                "museum": "museum",
                "books": "bookstore",
                "coworking": "coworking"
            }[p[key]])

    if p.get("amenity") == "coworking_space":
        categories.append("coworking")

    return sorted(set(categories))

with open(INPUT, encoding="utf-8") as f:
    source = json.load(f)

cleaned = []
seen = set()
skipped = Counter()

for feature in source["features"]:
    p = feature.get("properties", {})
    name = p.get("name", "").strip()

    categories = get_categories(p)

    if not categories:
        skipped["not a wanted category"] += 1
        continue

    if not name:
        skipped["missing name"] += 1
        continue

    geometry = feature.get("geometry")

    if not geometry:
        skipped["missing geometry"] += 1
        continue

    try:
        geom = shape(geometry)

        if geom.is_empty:
            skipped["empty geometry"] += 1
            continue

        point = geom.representative_point()
        longitude, latitude = point.x, point.y

    except Exception:
        skipped["invalid geometry"] += 1
        continue

    osm_type = p.get("@type", "")
    osm_id = p.get("@id", "")

    if not osm_type or not osm_id:
        skipped["missing OSM ID"] += 1
        continue

    unique_key = (osm_type, str(osm_id))

    if unique_key in seen:
        skipped["duplicate OSM record"] += 1
        continue

    seen.add(unique_key)

    cleaned.append({
        "type": "Feature",
        "id": feature.get("id"),
        "geometry": {
            "type": "Point",
            "coordinates": [longitude, latitude]
        },
        "properties": {
            **p,
            "name": name,
            "osm_type": osm_type,
            "osm_id": str(osm_id),
            "categories": categories,
            "latitude": latitude,
            "longitude": longitude
        }
    })

result = {
    "type": "FeatureCollection",
    "features": cleaned
}

with open(OUTPUT, "w", encoding="utf-8") as f:
    json.dump(result, f, ensure_ascii=False)

print("\nCLEANING COMPLETE")
print("Original features:", len(source["features"]))
print("Clean candidates:", len(cleaned))
print("\nSkipped:")
for reason, count in skipped.items():
    print(f"  {reason}: {count}")

print("\nCategory totals:")
counts = Counter(
    category
    for feature in cleaned
    for category in feature["properties"]["categories"]
)
for category, count in counts.items():
    print(f"  {category}: {count}")

print("\nCreated:", OUTPUT)
