"""Is weekly snowfall (or rain, temperature, wind) Gaussian enough for z-scores?

Writes analysis/distributions.md and figures in analysis/figures/.
"""
import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
from scipy import stats

from common import C1, C2, INK, INK2, ROOT, WINTER_MONTHS, add_temp_anomaly, load_weekly, style

OUT = ROOT / "analysis"
FIG = OUT / "figures"


def describe(x: pd.Series) -> dict:
    x = x.dropna()
    nz = x[x > 0]
    sd = x.std()
    return {
        "weeks": len(x),
        "mean": x.mean(),
        "sd": sd,
        "zero_weeks_pct": 100 * (x == 0).mean(),
        "skew": stats.skew(x) if sd > 0 else np.nan,
        "max": x.max(),
        "max_z": (x.max() - x.mean()) / sd if sd > 0 else np.nan,
        "share_beyond_3sd_pct": 100 * ((x - x.mean()) / sd > 3).mean() if sd > 0 else np.nan,
        "shapiro_p": stats.shapiro(x).pvalue if len(x) >= 20 and sd > 0 else np.nan,
        "shapiro_p_log_nonzero": stats.shapiro(np.log(nz)).pvalue if len(nz) >= 20 else np.nan,
    }


def md_table(df: pd.DataFrame, fmt: dict) -> str:
    cols = list(df.columns)
    lines = ["| " + " | ".join([df.index.name or ""] + cols) + " |", "|" + "---|" * (len(cols) + 1)]
    for idx, row in df.iterrows():
        cells = [str(idx)]
        for c in cols:
            v = row[c]
            cells.append("" if pd.isna(v) else fmt.get(c, "{:.2f}").format(v))
        lines.append("| " + " | ".join(cells) + " |")
    return "\n".join(lines)


