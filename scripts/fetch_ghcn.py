"""Download full daily histories for every station in data/stations.csv.

Source: NOAA NCEI Global Historical Climatology Network - Daily (GHCN-Daily),
one CSV per station. No API token needed. Files land in data/raw/ghcnd/
(gitignored). Re-run any time; existing files are refreshed only with --refresh.
"""
import argparse
import csv
import pathlib
import sys
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[1]
URL = "https://www.ncei.noaa.gov/data/global-historical-climatology-network-daily/access/{}.csv"


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--refresh", action="store_true", help="re-download existing files")
    args = ap.parse_args()
    out_dir = ROOT / "data/raw/ghcnd"
    out_dir.mkdir(parents=True, exist_ok=True)
    with open(ROOT / "data/stations.csv") as f:
        stations = list(csv.DictReader(f))
    for s in stations:
        sid = s["station_id"]
        dest = out_dir / f"{sid}.csv"
        if dest.exists() and not args.refresh:
            continue
        print(f"fetching {sid} {s['city']}", file=sys.stderr)
        tmp = dest.with_suffix(".part")
        urllib.request.urlretrieve(URL.format(sid), tmp)
        tmp.rename(dest)
    print(f"{len(stations)} stations in {out_dir}", file=sys.stderr)


if __name__ == "__main__":
    main()
