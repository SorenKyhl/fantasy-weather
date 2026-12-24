"""Backtest scoring methods for each position on held-out seasons.

Baselines come only from calibration seasons (2006-07..2017-18) and are frozen,
then every method scores the test seasons (2018-19..2025-26). For each city-week the
baseline "pool" is the same city's calibration weeks within +/-2 ISO weeks.

Writes analysis/scoring.md, analysis/figures/snow_win_rates.png and
data/processed/baselines.csv (frozen per-station, per-ISO-week baselines the app
can load directly).
"""
import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd

from common import C1, C2, C3, CALIBRATION, INK, INK2, ROOT, TEST, add_temp_anomaly, load_weekly, style, week_window

RNG = np.random.default_rng(7)
TARGET = 10.0  # points an average week should earn under rate-based methods
RATE_CAP = 50.0  # max points per inch
Z_CAP = 5.0
RARITY_CAP = 8.0  # log2 return period: 8 = a 1-in-256 week for that city & time of year

POSITIONS = {
    "snow": dict(col="snow_in", valid="snow_days_valid", need=7, months=(11, 12, 1, 2, 3), zero_inflated=True),
    "precip": dict(col="prcp_in", valid="prcp_days_valid", need=7, months=tuple(range(1, 13)), zero_inflated=True),
    "temp": dict(col="temp_abs_anom_f", valid="temp_days_valid", need=6, months=tuple(range(1, 13)), zero_inflated=False),
    "gust": dict(col="gust_max_mph", valid="wind_days_valid", need=6, months=tuple(range(1, 13)), zero_inflated=False),
}


def snow_tier(season_mean_in: float) -> str:
    if season_mean_in >= 50:
        return "heavy (50+ in)"
    if season_mean_in >= 20:
        return "moderate (20-50 in)"
    if season_mean_in >= 4:
        return "light (4-20 in)"
    return "rare (<4 in)"


def build_baselines(w: pd.DataFrame, pos: str, cfg: dict) -> pd.DataFrame:
    ok = (w[cfg["valid"]] >= cfg["need"]) & w["month"].isin(cfg["months"])
    cal = w[ok & w["winter_season"].isin(CALIBRATION)]
    rows = []
    for sid, g in cal.groupby("station_id"):
        season_mean = g[cfg["col"]].mean()
        for wk in range(1, 54):
            pool = g[week_window(g["iso_week"], wk)][cfg["col"]].dropna().values
            if len(pool) < 20:
                continue
            q = np.quantile(pool, [0.5, 0.9, 0.99])
            rows.append(
                dict(position=pos, station_id=sid, iso_week=wk, n=len(pool), mean=pool.mean(), sd=pool.std(ddof=1),
                     p_zero=(pool == 0).mean(), p50=q[0], p90=q[1], p99=q[2], season_week_mean=season_mean,
                     log_mean=np.log1p(pool).mean(), log_sd=np.log1p(pool).std(ddof=1), pool=pool)
            )
    return pd.DataFrame(rows)


def score(x: float, b: pd.Series, method: str, zero_inflated: bool, tier_rate: float | None = None) -> float:
    pool = b["pool"]
    if method == "raw":
        return x
    if method == "tier_rate":
        return x * tier_rate
    if method == "city_rate":
        return x * min(TARGET / b["season_week_mean"], RATE_CAP) if b["season_week_mean"] > 0 else 0.0
    if method == "zscore":
        return float(np.clip((x - b["mean"]) / b["sd"], -Z_CAP, Z_CAP)) if b["sd"] > 0 else 0.0
    if method == "log_z_floor0":
        return float(np.clip((np.log1p(x) - b["log_mean"]) / b["log_sd"], 0, Z_CAP)) if b["log_sd"] > 0 else 0.0
    if method == "percentile":
        if zero_inflated and x == 0:
            return 0.0
        below, ties = (pool < x).mean(), (pool == x).mean()
        return 10 * (below + ties / 2)
    if method == "rarity":
        if zero_inflated and x == 0:
            return 0.0
        # chance a week this big or bigger happens, with +1 smoothing so unseen weeks are finite
        p = ((pool >= x).sum() + 1) / (len(pool) + 2)
        return float(min(np.log2(1 / p), RARITY_CAP))
    raise ValueError(method)


