#!/usr/bin/env python3
"""Join one screens report and its matching raw Metal trace, without a device."""
import argparse
import csv
import json
from itertools import groupby
from math import ceil
from pathlib import Path


def percentile(rows, field, q):
    values = sorted(int(row[field]) for row in rows if row[field])
    return round(values[ceil(q * len(values)) - 1] / 1000, 3) if values else None


def summarize(report, trace, wet=False):
    with trace.open() as source:
        rows = list(csv.DictReader(source))
    stats = report["globe"]
    totals = stats["totals"]
    if (len(rows) != totals["drawCallbacks"] or
            sum(bool(row["presented_us"]) for row in rows) != totals["presented"]):
        raise ValueError("Report and trace frame counts differ")
    sizes = {(row["surface_width"], row["surface_height"])
             for row in rows if row["submitted_us"]}
    if len(sizes) > 1:
        print("WARNING: drawable resized during this run", sorted(sizes))
    result = {}
    print("Sheet/camera samples", sum(r["sheet_active"] == "1" for r in rows),
          sum(r["camera_moving"] == "1" for r in rows))
    # Flutter starts at approximately +0.5 seconds on the Metal clock.
    # Classify by the actual native edges, not by script sleeps.
    for row in rows:
        if not row["submitted_us"]:
            continue
        if row["camera_moving"] == "1":
            phase = "camera"
        elif row["sheet_active"] == "1":
            phase = "sheet alone"
        elif int(row["local_clouds"]) or int(row["particles"]):
            phase = "close weather"
        else:
            phase = "other"
        key = (phase, row["hz"])
        result.setdefault(key, []).append(row)
    print(report["route"], stats["dateUTC"], stats["thermal"], stats["renderQuality"])
    print("Flutter raster", report["flutter"]["rasterMS"])
    print("Flutter gaps", report["flutter"]["intervalMS"])
    print("actual presentations", totals["presented"], "draws skipped", totals["skipped"],
          "late commits", totals["submittedAfterTarget"], "over budget", totals["gpuOverBudget"])
    print("stage  Hz   n   over   GPU median / p95 / max, ms    reuses   peak particles")
    count = 0
    for (phase, rate), frames in result.items():
        count += len(frames)
        # CSV timings are rounded to microseconds. The phone's overall
        # count (above) uses unrounded timestamps and is authoritative.
        over = sum(int(row["gpu_us"] or 0) * int(rate) > 1_000_000 for row in frames)
        costs = [percentile(frames, "gpu_us", q) for q in (0.5, 0.95, 1)]
        reused = sum(row.get("scenery_reused") == "1" for row in frames)
        print(phase, rate, len(frames), over, *costs, reused,
              max(int(row["particles"]) for row in frames))
    if count != totals["submitted"]:
        raise ValueError("Wrong submitted frame count")
    # Pairs inside one moving span at one request rate exclude pauses
    # and the first interval straddling a change in display cadence.
    intervals = []
    for (moving, rate), run in groupby(rows, key=lambda r: (r["camera_moving"], r["hz"])):
        if moving == "1":
            times = [int(r["presented_us"]) for r in run if r["presented_us"]]
            intervals.extend((b - a) / 1000 for a, b in zip(times, times[1:]))
    if intervals:
        intervals.sort()
        print("Moving presentation median / p95 / max, ms",
              *(round(intervals[ceil(q * len(intervals)) - 1], 3) for q in (.5, .95, 1)))
        print("Moving intervals above 17 ms", sum(v > 17 for v in intervals))
    # Use the animation clock. The display callback can precede it by
    # one interval, which changes as the stationary planet eases to 30 Hz.
    first = None
    last_close = 0
    active_drops = False
    wet_drags = 0
    for row in rows:
        at = int(row["camera_us"])
        if row["camera_moving"] == "1" or row["sheet_active"] == "1":
            first = at if first is None else first
            if int(row["local_clouds"]) or int(row["particles"]):
                if at - first > 150_000:
                    raise ValueError(f"Close weather survived motion at {at / 1e6}s")
                last_close = max(last_close, at - first)
                if row["sheet_active"] == "1" and int(row["particles"]):
                    active_drops = True
            elif active_drops and at - first > 150_000 and row["sheet_active"] == "1":
                wet_drags += 1
                active_drops = False
        else:
            active_drops = False
            first = None
    if report["route"] == "duel" and not any(
        r["city_weather"] == "arc" and r["instances"] == "2" for r in rows
    ):
        raise ValueError("No isolated duel pair in this trace")
    print("Last close sample during motion, ms", last_close / 1000)
    print("Active particle trails retired during a sheet move", wet_drags)
    if wet and not (wet_drags >= 2 and any(
        int(r["particles"]) > 0 and r["sheet_active"] == r["camera_moving"] == "0"
        for r in rows
    )):
        raise ValueError("No wet hold and sheet fade. Check the selected city and replay.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", type=Path, help="screens-ROUTE.json")
    parser.add_argument("trace", type=Path, help="matching globe-frames.csv")
    parser.add_argument("--wet", action="store_true", help="Require a wet card drag and fade")
    args = parser.parse_args()
    summarize(json.loads(args.report.read_text()), args.trace, args.wet)
