#!/usr/bin/env python3
"""Measure city weather on an installed build or verify saved traces.

The views runs animate each weather, lighting and zoom combination for one
second. The comparison masks interleaved frames. Off and B are separate
unmasked tours. No install or device selection is done implicitly.
"""

import argparse
from collections import Counter, defaultdict
import csv
import gzip
import json
import os
from pathlib import Path
from statistics import mean, median, quantiles
import subprocess

from evidence import open_text

ROOT = Path(__file__).resolve().parents[1]
TREATMENTS = ("off", "A", "B")
ROUTES = {"views-off": "weatherViews", "views-B": "weatherViews",
          "comparison": "weatherCost", "off": "weather", "B": "weather"}


def run(target, identifier, kind, output):
    prefix = "SIMCTL_CHILD_" if target == "simulator" else ""
    env = {k: v for k, v in os.environ.items()
           if not k.startswith(("GLOBE_", "SIMCTL_CHILD_GLOBE_", "SIMCTL_CHILD_MTL_"))}
    if kind.endswith("off"):
        env[prefix + "GLOBE_DISABLE"] = "cityWeather"
    print(f"Running {kind} on {target}", flush=True)
    cmd = ["bash", f"tool/measure-{target}.sh", identifier, ROUTES[kind]]
    process = subprocess.run(cmd, cwd=ROOT, env=env, text=True, stdout=subprocess.PIPE)
    if process.returncode:
        raise RuntimeError(process.stdout)
    # devicectl also echoes the destination of its copy.
    matches = {Path(line.removeprefix("Results saved in ")) for line in process.stdout.splitlines()
               if line.endswith("/metrics.json")}
    if len(matches) != 1:
        raise RuntimeError(f"Expected one metrics path in {process.stdout}")
    report, = matches
    if not report.is_file():
        raise FileNotFoundError(report)
    raw = report.with_name("frames.csv")
    output.mkdir(parents=True, exist_ok=True)
    (output / (kind + ".json")).write_bytes(report.read_bytes())
    (output / (kind + ".csv.gz")).write_bytes(gzip.compress(raw.read_bytes(), mtime=0))
    return read(output, kind, "iOS Simulator" if prefix else "iOS device")


def read(output, kind, environment=None, *, allow_curtains=False):
    with open_text(output / (kind + ".json")) as report:
        data = json.load(report)
    with gzip.open(output / (kind + ".csv.gz"), "rt", newline="") as stream:
        rows = list(csv.DictReader(stream))
    if ((environment and data["environment"] != environment) or data["launchMode"] != ROUTES[kind]
            or data["route"] != "local-weather" or data["totals"]["drawCallbacks"] != len(rows)
            or data["totals"]["submitted"] != sum(bool(r["submitted_us"]) for r in rows)
            or data["totals"]["presented"] != sum(bool(r["presented_us"]) for r in rows)):
        raise ValueError(f"Incomplete or mismatched {kind} trace")
    labels = {r["city_weather"] for r in rows}
    if labels != (set(TREATMENTS) if kind == "comparison" else {kind.removeprefix("views-")}):
        raise ValueError(f"Unexpected treatments for {kind} {labels}")
    if any(int(r["weather_cells"]) or int(r["particles"]) or float(r["flash_intensity"])
           for r in rows if r["city_weather"] == "off"):
        raise ValueError("Off frame contains active local weather")
    if not kind.endswith("off") and not any(int(r["particles"]) for r in rows):
        # A serious or critical device is deliberately curtain-only after
        # warm-up. Preserve the strict study check unless the analyst
        # explicitly selects the recorded thermal fallback for inspection.
        if not (allow_curtains and data["environment"] == "iOS device"
                and data["thermalBeforeWarmup"] in ("serious", "critical")
                and all(r["thermal"] in ("serious", "critical") for r in rows)
                and any(int(r["weather_cells"]) for r in rows)
                and not any(float(r["flash_intensity"]) or int(r["thunder_request"]) for r in rows)):
            raise ValueError("No particles. Check Reduce Motion and thermal state.")
        print(f"{kind}: thermal fallback only. No timing of particles or flashes.")
    phases = {r["phase"] for r in rows}
    if len(phases) != (5 if ROUTES[kind] == "weather" else 18):
        raise ValueError(f"Incomplete route {phases}")
    return data, rows


def summary(values):
    if not values:
        return {}
    q = quantiles(values, n=100, method="inclusive") if len(values) > 1 else values * 99
    return {key: round(value / 1000, 5) for key, value in (
        ("p25", q[24]), ("p50", median(values)), ("p75", q[74]),
        ("p95", q[94]), ("p99", q[98]), ("mean", mean(values)))}