METHODS = {
    "snow": ["raw", "tier_rate", "city_rate", "zscore", "log_z_floor0", "percentile", "rarity"],
    "precip": ["raw", "city_rate", "zscore", "log_z_floor0", "percentile", "rarity"],
    "temp": ["raw", "zscore", "percentile", "rarity"],
    "gust": ["raw", "zscore", "percentile", "rarity"],
}
LABELS = {
    "raw": "Raw units (1 pt per in / F / mph)",
    "tier_rate": "Climate-tier points per inch",
    "city_rate": "City points per inch (capped)",
    "zscore": "Z-score (capped +/-5)",
    "log_z_floor0": "Z-score of log(1+x), floor 0",
    "percentile": "Percentile x10 (zero week = 0)",
    "rarity": "Rarity: log2 return period (zero week = 0)",
}


def backtest(w: pd.DataFrame, pos: str, cfg: dict, base: pd.DataFrame):
    ok = (w[cfg["valid"]] >= cfg["need"]) & w["month"].isin(cfg["months"])
    test = w[ok & w["winter_season"].isin(TEST)][["station_id", "city", "winter_season", "week_start", "iso_week", cfg["col"]]]
    test = test.merge(base, on=["station_id", "iso_week"])
    # only stations with decent coverage in both periods
    cov = test.groupby("station_id").size()
    keep = cov[cov >= 0.7 * cov.max()].index
    if pos == "snow":
        # a city needs at least 5 snowy calibration weeks to be a Snowfall-eligible pick
        cal = w[(w[cfg["valid"]] >= 7) & w["month"].isin(cfg["months"]) & w["winter_season"].isin(CALIBRATION)]
        snowy = cal[cal[cfg["col"]] >= 0.1].groupby("station_id").size()
        keep = keep.intersection(snowy[snowy >= 5].index)
    test = test[test["station_id"].isin(keep)].copy()

    tier_rate = {}
    if pos == "snow":
        st = base.groupby("station_id")["season_week_mean"].first().mul(21.6)  # ~21.6 weeks Nov-Mar
        test["tier"] = test["station_id"].map(st.map(snow_tier))
        tier_week_mean = base.groupby("station_id")["season_week_mean"].first().groupby(st.map(snow_tier)).mean()
        tier_rate = {t: min(TARGET / m, RATE_CAP) if m > 0 else RATE_CAP for t, m in tier_week_mean.items()}
    for m in METHODS[pos]:
        test[m] = [
            score(x, b, m, cfg["zero_inflated"], tier_rate.get(b.get("tier")) if pos == "snow" else None)
            for x, (_, b) in zip(test[cfg["col"]], test.iterrows())
        ]
    return test


def summarize(test: pd.DataFrame, methods: list[str], col: str) -> tuple[pd.DataFrame, pd.DataFrame]:
    rows, city_rows = [], []
    weeks = test.groupby("week_start")
    for m in methods:
        per_city = test.groupby("city")[m].agg(["mean", "std"])
        live = test[test[col] > 0].groupby("city")[m].mean()
        zero = test.groupby("city")[m].apply(lambda s: (s <= 0).mean())
        # share of a season's points earned in its single best week (cities with positive totals)
        def top_share(g):
            pos = g[m].clip(lower=0)
            return pos.max() / pos.sum() if pos.sum() > 0 else np.nan
        top = test.groupby(["city", "winter_season"]).apply(top_share, include_groups=False).groupby("city").median()
        # head-to-head: each city vs every other city in the same week (ties = half)
        wins = {}
        for _, g in weeks:
            v = g.set_index("city")[m]
            if len(v) < 2:
                continue
            r = v.rank(method="average")
            share = (r - 1) / (len(v) - 1)
            for c, s in share.items():
                wins.setdefault(c, []).append(s)
        wr = pd.Series({c: np.mean(s) for c, s in wins.items()})
        city_rows.append(pd.DataFrame({"method": m, "mean_pts": per_city["mean"], "mean_pts_when_active": live, "sd_pts": per_city["std"],
                                        "zero_pt_weeks": zero, "top_week_share": top, "win_rate": wr}))
        rows.append({
            "Method": LABELS[m],
            "city avg points/week (min - median - max)": f"{per_city['mean'].min():.1f} - {per_city['mean'].median():.1f} - {per_city['mean'].max():.1f}",
            "avg points in weeks it snowed/rained (min - median - max)": f"{live.min():.1f} - {live.median():.1f} - {live.max():.1f}",
            "city win rate range": f"{wr.min():.0%} - {wr.max():.0%}",
            "win rate SD (lower = more balanced)": wr.std(),
            "median zero-point weeks": zero.median(),
            "median best-week share of season": top.median(),
            "best city": wr.idxmax(),
            "worst city": wr.idxmin(),
        })
    return pd.DataFrame(rows).set_index("Method"), pd.concat(city_rows).reset_index(names="city")


