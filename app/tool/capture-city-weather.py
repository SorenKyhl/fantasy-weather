#!/usr/bin/env python3
"""Export the matched city weather look study from a booted simulator."""

import argparse
import os
from pathlib import Path
import re
import subprocess
from uuid import UUID

ROOT = Path(__file__).resolve().parents[1]
# Keep the rain-facing, Buffalo and KMSY cameras in sync with WeatherComparison.
POSES = {
    "rain": ("10,-73,1.02", "40.3,-68.82,4.65", "45.42,-68.82,16"),
    "snow": ("8.1,-86,1.02", "38.4,-78.7367,4.65", "43.56,-78.7367,16"),
    "lightning": ("-4,-90,1.02", "25.65,-90.2778,4.65", "30.64,-90.2778,16"),
}
LIGHT = {"day": "2026-05-24T21:02:00Z", "night": "2026-05-24T05:18:00Z"}
ZOOM = ("orbit", "mid", "tilt")
VERSIONS = ("A", "B", "C")


def capture(sim, output, version, weather, zoom, light, still):
    env = {k: v for k, v in os.environ.items() if not k.startswith("SIMCTL_CHILD_GLOBE_")}
    env.update({
        "SIMCTL_CHILD_MTL_DEBUG_LAYER": "1",
        "SIMCTL_CHILD_GLOBE_DISABLE": "radar,lightning",
        "SIMCTL_CHILD_GLOBE_METRIC": "snow" if weather == "snow" else "rain",
        "SIMCTL_CHILD_GLOBE_LOCAL_STUDY": weather,
        "SIMCTL_CHILD_GLOBE_LOCAL_VARIANT": version,
        "SIMCTL_CHILD_GLOBE_LOCAL_STILL": "1" if still else "0",
    })
    name = "-".join((version, weather, zoom, light)) + ("-still" if still else "") + ".jpg"
    pose = POSES[weather][ZOOM.index(zoom)]
    response = subprocess.run([
        "bash", "tool/capture-simulator.sh", sim, "6", pose, LIGHT[light],
        "1.20" if weather == "lightning" else "2.30",
    ], cwd=ROOT, env=env, check=True, stdout=subprocess.PIPE, text=True)
    path = Path(response.stdout.splitlines()[-1])
    messages = (path.parent / "out").read_text(errors="replace")
    errors = (path.parent / "err").read_text(errors="replace")
    state = re.search(
        rf"Weather still {version} {weather} 1 cells, (\d+) particles, ([\d.]+) flash",
        messages,
    )
    if (
        not state or "0 fetched, 0 cached, 0 unavailable" not in messages
        or "Earth capture settled" not in messages
        or re.search("Validation Error|failed assertion|Earth frame failed|Earth startup:", errors + messages)
    ):
        raise RuntimeError(f"Invalid capture. See {path.parent} for {name}")
    drops, flash = int(state[1]), float(state[2])
    falling = zoom != "orbit" and not still
    flashing = weather == "lightning" and not still
    if (drops > 0) != falling or (flash > 0.95) != flashing:
        raise RuntimeError(f"Unexpected weather in {name} at {path.parent}: {state[0]}")
    output.mkdir(parents=True, exist_ok=True)
    subprocess.run([
        "sips", "-s", "format", "jpeg", "-s", "formatOptions", "96",
        str(path), "--out", str(output / name),
    ], stdout=subprocess.DEVNULL, check=True)
    print(name, pose, LIGHT[light], drops, flash, path.parent.name, flush=True)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("simulator", type=UUID)
    cli.add_argument("output", type=Path)
    cli.add_argument("--variant", choices=VERSIONS, action="append")
    cli.add_argument("--weather", choices=POSES, action="append")
    cli.add_argument("--zoom", choices=ZOOM, action="append")
    cli.add_argument("--light", choices=LIGHT, action="append")
    cli.add_argument("--still", action="store_true", help="Reduced-motion preview")
    args = cli.parse_args()
    for weather in args.weather or POSES:
        for zoom in args.zoom or ZOOM:
            for light in args.light or LIGHT:
                for version in args.variant or VERSIONS:
                    capture(str(args.simulator).upper(), args.output, version, weather,
                            zoom, light, args.still)
