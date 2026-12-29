"""Pool samples within each pair, without inventing an interval between runs."""
import csv
import json
from pathlib import Path
import sys

import numpy as np


def stats(values):
    if not values:
        return None
    return np.round(np.percentile(values, [50, 95]) / 1000, 3).tolist()


def report(root, route):
    dt, cpu, gpu, thermal, fps, sizes = [], [], [], set(), [], set()
    skipped = late = shown = submitted = 0
    for i in (1, 2):
        path = root / f"{route}-{i}"
        info = json.loads((path / "globe-benchmark.json").read_text())
        thermal.update(info["thermal"])
        sizes.update(info["drawablePixels"])
        totals = info["totals"]
        skipped += totals["skipped"]
        shown += totals["presented"]
        submitted += totals["submitted"]
        late += totals["intervalsOver1_5Frames"]
        fps.append(totals["submitFPS"])
        with (path / "globe-frames.csv").open() as f:
            rows = [r for r in csv.DictReader(f) if r["submitted_us"]]
        if len(rows) != totals["submitted"] or info["durationSeconds"] != 16:
            raise ValueError(f"Partial capture in {path}")
        ticks = [int(r["draw_us"]) for r in rows]
        dt.extend(b-a for a, b in zip(ticks, ticks[1:]))
        cpu.extend(int(r["submitted_us"])-int(r["draw_us"]) for r in rows)
        gpu.extend(int(r["gpu_us"]) for r in rows if r["gpu_us"])
    return dict(submitted=submitted, skipped=skipped, presented=shown,
                late=late, thermal=sorted(thermal), pixels=sorted(sizes),
                submitFPS=fps, intervalMS=stats(dt), cpuMS=stats(cpu), gpuMS=stats(gpu))


if __name__ == "__main__":
    folder = Path(sys.argv[1])
    bundle = {key: report(folder, key) for key in ("off", "skin", "scene", "vat")}
    (folder / "summary.json").write_text(json.dumps(bundle, indent=2) + "\n")
    for name, data in bundle.items():
        print(name, data)