def md(df: pd.DataFrame, pct=(), dec=2) -> str:
    cols = list(df.columns)
    out = ["| " + " | ".join([df.index.name or ""] + cols) + " |", "|" + "---|" * (len(cols) + 1)]
    for i, r in df.iterrows():
        cells = [str(i)]
        for c in cols:
            v = r[c]
            if isinstance(v, str):
                cells.append(v)
            elif pd.isna(v):
                cells.append("")
            elif c in pct:
                cells.append(f"{v:.0%}")
            else:
                cells.append(f"{v:.{dec}f}")
        out.append("| " + " | ".join(cells) + " |")
    return "\n".join(out)


def main() -> None:
    w = add_temp_anomaly(load_weekly())
    w["temp_abs_anom_f"] = w["temp_anom_f"].abs()
    sections, all_base, city_tables = [], [], {}
    for pos, cfg in POSITIONS.items():
        base = build_baselines(w, pos, cfg)
        all_base.append(base.drop(columns="pool"))
        test = backtest(w, pos, cfg, base)
        summ, per_city = summarize(test, METHODS[pos], cfg["col"])
        city_tables[pos] = per_city
        summ.index.name = "Method"
        if not cfg["zero_inflated"]:
            summ = summ.drop(columns="avg points in weeks it snowed/rained (min - median - max)")
        sections.append((pos, test["city"].nunique(), test["week_start"].nunique(), summ))
        print(pos, "\n", summ.round(2).to_string(), "\n")

    b = pd.concat(all_base).round(4)
    b.to_csv(ROOT / "data/processed/baselines.csv", index=False)

    # Snow: per-city win rate under three contrasting methods
    pc = city_tables["snow"]
    order = pc[pc.method == "raw"].set_index("city")["win_rate"].sort_values()
    fig, ax = plt.subplots(figsize=(8, 10))
    for m, color, lab in [("raw", C1, "Raw inches"), ("zscore", C2, "Z-score"), ("rarity", C3, "Rarity (hurdle)")]:
        v = pc[pc.method == m].set_index("city")["win_rate"].reindex(order.index)
        ax.scatter(v.values, range(len(v)), s=36, color=color, label=lab, zorder=3, edgecolors="white", linewidths=1.5)
    ax.axvline(0.5, color=INK2, lw=1, ls="--")
    ax.set_yticks(range(len(order)))
    ax.set_yticklabels(order.index, fontsize=8, color=INK)
    ax.set_xlabel("share of same-week opponents outscored (test seasons 2018-19 to 2025-26)", fontsize=8, color=INK2)
    ax.set_xlim(0, 1)
    style(ax)
    ax.grid(axis="x", color="#e6e6e6")
    ax.legend(frameon=False, fontsize=8, loc="lower right")
    ax.set_title("Snowfall position: does every city have a chance?", fontsize=10, color=INK, loc="left")
    fig.tight_layout()
    fig.savefig(ROOT / "analysis/figures/snow_win_rates.png", dpi=160)

    pc.round(3).to_csv(ROOT / "analysis/snow_scores_by_city.csv", index=False)

    titles = {"snow": "Snowfall (Nov-Mar)", "precip": "Precipitation (all year)",
              "temp": "Temperature (absolute weekly anomaly)", "gust": "Peak wind gust (all year)"}
    body = []
    for pos, ncity, nweek, summ in sections:
        body.append(f"### {titles[pos]}\n\n{ncity} cities, {nweek} test weeks.\n\n"
                    + md(summ, pct=("median zero-point weeks", "median best-week share of season")))
    (ROOT / "analysis/scoring.md").write_text(
        "# Scoring method backtest\n\nGenerated by `scripts/score_methods.py`. Baselines are frozen from "
        "calibration seasons 2006-07 to 2017-18 and every method scores the held-out seasons "
        "2018-19 to 2025-26. **Win rate** is the share of other cities a city outscored in the same "
        "week; 50% for everyone would be perfectly balanced. Per-city numbers for snow are in "
        "`analysis/snow_scores_by_city.csv`.\n\n![Snow win rates](figures/snow_win_rates.png)\n\n"
        + "\n\n".join(body) + "\n")


if __name__ == "__main__":
    main()
