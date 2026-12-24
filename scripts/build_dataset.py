"""Turn raw GHCN-Daily station files into tidy daily and weekly tables.

Outputs (committed, so the app and notebooks don't need the 600 MB raw pull):
  data/processed/daily.csv.gz   one row per station-day, US units
  data/processed/weekly.csv.gz  one row per station-week (Mon-Sun), with
                                per-element counts of valid days

Rules
- Values with a GHCN quality flag are treated as missing, never as zero.
- Trace precipitation/snow ("T" measurement flag) is stored as 0.0 with a
  trace_* flag so a scoring rule can choose to treat it differently.
- Weather-type flags (WT**) are only present when the event happened; a blank
  is "not reported", so day counts for those are reported with no validity
  check and should be read as "at least".
"""
import pathlib

import numpy as np
import pandas as pd

ROOT = pathlib.Path(__file__).resolve().parents[1]
START = "1995-01-02"  # a Monday; Denver Intl AP and most wind sensors start ~1995
MM_PER_IN = 25.4

# element -> (output column, converter from GHCN native units)
NUMERIC = {
    "PRCP": ("prcp_in", lambda v: v / 10 / MM_PER_IN),  # tenths of mm
    "SNOW": ("snow_in", lambda v: v / MM_PER_IN),  # mm
    "SNWD": ("snwd_in", lambda v: v / MM_PER_IN),  # mm
    "TMAX": ("tmax_f", lambda v: v / 10 * 9 / 5 + 32),  # tenths of C
    "TMIN": ("tmin_f", lambda v: v / 10 * 9 / 5 + 32),
    "AWND": ("awnd_mph", lambda v: v / 10 * 2.23694),  # tenths of m/s
    "WSF2": ("wsf2_mph", lambda v: v / 10 * 2.23694),  # fastest 2-minute wind
    "WSF5": ("wsf5_mph", lambda v: v / 10 * 2.23694),  # fastest 5-second gust
}
WEATHER_TYPES = {
    "WT01": "fog",
    "WT03": "thunder",
    "WT05": "hail",
    "WT06": "glaze",  # glaze or rime (freezing rain / ice)
    "WT08": "haze_smoke",
    "WT09": "blowing_snow",
    "WT11": "high_wind",
}


def parse_attr(series: pd.Series) -> tuple[pd.Series, pd.Series]:
    parts = series.fillna("").str.split(",", expand=True).reindex(columns=range(3), fill_value="")
    return parts[0].fillna(""), parts[1].fillna("")  # measurement flag, quality flag


def load_station(path: pathlib.Path) -> pd.DataFrame:
    cols = pd.read_csv(path, nrows=0).columns
    want = ["STATION", "DATE"]
    for el in [*NUMERIC, *WEATHER_TYPES]:
        if el in cols:
            want += [el, f"{el}_ATTRIBUTES"]
    raw = pd.read_csv(path, usecols=want, dtype=str)
    raw = raw[raw["DATE"] >= START]
    out = pd.DataFrame({"station_id": raw["STATION"], "date": pd.to_datetime(raw["DATE"])})
    for el, (name, conv) in NUMERIC.items():
        if el not in raw:
            out[name] = np.nan
            continue
        val = pd.to_numeric(raw[el].str.strip(), errors="coerce")
        mflag, qflag = parse_attr(raw[f"{el}_ATTRIBUTES"])
        val = val.where(qflag == "")
        # GHCN stores whole mm / tenths of mm; NWS reports to 0.1" snow, 0.01" rain
        digits = {"SNOW": 1, "SNWD": 0, "PRCP": 2}.get(el, 1)
        out[name] = conv(val).round(digits)
        if el in ("PRCP", "SNOW"):
            out[f"trace_{name.split('_')[0]}"] = (mflag == "T") & val.notna()
    for el, name in WEATHER_TYPES.items():
        out[f"wt_{name}"] = raw[el].notna() if el in raw else False
    out["tavg_f"] = ((out["tmax_f"] + out["tmin_f"]) / 2).round(2)
    return out


