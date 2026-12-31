"""Scratch-only motion fit study. The production bake and takes.json stay untouched."""
from pathlib import Path
import json
import shutil
import subprocess as sp

from review import WORK, OUT, ROOT, catalog

TEST = WORK/"packing"
DRAW = TEST/"compatible"
CACHE = TEST/"fit"
# The palm attachments need the original segment cuts at full speed.
# Also leave the launch, drop and hero draft moments at shipped precision.
KEEP = {"leanClose","gaugeLean","spinFront","gaugeSpin","enter","drop","puffBurst","cheerBig","pickGreat"}


def refit():
    CACHE.mkdir(exist_ok=True,parents=True)
    source = Path(__file__).with_name("Bake.swift").read_text()
    for old,new in (("fitSegments: Bool = false","fitSegments: Bool = true"),
                    ('URL(fileURLWithPath: ".cache/cast/studio-tools/takes.json")',
                     'target.appendingPathComponent("takes.json")')):
        assert source.count(old)==1,"Compare the current bake before repeating this experiment"
        source = source.replace(old,new)
    (CACHE/"Bake.swift").write_text(source)
    clips = "Take ToyFloor Signature SignatureScores WeatherActors WeatherProps Title Cloud Gestures Toys Paired"
    clips += " Portraits Rivals Picks Idles Seasons CloseGauge Prizes"
    rig = "GlobeMath CastAnimation CastMotion CastGrip CastInteraction CastChoreography CastPose CastMesh"
    sp.run(["xcrun","swiftc","-O","-whole-module-optimization",CACHE/"Bake.swift",
            *["tool/cast/studio/"+k+".swift" for k in clips.split()],
            *["ios/Runner/"+k+".swift" for k in rig.split()],"-o",CACHE/"refit"],cwd=ROOT,check=True)
    sp.run([CACHE/"refit",CACHE],cwd=ROOT,check=True,stdout=sp.DEVNULL)
    assert (CACHE/"takes.json").read_bytes()==(WORK/"takes.json").read_bytes()


def assemble():
    rows = []
    for cue in catalog().values():
        name = cue["name"]
        file = cue["file"]
        original = (OUT/file).read_bytes()
        study = (CACHE/file).read_bytes()
        chosen = study if name not in KEEP and len(study)<len(original) else original
        (TEST/file).write_bytes(original)
        (DRAW/file).write_bytes(chosen)
        rows.append(dict(name=name,original=len(original),candidate=len(chosen)))
    for folder in (TEST,DRAW):
        shutil.copyfile(OUT/"motion-catalog.json",folder/"motion-catalog.json")
    (TEST/"motion.json").write_text(json.dumps(rows,indent=2,sort_keys=True)+"\n")
    print("Reduced",sum(i["candidate"]<i["original"] for i in rows),"of",len(rows),"tracks",
          sum(i["original"]-i["candidate"] for i in rows),"bytes",flush=True)


if __name__=="__main__":
    refit()
    assemble()
