"""Shared loading and baseline helpers for the scoring experiments."""
import pathlib

import numpy as np
import pandas as pd

ROOT = pathlib.Path(__file__).resolve().parents[1]
CALIBRATION = range(2007, 2019)  # winter seasons 2006-07 .. 2017-18
TEST = range(2019, 2027)  # winter seasons 2018-19 .. 2025-26 (held out)
WINTER_MONTHS = (11, 12, 1, 2, 3)  # Nov-Mar scoring season for snow
WINDOW = 2  # pool baseline weeks within +/- this many ISO weeks

# Light-mode categorical palette (validated reference palette, slots 1-3)
C1, C2, C3 = "#257de0", "#f47230", "#00b894"
INK, INK2, GRID = "#191919", "#666666", "#e6e6e6"


def load_weekly() -> pd.DataFrame:
    w = pd.read_csv(ROOT / "data/processed/weekly.csv.gz", parse_dates=["week_start"])
    w["month"] = (w["week_start"] + pd.Timedelta(days=3)).dt.month
    return w


def week_window(iso_week: pd.Series, center: int, k: int = WINDOW) -> pd.Series:
    d = (iso_week - center).abs()
    return np.minimum(d, 52 - d) <= k


def add_temp_anomaly(w: pd.DataFrame) -> pd.DataFrame:
    """Weekly mean temperature minus the station's calibration-era mean for that
    time of year (ISO week +/- WINDOW), and the matching z-score."""
    w = w.copy()
    ok = w["temp_days_valid"] >= 6
    cal = w[ok & w["year"].isin(CALIBRATION)]
    rows = []
    for (sid, wk), _ in cal.groupby(["station_id", "iso_week"]):
        pool = cal[(cal["station_id"] == sid) & week_window(cal["iso_week"], wk)]["tavg_f"]
        rows.append((sid, wk, pool.mean(), pool.std()))
    clim = pd.DataFrame(rows, columns=["station_id", "iso_week", "tavg_clim_f", "tavg_sd_f"])
    w = w.merge(clim, on=["station_id", "iso_week"], how="left")
    w["temp_anom_f"] = (w["tavg_f"] - w["tavg_clim_f"]).where(ok)
    w["temp_anom_z"] = w["temp_anom_f"] / w["tavg_sd_f"]
    return w


def style(ax):
    for s in ("top", "right"):
        ax.spines[s].set_visible(False)
    for s in ("left", "bottom"):
        ax.spines[s].set_color(INK2)
    ax.tick_params(colors=INK2, labelsize=8)
    ax.grid(axis="y", color=GRID, linewidth=0.8)
    ax.set_axisbelow(True)
