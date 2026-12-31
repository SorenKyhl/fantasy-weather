"""Build original props and prizes in Blender, then draw the packed fallbacks."""
from __future__ import annotations
from pathlib import Path
import io
import os
import sys
import subprocess as sp

from PIL import Image

from pieces import BUILD
from studio.catalogue import PRIZES, WEATHER, camera

ROOT = Path(__file__).resolve().parents[2]
WORK = ROOT/".cache/cast/studio-tools"
OUT = Path(os.getenv("CAST_OUTPUT",ROOT/"assets/cast"))
PROPS = ["stamp","crown","snowPuff"]
# Shared placement for the three-dimensional art and the transparent still.
# The actual prop cue uses its hero's transform, with no extra rotation here.
def framing(name):
    return {key.upper():str(value) for key,value in camera(name).items()}


def names(key):
    if key == "pieces":
        return list(BUILD)
    if key == "props":
        return PROPS
    if key == "rewards":
        return PRIZES
    if key == "weather":
        return WEATHER
    if key not in BUILD:
        raise ValueError(f"Unknown piece {key!r}")
    return [key]


def run(*args,**kw):
    sp.run([str(a) for a in args],cwd=ROOT,check=True,**kw)


def fallback(actor):
    side = 1536
    env = {key:val for key,val in os.environ.items()
           if key not in ("TAKE","PROP_TAKE","STOPS","ACTION","SUMMARY_PATH")}
    env.update(framing(actor),SIZE=str(side),OPAQUE_CUTOUT="1",SPIN="1",FRAMES="1",ANGLE="0",
               CLIP="wave",STUDY="0",START="0")
    plate = sp.check_output([WORK/"render",OUT/(actor+".cast"),"-"],cwd=ROOT,env=env)
    im = Image.frombytes("RGBA",(side,side),plate)
    x,y,r,b = im.getchannel("A").getbbox()
    assert min(x,y,side-r,side-b) >= 6, (actor,"clipped",(x,y,r,b))
    small = im.resize((512,512),Image.Resampling.LANCZOS)
    buf = io.BytesIO()
    small.save(buf,"WEBP",quality=94,alpha_quality=100,method=6)
    with Image.open(buf) as check:
        assert check.size == (512,512) and check.getchannel("A").tobytes() == small.getchannel("A").tobytes()
    (OUT/(actor+".webp")).write_bytes(buf.getvalue())
    print(actor,len(buf.getvalue()),"still bytes",flush=True)


def main():
    os.chdir(ROOT)
    actors = list(dict.fromkeys(model for key in sys.argv[1:] or ["pieces"] for model in names(key)))
    OUT.mkdir(exist_ok=True,parents=True)
    WORK.mkdir(exist_ok=True,parents=True)
    if "titleGauge" in actors:
        from title_type import outlines
        lettering = WORK/"title-type.json"
        outlines(ROOT/"assets/fonts/Nunito.ttf",lettering)
        os.environ["CAST_TITLE_GLYPHS"] = str(lettering)
    run("xcrun","swiftc","-O","-late","tool/pack-astc.swift","tool/cast/Pack.swift","-o",WORK/"pack")
    run("tool/cast/studio/compile.sh","studio")
    run(os.getenv("BLENDER","blender"),"-b","--factory-startup","--disable-autoexec","-t","4",
        "--python-exit-code",1,"--python",ROOT/"tool/cast/blender_build.py","--","pieces",WORK/"pieces",*actors)
    for actor in actors:
        run(WORK/"pack",WORK/"pieces"/actor,OUT/(actor+".cast"))
        fallback(actor)


if __name__ == "__main__":
    main()