def main() -> None:
    FIG.mkdir(parents=True, exist_ok=True)
    w = add_temp_anomaly(load_weekly())
    win = w[w["month"].isin(WINTER_MONTHS) & (w["winter_season"] >= 2007) & (w["winter_season"] <= 2026)]

    # --- Snow, weekly, Nov-Mar, complete weeks only
    snow = win[win["snow_days_valid"] == 7]
    snow_stats = pd.DataFrame({c: describe(g["snow_in"]) for c, g in snow.groupby("city")}).T
    snow_stats = snow_stats[snow_stats["weeks"] >= 200].sort_values("mean", ascending=False)
    snow_stats.index.name = "City"

    # Season totals (Nov-Mar), only seasons with every week complete
    seas = snow.groupby(["city", "winter_season"]).agg(total=("snow_in", "sum"), n=("snow_in", "size"))
    seas = seas[seas["n"] >= 20].reset_index()
    seas_stats = seas.groupby("city")["total"].agg(
        seasons="size", mean="mean", sd="std",
        shapiro_p=lambda s: stats.shapiro(s).pvalue if s.std() > 0 and len(s) >= 8 else np.nan,
        skew=lambda s: stats.skew(s) if s.std() > 0 else np.nan,
    )

    # --- Rain (all-year precipitation), weekly
    pr = w[(w["prcp_days_valid"] == 7) & w["winter_season"].between(2007, 2026)]
    pr_stats = pd.DataFrame({c: describe(g["prcp_in"]) for c, g in pr.groupby("city")}).T
    # --- Temperature anomaly, weekly
    te = w[w["temp_anom_f"].notna() & w["winter_season"].between(2007, 2026)]
    te_stats = pd.DataFrame({c: describe(g["temp_anom_z"]) for c, g in te.groupby("city")}).T
    # --- Peak gust, weekly
    gu = w[(w["wind_days_valid"] >= 6) & w["winter_season"].between(2007, 2026)]
    gu_stats = pd.DataFrame({c: describe(g["gust_max_mph"]) for c, g in gu.groupby("city")}).T

    def summary(name, s):
        return {
            "quantity": name,
            "cities": len(s),
            "median zero-weeks %": s["zero_weeks_pct"].median(),
            "median skew": s["skew"].median(),
            "median largest z": s["max_z"].median(),
            "median % weeks beyond +3 SD (normal: 0.13%)": s["share_beyond_3sd_pct"].median(),
            "cities passing Shapiro-Wilk (p>0.05)": int((s["shapiro_p"] > 0.05).sum()),
        }

    comp = pd.DataFrame(
        [
            summary("Snowfall, weekly total (Nov-Mar)", snow_stats),
            summary("Precipitation, weekly total", pr_stats),
            summary("Temperature anomaly, weekly mean (z)", te_stats),
            summary("Peak gust, weekly max", gu_stats),
        ]
    ).set_index("quantity")
    comp.index.name = "Quantity"

    # --- Figures
    picks = ["Buffalo", "Denver", "Atlanta", "San Antonio"]
    fig, axes = plt.subplots(1, 4, figsize=(12, 2.8))
    for ax, city in zip(axes, picks):
        x = snow[snow["city"] == city]["snow_in"]
        mu, sd = x.mean(), x.std()
        bins = np.linspace(0, max(x.max(), 1), 25)
        ax.hist(x, bins=bins, color=C1, edgecolor="white", linewidth=1)
        xs = np.linspace(max(-2 * sd + mu, bins[0] - 1), x.max(), 200)
        width = bins[1] - bins[0]
        ax.plot(xs, len(x) * width * stats.norm.pdf(xs, mu, sd), color=C2, lw=2)
        ax.set_yscale("log")
        ax.set_ylim(0.7, len(x) * 1.5)
        ax.set_title(f"{city}: {100*(x==0).mean():.0f}% of weeks zero", fontsize=9, color=INK, loc="left")
        ax.set_xlabel("weekly snowfall (in)", fontsize=8, color=INK2)
        ax.set_ylabel("weeks (log scale)" if city == picks[0] else "", fontsize=8, color=INK2)
        style(ax)
    axes[0].text(0.98, 0.92, "normal curve with\nsame mean & SD", transform=axes[0].transAxes,
                 ha="right", va="top", fontsize=7, color=C2)
    fig.suptitle("Weekly snowfall, Nov-Mar 2006-07 to 2025-26 (complete weeks)", fontsize=10, color=INK, x=0.01, ha="left")
    fig.tight_layout()
    fig.savefig(FIG / "snow_weekly_hist.png", dpi=160)

    fig, axes = plt.subplots(1, 3, figsize=(10, 3.2))
    series = [
        ("Snowfall z (Buffalo)", (lambda x: (x - x.mean()) / x.std())(snow[snow.city == "Buffalo"]["snow_in"])),
        ("Precipitation z (Seattle)", (lambda x: (x - x.mean()) / x.std())(pr[pr.city == "Seattle"]["prcp_in"])),
        ("Temp anomaly z (Chicago)", te[te.city == "Chicago"]["temp_anom_z"]),
    ]
    for ax, (title, z) in zip(axes, series):
        z = np.sort(z.dropna().values)
        q = stats.norm.ppf((np.arange(1, len(z) + 1) - 0.5) / len(z))
        ax.plot([-4, 4], [-4, 4], color=INK2, lw=1, ls="--")
        ax.scatter(q, z, s=8, color=C1, alpha=0.6, linewidths=0)
        ax.set_title(title, fontsize=9, color=INK, loc="left")
        ax.set_xlabel("expected if normal", fontsize=8, color=INK2)
        ax.set_ylabel("observed z", fontsize=8, color=INK2)
        ax.set_xlim(-4, 4)
        style(ax)
    fig.suptitle("Q-Q plots: points on the dashed line mean z-scores behave", fontsize=10, color=INK, x=0.01, ha="left")
    fig.tight_layout()
    fig.savefig(FIG / "qq_compare.png", dpi=160)

    # --- Markdown
    f2 = {"weeks": "{:.0f}", "zero_weeks_pct": "{:.0f}%", "share_beyond_3sd_pct": "{:.1f}%",
          "shapiro_p": "{:.1g}", "shapiro_p_log_nonzero": "{:.2g}", "max_z": "{:.1f}", "skew": "{:.1f}"}
    snow_tbl = snow_stats[["weeks", "mean", "sd", "zero_weeks_pct", "skew", "max", "max_z", "share_beyond_3sd_pct", "shapiro_p_log_nonzero"]].join(
        seas_stats[["seasons", "mean", "sd", "shapiro_p"]].rename(columns=lambda c: f"season_{c}"))
    snow_tbl = snow_tbl.rename(columns={"mean": "wk_mean_in", "sd": "wk_sd_in", "max": "wk_max_in"})
    snow_tbl.index.name = "City"
    f2.update({"season_seasons": "{:.0f}", "season_mean": "{:.1f}", "season_sd": "{:.1f}", "season_shapiro_p": "{:.2f}"})

    text = f"""# Is weather Gaussian enough for z-scores?

Generated by `scripts/analyze_distributions.py` from `data/processed/weekly.csv.gz`
(NOAA GHCN-Daily, winter seasons 2006-07 to 2025-26, complete weeks only).

## Short answer

**Weekly snowfall is not Gaussian, and a plain z-score is a poor fit for it.** It is
zero-inflated (most cities have no snow in most weeks) and heavily right-skewed. A
normal distribution expects 0.13% of weeks beyond +3 SD; weekly snowfall puts a
median of {comp.iloc[0, 3]:.1f}% of weeks there, and the largest weeks land at
{comp.iloc[0, 2]:.0f}+ SD. No snowy city passes a normality test.

**Weekly temperature anomaly is close to Gaussian**, so a z-score works well for the
Temperature position. Precipitation and peak gust sit in between: skewed but not
zero-inflated in most places.

![Weekly snowfall histograms](figures/snow_weekly_hist.png)

![Q-Q plots](figures/qq_compare.png)

## Comparison by quantity

{md_table(comp, {"cities": "{:.0f}", "median zero-weeks %": "{:.0f}%", "median skew": "{:.1f}", "median largest z": "{:.1f}", "median % weeks beyond +3 SD (normal: 0.13%)": "{:.1f}%", "cities passing Shapiro-Wilk (p>0.05)": "{:.0f}"})}

## What this means for scoring

- **Snowfall:** use a two-part ("hurdle") score. Zero snow scores zero; a nonzero week
  is scored by how rare it is for that city and time of year (percentile or return
  period). Nonzero snow amounts are roughly log-normal / gamma
  (`shapiro_p_log_nonzero` below is often > 0.05), so a gamma or log-normal fit can
  smooth the tail for cities with few snowy weeks.
- **Season totals** are much closer to normal for snowy cities (see `season_shapiro_p`),
  so z-scores are reasonable for a season-long snow prop or a standings tiebreak, just
  not for weekly scoring.
- **Temperature:** z-score of the weekly anomaly is fine. Absolute value rewards both
  warm and cold extremes, per the README.
- **Precipitation and gust:** percentile or log-transform before z. Raw z overweights
  single storms.

## Snowfall detail by city

Weekly stats are Nov-Mar. Season columns are Nov-Mar totals for seasons with at least
20 complete weeks. Cities with fewer than 200 complete snow weeks are left out (see
`analysis/data-quality.md`).

{md_table(snow_tbl, f2)}
"""
    (OUT / "distributions.md").write_text(text)
    print(comp.round(2).to_string())


if __name__ == "__main__":
    main()
