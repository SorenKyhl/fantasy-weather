"""Build the runtime index and a measured inventory from the cue outputs."""
import json
import os
from pathlib import Path

APP = Path(__file__).resolve().parents[3]
WORK = APP/".cache/cast/studio"
OUT = Path(os.environ.get("CAST_OUTPUT", APP/"assets/cast"))


def entries():
    return json.loads((WORK/"takes.json").read_text())


def catalogue():
    takes = entries()
    names = {take["name"] for take in takes}
    assert len(names) == len(takes)
    cues = {}
    for t in takes:
        name = t["name"]
        assert t["impacts"] == sorted(set(t["impacts"]))
        assert 0 <= t["still"] <= t["duration"]
        assert all(0 <= hit <= t["duration"] for hit in t["impacts"])
        if t["loop"]:
            assert not t["impacts"], name
        assert (OUT/t["file"]).is_file(), t["file"]
        cues[name] = {k: t[k] for k in ("rig","seconds","duration","still","loop","hit","impacts")}
    return {"version":1,"ticksPerSecond":600,"cues":cues}


def main():
    data = catalogue()
    file = OUT/"motion-catalog.json"
    file.write_text(json.dumps(data,sort_keys=True,separators=(",",":"))+"\n")
    print(f"{len(data['cues'])} cues · {file.stat().st_size:,} catalog bytes")


if __name__ == "__main__":
    main()
