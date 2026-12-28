#!/usr/bin/env python3
"""Read the 100× fill and pan trace. Use presentation times on hardware."""
import argparse
import csv
from collections import Counter
import json
from math import ceil
from pathlib import Path

from evidence import companion, open_text


def distribution(values):
    values = sorted(values)
    if not values:
        return {"count": 0}
    return dict(count=len(values), **{
        label: round(values[ceil(len(values)*p)-1], 3)
        for label, p in (("median", .5), ("p95", .95), ("p99", .99), ("max", 1))
    })


def analyze(rows, report):
    if report["route"] != "metro-tiles-pan" or len(rows) != report["totals"]["drawCallbacks"]:
        raise ValueError("Expected a complete metro run")
    hardware = report["environment"] == "iOS device"
    timestamp = "presented_us" if hardware else "draw_us"
    valid = [r for r in rows if r[timestamp] and r["submitted_us"]]
    lens = {float(r["lens"]) for r in valid}
    if not valid or min(lens) < 99.99 or max(lens) > 100.01:
        raise ValueError("Missing observations at 100×")
    if max(int(r["pages"]) for r in valid) == 0:
        raise ValueError("No satellite pages reached the renderer")
    intervals, adjacent, late = [], [], []
    for previous, current in zip(valid, valid[1:]):
        ms = (int(current[timestamp])-int(previous[timestamp]))/1000
        if ms <= 0:
            raise ValueError("Nonmonotonic clock")
        intervals.append(ms)
        if int(previous["uploads"]) or int(current["uploads"]):
            adjacent.append(ms)
            if ms > 1500/int(previous["hz"]):
                late.append(dict(second=int(current[timestamp])/1e6, gapMS=ms, phase=current["phase"]))
    peak = {k[:-6]: round(max(int(r[k]) for r in valid)/1048576, 2)
            for k in valid[0] if k.endswith("_bytes")}
    transitions = [(round(int(r["draw_us"])/1e6, 3), r["thermal"], int(r["hz"]))
                   for i, r in enumerate(rows)
                   if not i or (r["thermal"],r["hz"]) != (rows[i-1]["thermal"],rows[i-1]["hz"])]
    return {
        "clock": timestamp, "intervalMS": distribution(intervals),
        "frequencyHz": round(1000*len(intervals)/sum(intervals), 3),
        "adjacentToUploadMS": distribution(adjacent),
        "arrivalGapsOver1_5Frames": late,
        "framesWithoutTimestampOrSubmission": len(rows)-len(valid),
        "thermalAndRequest": transitions, "peakMiB": peak if peak["resident"] else None,
        "uploadHistogram": dict(Counter(r["uploads"] for r in valid)),
        "peakPages": max(int(r["pages"]) for r in valid),
        "network": int(valid[-1]["network_pages"]), "cache": int(valid[-1]["cached_pages"]),
        "unavailable": int(valid[-1]["unavailable"]),
        "gpuMS": distribution(int(r["gpu_us"])/1000 for r in valid if r["gpu_us"])
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("csv", type=Path)
    args = parser.parse_args()
    with open_text(args.csv) as f:
        rows = list(csv.DictReader(f))
    with open_text(companion(args.csv)) as f:
        print(json.dumps(analyze(rows, json.load(f)), indent=2))
