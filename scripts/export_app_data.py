"""Export weekly station history for the app and the JS scoring module.

Writes public/data/weather-weekly.json: one compact, columnar file the browser
or Node can load. A null value means "no complete report that week", never zero.
Scoring rules and baselines live in public/scoring/; this file is observations only.
"""
import json
import pathlib

import pandas as pd

ROOT = pathlib.Path(__file__).resolve().parents[1]
FIRST_WEEK = "2006-07-03"  # start of the 2006-07 winter season (first full snow records at Denver)

# output key -> (weekly column, validity column, days needed, decimals)
FIELDS = {
    "snow": ("snow_in", "snow_days_valid", 7, 1),
    "snowDepth": ("snwd_max_in", "snwd_days_valid", 6, 0),
    "precip": ("prcp_in", "prcp_days_valid", 7, 2),
    "wetDays": ("wet_days", "prcp_days_valid", 7, 0),
    "precipMaxDay": ("prcp_max_day_in", "prcp_days_valid", 7, 2),
    "tavg": ("tavg_f", "temp_days_valid", 6, 1),
    "tmaxMax": ("tmax_max_f", "temp_days_valid", 6, 0),
    "tminMin": ("tmin_min_f", "temp_days_valid", 6, 0),
    "tempRange": ("dtr_mean_f", "temp_days_valid", 6, 1),
    "gust": ("gust_max_mph", "wind_days_valid", 6, 0),
    "thunderDays": ("thunder_days", None, 0, 0),
}


def station_coords() -> dict:
    coords = {}
    with open(ROOT / "data/raw/ghcnd-stations.txt") as f:
        for line in f:
            coords[line[:11]] = (float(line[12:20]), float(line[21:30]), float(line[31:37]))
    return coords


def main() -> None:
    stations = pd.read_csv(ROOT / "data/stations.csv")
    w = pd.read_csv(ROOT / "data/processed/weekly.csv.gz")
    w = w[w["week_start"] >= FIRST_WEEK]
    weeks = sorted(w["week_start"].unique())
    idx = {d: i for i, d in enumerate(weeks)}
    coords = station_coords()
    out = {
        "source": "NOAA NCEI GHCN-Daily, built by scripts/export_app_data.py",
        "units": {"snow": "in", "snowDepth": "in", "precip": "in", "wetDays": "days", "precipMaxDay": "in",
                  "tavg": "F", "tmaxMax": "F", "tminMin": "F", "tempRange": "F", "gust": "mph", "thunderDays": "days"},
        "weekStarts": weeks,
        "stations": [],
        "series": {},
    }
    for s in stations.itertuples():
        lat, lon, elev = coords[s.station_id]
        out["stations"].append({"id": s.station_id, "city": s.city, "state": s.state, "region": s.region,
                                "name": s.station_name, "nwsCli": s.nws_cli if isinstance(s.nws_cli, str) else None, "lat": lat, "lon": lon, "elevationM": elev})
        g = w[w["station_id"] == s.station_id]
        series = {}
        for key, (col, valid, need, dec) in FIELDS.items():
            vals = [None] * len(weeks)
            ok = g[valid] >= need if valid else pd.Series(True, index=g.index)
            for d, v, good in zip(g["week_start"], g[col], ok):
                if good and pd.notna(v):
                    vals[idx[d]] = round(float(v), dec) if dec else int(round(v))
            series[key] = vals
        out["series"][s.station_id] = series
    dest = ROOT / "public/data/weather-weekly.json"
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(json.dumps(out, separators=(",", ":")))
    print(f"{dest.relative_to(ROOT)}: {len(weeks)} weeks x {len(stations)} stations, {dest.stat().st_size/1e6:.1f} MB")


if __name__ == "__main__":
    main()
