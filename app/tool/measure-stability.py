#!/usr/bin/env python3
"""Compare fixed and subpixel-stepped iOS captures. Needs NumPy and Pillow.

Use a booted iPhone 18 Pro simulator with the globe installed. The capture
helper keeps the originals under .cache/. The JSON goes to standard output.
"""
from pathlib import Path
from uuid import UUID
import argparse
import json
import os
import subprocess

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
# Latitude, longitude, magnification, step in degrees, UTC hour and minute.
VIEWS = [(24, -81, 1, .015, "22:36"),
         (42, 12, 5.7, .004, "23:00"),
         (5, -178, 2.3, .007, "00:00"),
         (42, -129, 6.33, .002, "18:18"),
         (35.8, -113.8, 6.28, .002, "18:20")]


def read(path):
    with Image.open(path) as frame:
        if frame.size != (1206, 2622):
            raise ValueError("Expected 1206 × 2622 portrait captures")
        # The simulator alternates its cutout mask between some app launches.
        return np.asarray(frame.convert("RGB"))[160:]


def luma(image):
    return (image[..., 0] * np.float32(.2126) + image[..., 1] * np.float32(.7152)
            + image[..., 2] * np.float32(.0722))


def measure(paths):
    if len(paths) != 10:
        raise ValueError("Expected a duplicate then nine consecutive positions")
    fixed = read(paths[0])
    repeat = read(paths[1])
    frames = [luma(repeat)] + [luma(read(path)) for path in paths[2:]]
    # Keep a consistent set of lit pixels throughout the pass.
    mask = frames[4] > 5
    if not mask.any():
        raise ValueError("No visible pixels")
    excursions = []
    for previous, current, after in zip(frames, frames[1:], frames[2:]):
        left, right = previous - current, after - current
        # Count only a local peak or trough. A smooth ramp has zero excursion.
        flip = np.where(left * right > 0, np.minimum(np.abs(left), np.abs(right)), 0)
        excursions.append(flip[mask])
    values = np.concatenate(excursions)
    return {
        "differentPixelsAtRest": int(np.any(fixed != repeat, axis=2).sum()),
        "samples": int(values.size),
        "excursionP999": round(float(np.percentile(values, 99.9)), 3),
        "excursionMax": round(float(values.max()), 3),
        "excursionsAbove16": int((values > 16).sum()),
    }


def capture(sim, view, efficient=False):
    lat, lon, zoom, step, utc = view
    time = f"2026-12-27T{utc}:00Z"
    env = dict(os.environ, SIMCTL_CHILD_GLOBE_ENABLE="efficient" if efficient else "",
               SIMCTL_CHILD_GLOBE_DISABLE="")
    for i in (0, *range(9)):
        pose = f"{lat},{lon + i * step:.6f},{zoom}"
        output = subprocess.check_output(
            ["tool/capture-simulator.sh", sim, "6", pose, time, "3.19"],
            cwd=ROOT, env=env, text=True)
        yield Path(output.splitlines()[-1])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('simulator', type=UUID)
    parser.add_argument('--efficient', action='store_true', help='test the 2× drawable')
    args = parser.parse_args()
    simulator = str(args.simulator).upper()
    results = []
    for view in VIEWS:
        results.append({"view": view, **measure(list(capture(simulator, view, args.efficient)))})
    print(json.dumps(results, indent=2))
