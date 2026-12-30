"""Check receipts against rendered actors and the real presentation times."""
import csv
import json
from pathlib import Path
import sys

ACTIONS = ("welcome", "wave", "point", "rain", "snow", "heat", "cheer", "gauge",
           "wait", "oops", "dance", "shuffle", "landing")


def percentile(seq, q):
    if not seq:
        return None
    index = (len(seq)-1)*q
    low = int(index)
    order = sorted(seq)
    return round((order[low] + (order[min(len(seq)-1,low+1)]-order[low])*(index-low))/1000,3)


def report(folder, control, model='mascot', move=''):
    with (folder / "frames.csv").open() as f:
        rows = list(csv.DictReader(f))
    info = json.loads((folder / "metrics.json").read_text())
    totals = info["totals"]
    assert info["launchMode"] == "cast" and info["durationSeconds"] == 16
    assert len(rows) == totals["drawCallbacks"] and rows
    assert not any(int(r["flat_count"]) for r in rows), "Fallback active, no 3D claim"
    counts = {int(r["model_count"]) for r in rows}
    expected_counts = {0} if control else {2} if move else {1,2} if model == "mascot" else {1}
    assert counts == expected_counts, f"Expected {expected_counts} rendered models, saw {counts}"
    assert all((int(r["model_triangles"]) == 0) == control for r in rows)
    assert all(r["actor"] == ("off" if control else model) for r in rows), "Unexpected model"
    assert all(0 <= int(r["model_triangles"]) <= 30000*int(r["model_count"]) for r in rows)
    if not control and model == "mascot" and not move:
        assert all(r["action"] in ("gauge","wait") for r in rows if int(r["model_count"]) == 2)
    checks = [r for r in rows if r["submitted_us"]]
    device = info["environment"] == "iOS device"
    if device:
        checks = [r for r in checks if r["presented_us"]]
        assert len(checks) == totals["presented"]
    actions = tuple(dict.fromkeys(r["action"] for r in checks))
    expected = (move,) if move else ACTIONS if model == "mascot" else ("idle",)
    assert actions == expected, f"Incomplete cue list {actions}"
    field = "presented_us" if device else "draw_us"
    records = {}
    for name in ("all",)+actions:
        group = [r for r in checks if r["action"]==name or name=="all"]
        assert len(group)>4
        ticks = sorted(int(r[field]) for r in group)
        dt = [b-a for a,b in zip(ticks,ticks[1:])]
        gpu = [int(r["gpu_us"]) for r in group if r["gpu_us"]]
        assert gpu
        records[name] = dict(frames=len(group),timing=field,
                 thermal=sorted(set(r["thermal"] for r in group)),
                 requested=sorted(set(int(r["hz"]) for r in group)),
                 fps=round(1_000_000*len(dt)/sum(dt),2),
                 intervals=[percentile(dt,q) for q in (.5,.95,1)],
                 gpu=[percentile(gpu,q) for q in (.5,.95,1)],
                 long17=sum(x>17000 for x in dt))
    return dict(model=model,move=move,counts=sorted(counts),triangles=max(int(r["model_triangles"]) for r in rows),
                environment=info["environment"],thermalBefore=info["thermalBeforeWarmup"],
                skipped=totals["skipped"],gpuOverBudget=totals["gpuOverBudget"],
                timings=records)


if __name__ == "__main__":
    root = Path(sys.argv[1])
    name = sys.argv[2] if len(sys.argv) > 2 else "mascot"
    move = sys.argv[3] if len(sys.argv) > 3 else ""
    values = {k:report(root / k,k=="off",name,move) for k in ("off","on")}
    for k, result in values.items():
        print(k,result["timings"]["all"],result["skipped"],"skipped,",
              result["gpuOverBudget"],"GPU over budget")
    (root/"summary.json").write_text(json.dumps(values,indent=2)+"\n")
