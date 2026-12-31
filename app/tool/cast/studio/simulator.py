"""Compare independent iOS globe captures to the local Mac reader at fixed times.

Pass the globe lane's cues directory with its index.md. This is optional
evidence, never a prerequisite for an asset build. Original captures stay
in the owner's directory. Do not run a simulator or contact a device.
"""
from pathlib import Path
import argparse
import hashlib
import json

from PIL import Image, ImageDraw
from review import (BG, LINE, MEDIA, MINT, MUTED, OUT, PAPER, Shot, bounds,
                    catalog, header, render, text)


# These are fixed samples from media/globe/cues/index.md. Times are in
# seconds. At .45 the 350 ms instrument take should hold its last pose.
CASES = {
    "stamp-start": ("stamp", .09),
    "stamp-hit": ("stamp", .42),
    "reduced": ("stamp", None),
    "crown": ("win", 1.24),
    "meter": ("leanClose", 1.32),
    "spin": ("spinFront", 1574/600),
    "city": ("drop", .30),
    "snow": ("drop", .30),
    "avatar": ("cheerYeti", .60),
    "rain": ("fillPulseRain", .45),
    "victory": ("revealSeason", 1.43),
    "badge": ("revealSnow", .775),
    "ticket": ("showInvite", .90),
}
# Choose studio lenses to give approximately the same nominal size as
# globe's examples. Hold lens and foot fixed for contiguous takes.
LENS = {"stamp":.274,"win":.289,"leanClose":.231,"spinFront":.217,
        "drop":.201,"cheerYeti":.202,"fillPulseRain":.242,
        "revealSeason":.248,"revealSnow":.223,"showInvite":.232}
CROP = (0,500,1206,1706)
RESIZE = Image.Resampling.LANCZOS
DEST = MEDIA/"simulator"


def main(source):
    index = (source/"index.md").read_text()
    assert "1206" in index and "2622" in index
    DEST.mkdir(exist_ok=True,parents=True)
    cues = catalog()
    pairs = []
    rows = []
    for key,(name,seconds) in CASES.items():
        original = source/(key+".png")
        if not original.is_file():
            raise ValueError(f"Missing {original}")
        figure = cues[name]["rig"]
        if figure == "city": figure = "cityCheyenne"
        suffix = "   + powder" if key == "snow" else ""
        label = "Reduce Motion" if seconds is None else f"{seconds:.3f} s"+suffix
        camera = Shot(name,"idle",LENS[name],foot=(1455-CROP[1])/1206)
        with Image.open(original) as capture:
            assert capture.size == (1206,2622), (original,capture.size)
            native = capture.convert("RGB").crop(CROP)
        extra = {"STILL":1} if seconds is None else {}
        if key=="snow": extra["PROP_TAKE"] = OUT/"motion-puffBurst.cue"
        studio, = render(figure,camera,[seconds or 0],1206,cues[name],extra=extra,alpha=True)
        box = bounds(studio,key)
        left = Image.new("RGB",native.size,BG)
        left.paste(studio,mask=studio)
        plate = Image.new("RGB",(1170,864),BG)
        draw = header(plate,name,key,label)
        for i,(picture,platform) in enumerate(((left,"Mac Metal"),(native,"iOS Simulator"))):
            x = 18+585*i
            text(draw,(x+274,212),platform,34,MUTED if not i else MINT,True,"mm")
            plate.paste(picture.resize((550,550),RESIZE),(x,254))
        text(draw,(585,828),figure,26,PAPER,True,"mm")
        plate.save(DEST/(key+".png"))
        print(key,box,flush=True)
        pairs.append((name, label, plate.crop((0,170,1170,810))))
        rows.append(dict(screenshot=original.name,sha256=hashlib.sha256(original.read_bytes()).hexdigest(),
                         cue=name,seconds=seconds,model=figure,camera=vars(camera),bounds=box))
    sheet = Image.new("RGB",(1560,176+7*504),BG)
    draw = header(sheet,"Same playhead","iOS Simulator","13 pairs")
    for j,(name,label,pair) in enumerate(pairs):
        x,y = j%2*780,171+j//2*504
        text(draw,(x+22,y+37),name,35,PAPER,True)
        text(draw,(x+746,y+38),label,28,MINT,True,"rm")
        sheet.paste(pair.resize((780,427),RESIZE),(x,y+62))
        draw.line((x+21,y+503,x+759,y+503),LINE,2)
    text(draw,(824,y+127),"Two independent cameras",37,PAPER,True)
    for k,line in enumerate(["Mac Metal on the left. The right side shows",
                             "a fixed crop of each globe capture from the",
                             "iPhone 18 Pro simulator. Both readers use",
                             "the same models and authored playheads."]):
        text(draw,(824,y+211+46*k),line,29,MUTED)
    sheet.save(DEST/"contact-sheet.png")
    data = dict(source="media/globe/cues",crop=CROP,frames=rows,
                notes="Studio front view and globe camera differ in projection, shading and background.")
    (DEST/"captures.json").write_text(json.dumps(data,indent=2)+"\n")


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("source",type=Path)
    main(p.parse_args().source)
