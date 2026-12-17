import json
import csv

with open("thirdspace-candidates-clean.geojson", encoding="utf-8") as f:
    data = json.load(f)

with open("possible-duplicates.csv", encoding="utf-8") as f:
    pairs = list(csv.DictReader(f))

wanted_ids = set()

for pair in pairs:
    wanted_ids.add(str(pair["osm_id_1"]))
    wanted_ids.add(str(pair["osm_id_2"]))

def get_address(p):
    parts = [
        p.get("addr:housenumber"),
        p.get("addr:street"),
        p.get("addr:city"),
        p.get("addr:state"),
        p.get("addr:postcode")
    ]
    return ", ".join(x for x in parts if x)

rows = []

for feature in data["features"]:
    p = feature["properties"]

    if str(p["osm_id"]) not in wanted_ids:
        continue

    rows.append({
        "name": p.get("name", ""),
        "osm_id": p.get("osm_id", ""),
        "osm_type": p.get("osm_type", ""),
        "categories": ", ".join(p.get("categories", [])),
        "address": get_address(p),
        "website": p.get("website") or p.get("contact:website", ""),
        "phone": p.get("phone") or p.get("contact:phone", ""),
        "latitude": p.get("latitude", ""),
        "longitude": p.get("longitude", ""),
        "opening_hours": p.get("opening_hours", "")
    })

with open("duplicate-review-details.csv", "w", newline="", encoding="utf-8") as f:
    writer = csv.DictWriter(f, fieldnames=rows[0].keys())
    writer.writeheader()
    writer.writerows(rows)

print("Created duplicate-review-details.csv")
print("Records included:", len(rows))