def weekly(daily: pd.DataFrame) -> pd.DataFrame:
    d = daily.copy()
    d["week_start"] = d["date"] - pd.to_timedelta(d["date"].dt.day_of_week, unit="D")
    g = d.groupby(["station_id", "week_start"])
    w = pd.DataFrame(
        {
            "days_in_file": g.size(),
            "prcp_days_valid": g["prcp_in"].count(),
            "prcp_in": g["prcp_in"].sum(min_count=1),
            "prcp_max_day_in": g["prcp_in"].max(),
            "wet_days": g["prcp_in"].agg(lambda s: (s >= 0.01).sum()),
            "snow_days_valid": g["snow_in"].count(),
            "snow_in": g["snow_in"].sum(min_count=1),
            "snow_max_day_in": g["snow_in"].max(),
            "snwd_days_valid": g["snwd_in"].count(),
            "snwd_max_in": g["snwd_in"].max(),
            "temp_days_valid": g["tavg_f"].count(),
            "tavg_f": g["tavg_f"].mean(),
            "tmax_max_f": g["tmax_f"].max(),
            "tmin_min_f": g["tmin_f"].min(),
            "dtr_mean_f": (d["tmax_f"] - d["tmin_f"]).groupby([d["station_id"], d["week_start"]]).mean(),
            "wind_days_valid": g["wsf5_mph"].count(),
            "gust_max_mph": g["wsf5_mph"].max(),
            "wsf2_max_mph": g["wsf2_mph"].max(),
            "awnd_mean_mph": g["awnd_mph"].mean(),
        }
    )
    for name in WEATHER_TYPES.values():
        w[f"{name}_days"] = g[f"wt_{name}"].sum()
    # Heating/cooling degree days (base 65F) from valid days only
    hdd = (65 - d["tavg_f"]).clip(lower=0)
    cdd = (d["tavg_f"] - 65).clip(lower=0)
    w["hdd"] = hdd.groupby([d["station_id"], d["week_start"]]).sum(min_count=1)
    w["cdd"] = cdd.groupby([d["station_id"], d["week_start"]]).sum(min_count=1)
    w = w.reset_index()
    w["iso_week"] = (w["week_start"] + pd.Timedelta(days=3)).dt.isocalendar().week.astype(int)
    w["year"] = (w["week_start"] + pd.Timedelta(days=3)).dt.year
    # Winter season label: weeks from Jul onward belong to the season ending next year
    mid = w["week_start"] + pd.Timedelta(days=3)
    w["winter_season"] = np.where(mid.dt.month >= 7, mid.dt.year + 1, mid.dt.year)
    w = w[w["days_in_file"] == 7]  # drop the partial final week
    num = w.select_dtypes("number").columns
    w[num] = w[num].round(3)
    return w


def main() -> None:
    stations = pd.read_csv(ROOT / "data/stations.csv")
    frames = []
    for sid in stations["station_id"]:
        frames.append(load_station(ROOT / f"data/raw/ghcnd/{sid}.csv"))
    daily = pd.concat(frames, ignore_index=True)
    daily = daily.merge(stations[["station_id", "city"]], on="station_id")
    out = ROOT / "data/processed"
    out.mkdir(parents=True, exist_ok=True)
    daily_out = daily.copy()
    daily_out["date"] = daily_out["date"].dt.strftime("%Y-%m-%d")
    daily_out.to_csv(out / "daily.csv.gz", index=False)
    w = weekly(daily).merge(stations[["station_id", "city", "state", "region"]], on="station_id")
    w["week_start"] = w["week_start"].dt.strftime("%Y-%m-%d")
    w.to_csv(out / "weekly.csv.gz", index=False)
    print(f"daily rows {len(daily):,}  weekly rows {len(w):,}")


if __name__ == "__main__":
    main()