def views(rows):
    # Occasional dropped drawables remain visible as longer presentation
    # intervals. Never time across a camera cut or join separate scenes.
    metrics = {}
    for label in dict.fromkeys(r["phase"] for r in rows):
        values = [r for r in rows if r["phase"] == label]
        presented = [int(r["presented_us"]) for r in values if r["presented_us"]]
        deltas = [b - a for a, b in zip(presented, presented[1:])]
        if any(gap <= 0 for gap in deltas):
            raise ValueError(f"Non-monotonic clock in {label}")
        metrics[label] = {
            "draws": len(values), "presented": len(presented),
            "hz": sorted({int(r["hz"]) for r in values}),
            "thermal": sorted({r["thermal"] for r in values}),
            "presentation_ms": summary(deltas),
            "gpu_ms": summary([int(r["gpu_us"]) for r in values if r["gpu_us"]]),
            "max_particles": max(int(r["particles"]) for r in values),
            "peak_flash": max(float(r["flash_intensity"]) for r in values),
        }
    return metrics


def comparison(rows):
    # Average the two observations at mirrored positions in each group.
    # This cancels a linear change in clock speed or background load.
    # A change of scene, heat, quality or refresh invalidates that group.
    delta = defaultdict(lambda: defaultdict(list))
    half = len(TREATMENTS)
    width = 2 * half
    for i in range(0, len(rows) - width + 1, width):
        group = rows[i:i + width]
        keys = ("phase", "hz", "thermal", "quality", "sky_mix", "ground_mix",
                "surface_width", "surface_height")
        if any(len({r[key] for r in group}) != 1 for key in keys):
            continue
        if any(not r["gpu_us"] or float(r["gpu_us"]) <= 0 for r in group):
            continue
        order = [r["city_weather"] for r in group]
        if order[:half] != order[:half-1:-1] or set(order[:half]) != set(TREATMENTS):
            raise ValueError(f"Unexpected comparison order at frame {i}: {order}")
        pair = {k: mean(float(r["gpu_us"]) for r in group if r["city_weather"] == k)
                for k in TREATMENTS}
        phase = group[0]["phase"]
        for scope in ("all", phase.split("-")[1], phase):
            for k in TREATMENTS[1:]:
                delta[scope][k].append(pair[k] - pair["off"])
    if not delta:
        raise ValueError("No complete, comparable GPU groups")
    return {scope: {"groups": len(measures["A"]),
                    "paired_delta_ms": {k: summary(v) for k, v in measures.items()}}
            for scope, measures in delta.items()}


def describe(data, rows):
    counts = Counter(r["city_weather"] for r in rows)
    total = data["totals"]
    return {
        "environment": data["environment"], "system": data["system"],
        "pixels": data["drawablePixels"], "thermal": data["thermal"],
        "low_power": data["lowPower"], "hz": total["requestedHz"],
        "frames": counts, "submitted": total["submitted"], "presented": total["presented"],
        "submit_fps": total["submitFPS"], "present_fps": total["presentFPS"],
        "late_commits": total["submittedAfterTarget"], "over_25_ms": total["presentationIntervalsOver25MS"],
        "draw_interval_ms": total["drawIntervalMS"],
        "presentation_ms": total["presentationIntervalMS"],
        "gpu_ms": {k: summary([int(r["gpu_us"]) for r in rows
                               if r["city_weather"] == k and r["gpu_us"]]) for k in counts},
        "max_particles": max(int(r["particles"]) for r in rows),
        "peak_flash": max(float(r["flash_intensity"]) for r in rows),
        "thunder_requests": sum(int(r["thunder_request"]) for r in rows),
    }


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    targets = cli.add_mutually_exclusive_group(required=True)
    targets.add_argument("--simulator", metavar="UDID")
    targets.add_argument("--device", metavar="DEVICE_ID")
    targets.add_argument("--read", action="store_true", help="Use files only")
    cli.add_argument("--allow-curtains", action="store_true",
                     help="Read a serious or critical device trace with active curtains only")
    cli.add_argument("output", type=Path)
    cli.add_argument("--route", choices=ROUTES, action="append")
    args = cli.parse_args()
    if args.allow_curtains and not args.read:
        cli.error("--allow-curtains requires --read")
    result = {}
    env = None
    for kind in args.route or ROUTES:
        if args.read:
            data, rows = read(args.output, kind, env, allow_curtains=args.allow_curtains)
        else:
            data, rows = run("simulator" if args.simulator else "device",
                             args.simulator or args.device, kind, args.output)
        env = data["environment"]
        entry = describe(data, rows)
        if not kind.endswith("off") and entry["max_particles"] == 0:
            entry["thermal_fallback_only"] = True
        if kind.startswith("views-"):
            entry["views"] = views(rows)
        if kind == "comparison":
            entry["comparison"] = comparison(rows)
            print(env, "matched groups and differences", entry["comparison"]["all"])
        print(kind, entry["frames"], entry["gpu_ms"], "thunder", entry["thunder_requests"])
        result[kind] = entry
    name = "summary" if not args.route else "-".join(args.route) + "-summary"
    payload = json.dumps(result, indent=2, sort_keys=True) + "\n"
    if args.read and not (args.output / (next(iter(result)) + ".json")).exists():
        # Keep read-only, compressed evidence in a checkout unchanged.
        print(payload, end="")
    else:
        (args.output / (name + ".json")).write_text(payload)


if __name__ == "__main__":
    main()
