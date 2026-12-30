"""Writes test/game/fixtures/fisher-hall.json: the seeded league of the
backend's emulators as plain JSON, in the shape BackendSource gives the app.

Run from app/ with `make dev` up in backend/:
    python3 test/game/tool/dump-backend-fixture.py
"""
import json
import urllib.request

BASE = (
    "http://127.0.0.1:8188/v1/projects/demo-fantasy-snowfall/"
    "databases/(default)/documents/"
)


def plain(value):
    (kind, inner), = value.items()
    if kind == "mapValue":
        return {k: plain(v) for k, v in inner.get("fields", {}).items()}
    if kind == "arrayValue":
        return [plain(v) for v in inner.get("values", [])]
    if kind == "integerValue":
        return int(inner)
    if kind == "nullValue":
        return None
    return inner


def get(path):
    request = urllib.request.Request(
        BASE + path, headers={"Authorization": "Bearer owner"}
    )
    with urllib.request.urlopen(request) as answer:
        return json.load(answer)


def doc(path):
    return plain({"mapValue": get(path)})


def docs(path):
    out, token = [], ""
    while True:
        page = get(f"{path}?pageSize=300{token}")
        for item in page.get("documents", []):
            out.append(
                {"id": item["name"].split("/")[-1], **plain({"mapValue": item})}
            )
        if "nextPageToken" not in page:
            return out
        token = "&pageToken=" + page["nextPageToken"]


league = "leagues/fisher-hall"
weeks = {}
for week in docs(f"{league}/weeks"):
    n = week["id"]
    weeks[n] = {
        **week,
        "matchups": docs(f"{league}/weeks/{n}/matchups"),
        "lineups": docs(f"{league}/weeks/{n}/lineups"),
    }
cities = {city["id"]: city for city in docs("cities")}
first = weeks["3"]["start_date"]
readings = [
    reading
    for city in doc(league)["city_ids"]
    for reading in docs(f"cities/{city}/readings")
    if reading["date"] >= first
]
with open("test/game/fixtures/fisher-hall.json", "w") as out:
    json.dump(
        {
            "config": doc("app_config/mobile"),
            "league": doc(league),
            "teams": docs(f"{league}/teams"),
            "weeks": weeks,
            "standings": doc(f"{league}/standings/current"),
            "cities": cities,
            "readings": readings,
        },
        out,
        separators=(",", ":"),
        sort_keys=True,
    )
print(len(readings), "readings,", len(cities), "cities")
