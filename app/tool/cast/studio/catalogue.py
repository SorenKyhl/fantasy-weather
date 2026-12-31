"""Build the runtime index and a measured inventory from the cue outputs."""
import json
import os
from pathlib import Path

if __package__:
    from .rivalry import DUELS
else:
    from rivalry import DUELS

APP = Path(__file__).resolve().parents[3]
WORK = APP/".cache/cast/studio-tools"
OUT = Path(os.environ.get("CAST_OUTPUT", APP/"assets/cast"))


PAIRS = {"titleBeat": ("titleGauge","titleSet"),
         "scoredBuffalo": ("snowPuff","bisonFlurry"),
         "stamp": ("stamp","stampStrike"), "win": ("crown","crownLift"),
         "drop": ("snowPuff","puffBurst"),
         "leanClose": ("snowGauge","gaugeLean"), "spinFront": ("snowGauge","gaugeSpin")}
PRIZES = ["weekTrophy","seasonTrophy","snowBadge","upsetBadge","lineupBadge","inviteTicket"]
WEATHER = ["snowDump","rainBurst","heatShimmer","coldSnap"]
WEATHER_PAIRS = {"big"+kind+who:(piece,piece+who)
                 for kind,piece in zip(("Snow","Rain","Heat","Cold"),WEATHER,strict=True)
                 for who in ("City","Hero")}
PAIRS.update(WEATHER_PAIRS)
PAIRS.update(DUELS)
PIECES = ["stamp","crown","snowPuff",*PRIZES,*WEATHER,"titleGauge"]


def camera(name):
    if name == "inviteTicket":
        return dict(center=.5,foot=.756,scale=.437,pitch=0)
    return dict(center=.5,foot=.934,scale=.423,pitch=5)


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
    for key, (prop, partner) in PAIRS.items():
        hero, mate = cues[key], cues[partner]
        assert mate["rig"] == prop and not mate["impacts"]
        assert all(mate[k] == hero[k] for k in ("duration","still","loop"))
        hero.update(prop=prop,propCue=partner)
    # Optional powder is for standalone toy shots only. Draft has a UI ring.
    cues["drop"]["optionalProp"] = True
    return {"version":1,"ticksPerSecond":600,"cues":cues,
            "pieces":{k:camera(k) for k in PIECES}}


def main():
    data = catalogue()
    file = OUT/"motion-catalog.json"
    file.write_text(json.dumps(data,sort_keys=True,separators=(",",":"))+"\n")
    print(f"{len(data['cues'])} cues · {file.stat().st_size:,} catalog bytes")


if __name__ == "__main__":
    main()
