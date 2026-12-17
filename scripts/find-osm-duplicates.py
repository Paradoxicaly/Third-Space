import json
import csv
import re
import math
import unicodedata
from collections import defaultdict

with open("thirdspace-candidates-clean.geojson", encoding="utf-8") as f:
    data = json.load(f)

def normalize(name):
    name = unicodedata.normalize("NFKD", name)
    name = name.encode("ascii", "ignore").decode("ascii")
    name = re.sub(r"[^a-z0-9]", "", name.lower())
    return name

def distance_m(lat1, lon1, lat2, lon2):
    radius = 6371000
    p1 = math.radians(lat1)
    p2 = math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lon2 - lon1)

    a = math.sin(dp/2)**2 + math.cos(p1)*math.cos(p2)*math.sin(dl/2)**2
    return radius * 2 * math.atan2(math.sqrt(a), math.sqrt(1-a))

groups = defaultdict(list)

for feature in data["features"]:
    p = feature["properties"]
    key = normalize(p["name"])

    if key:
        groups[key].append(feature)

pairs = []

for features in groups.values():
    if len(features) < 2:
        continue

    for i in range(len(features)):
        for j in range(i + 1, len(features)):
            a = features[i]
            b = features[j]

            pa = a["properties"]
            pb = b["properties"]

            distance = distance_m(
                pa["latitude"], pa["longitude"],
                pb["latitude"], pb["longitude"]
            )

            if distance <= 50:
                pairs.append({
                    "name_1": pa["name"],
                    "osm_id_1": pa["osm_id"],
                    "categories_1": ", ".join(pa["categories"]),
                    "name_2": pb["name"],
                    "osm_id_2": pb["osm_id"],
                    "categories_2": ", ".join(pb["categories"]),
                    "distance_meters": round(distance, 1)
                })

pairs.sort(key=lambda x: x["distance_meters"])

with open("possible-duplicates.csv", "w", newline="", encoding="utf-8") as f:
    writer = csv.DictWriter(f, fieldnames=pairs[0].keys() if pairs else [
        "name_1", "osm_id_1", "categories_1",
        "name_2", "osm_id_2", "categories_2",
        "distance_meters"
    ])
    writer.writeheader()
    writer.writerows(pairs)

print("POSSIBLE DUPLICATE PAIRS:", len(pairs))
print("Created: possible-duplicates.csv")
print("\nClosest examples:")

for pair in pairs[:15]:
    print(
        f'{pair["name_1"]}: '
        f'{pair["distance_meters"]} meters apart '
        f'({pair["osm_id_1"]}, {pair["osm_id_2"]})'
    )
