"""Recheck the Android lab's recorded iOS / Vulkan poses against Cast Studio.

Optional. Read immutable, completed freeze cases only. Use the matching
CST1 and cue for a third shot from the offline Mac Metal pass. This command
neither contacts a device nor writes to the original lab directory.
"""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from review import (BG, MEDIA, MINT, MUTED, OUT, PAPER, SHOTS, TABLE,
                    WORK, catalog, header, render, text)

DEST = MEDIA/"platforms"
GROUPS = ("cues","cue-avatars","cue-city","cue-rewards")
LARGE = Image.Resampling.LANCZOS


def read(path):
    return json.loads(path.read_text())


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def rig_report(root,takes):
    records = read(root/"rig/cues/android-errors.json")
    sanitized = read(root/"rig/cues/sanitized-errors.json")
    target = {model+"/"+name for name,track in takes.items()
              for model in (TABLE if track["rig"]=="city" else [track["rig"]])}
    assert set(records)==set(sanitized) and set(records)<=target and records
    tracks = sorted({k.split("/")[1] for k in records})
    assert set(records)=={k for k in target if k.split("/")[1] in tracks}
    for k,v in records.items():
        assert v["samples"]==sanitized[k]["samples"] and v["samples"]>0
        assert 0<=v["max_error"]<.0001 and 0<=sanitized[k]["max_error"]<.0001
    return dict(matches=len(records),tracks=tracks,samples=sum(r["samples"] for r in records.values()),
                maxError=max(r["max_error"] for r in records.values()),
                source="media/android/rig/cues/android-errors.json")


def check(root,path,takes):
    d = path.parent
    spec = read(d/"spec.json")
    env = spec["env"]
    diff = read(path)
    name = env["CAST_CUE"]
    model = env["CAST_MODEL"]
    cue = takes[name]
    assert d.name=="cue-"+name and diff["id"]==spec["id"]==d.name
    assert cue["rig"]==model or cue["rig"]=="city" and model in TABLE
    assert env["CAST_DEMO"]=="on" and not env["CAST_REDUCED"]
    assert env["CAST_AT"]==".5,.45,178" and env["CAST_PLANE"]=="card"
    assert spec["tracks"]==[name]+([cue["propCue"]] if "propCue" in cue else [])
    tick = round(env["CAST_TIME"]*600)
    assert abs(tick-env["CAST_TIME"]*600)<.0001
    expected = [dict(slot="demo",cue=name,index=i,tick=t,hit=t/600,seconds=cue["duration"]/600,
                     reduced=False) for i,t in enumerate(cue["impacts"]) if t<=tick]
    assert expected == spec["expectedHits"]
    # Early lab summaries predate this convenience field. Always verify
    # the original submitted events on both platforms below.
    if "contactTicks" in diff:
        assert [h["tick"] for h in expected]==diff["contactTicks"]
    images = []
    hashes = {}
    for platform in ("ios","android"):
        record = read(d/(platform+".json"))
        assert record["source"]==diff["source"] and record["id"]==spec["id"]
        assert record["pixels"]==[1206,2622] and record["density"]==3
        hits = [e["args"] for e in record["events"] if e.get("type")=="castHit"]
        assert hits==expected, (spec["id"],platform,hits,expected)
        file = d/(platform+".png")
        hashes[platform] = digest(file)
        with Image.open(file) as raw:
            assert raw.size==(1206,2622)
            images.append(raw.convert("RGB"))
    a,b = [np.asarray(img.crop(spec["roi"]),dtype=np.int16) for img in images]
    mae = float(np.abs(a-b).mean())
    assert diff["verified"] and mae<diff["limits"]["detail"]
    assert abs(mae-diff["detail"]["mae"])<.0001,(d,mae,diff["detail"])
    obj = dict(source=str(d.relative_to(root)),cue=name,model=model,tick=tick,
               primaryAndCompanion=spec["tracks"],hits=expected,captureHashes=hashes,
               sourceHash=diff["source"],roi=spec["roi"],meanRGBError=mae,
               shotFile=name+".png")
    return obj,images


def compare(obj,images):
    name,model = obj["cue"],obj["model"]
    time = obj["tick"]/600
    cfg = dict(VIEW_W=402,VIEW_H=874,VIEW_CARD=1,ANCHOR_H=178,ANCHOR_X=201,ANCHOR_Y=393.3,
               FILL=.73,STILL=0,STUDY=0,TEST_BOUNDS=1)
    if name=="drop": cfg["PROP_TAKE"]=OUT/"motion-puffBurst.cue"
    art, = render(model,SHOTS[name],[time],3000,catalog()[name],alpha=True,extra=cfg,runner=WORK/"screen")
    # Use identical screen coordinates for the three panels. Only the
    # vertical crop varies between shots to keep each action in view.
    box = art.getchannel("A").getbbox()
    assert box is not None,name
    y = round(393.3*3)
    top = max(0,min(2622-1206,round(y+(box[1]+box[3])/2-1500-603)))
    crop = (0,top,1206,top+1206)
    obj["crop"] = crop
    obj["macBounds"] = [box[0]-897,box[1]-1500+y-top,box[2]-897,box[3]-1500+y-top]
    base = Image.new("RGB",(1206,1206),"#162740")
    tile = art.crop((897,1500+top-y,2103,1500+top-y+1206))
    base.paste(tile,(0,0),tile)
    panels = [base]+[image.crop(crop) for image in images]
    sheet = Image.new("RGB",(1752,926),BG)
    draw = header(sheet,SHOTS[name].title,name,f"{time:.3f} s   /   tick {obj['tick']}")
    for i,word in enumerate(("Studio Metal","iOS Metal","Android Vulkan")):
        x = 23+574*i
        text(draw,(x+278,215),word,35,MINT if not i else PAPER,True,"mm")
        sheet.paste(panels[i].resize((556,556),LARGE),(x,258))
    contact = f'Hit   {obj["hits"][0]["tick"]}   /   600' if obj["hits"] else "No hit"
    text(draw,(34,864),model,33,MUTED,True)
    text(draw,(876,864),contact,32,MINT,True,"mm")
    text(draw,(1718,864),f'RGB error   {obj["meanRGBError"]:.3f}   /   255',32,MUTED,False,"rm")
    sheet.save(DEST/obj["shotFile"])


def guide(rows,rig,available):
    board = ["enter","cheerBig","stamp","win","drop","arriveBear","cheerYeti",
             "fillPulseCold","revealWeek","spinFront","revealSeason","showInvite"]
    selected = [name for name in board if name in rows]
    if len(selected)<12:
        selected.extend([name for name in sorted(rows) if name not in selected][:12-len(selected)])
    height = 176+((len(selected)+1)//2)*471
    sheet = Image.new("RGB",(1752,height),BG)
    draw = header(sheet,"Same pose, three readers","Simulator and emulator",f"{len(selected)} poses")
    for i,key in enumerate(selected):
        with Image.open(DEST/rows[key]["shotFile"]) as pic:
            sheet.paste(pic.resize((876,463),LARGE),(876*(i%2),168+471*(i//2)))
    sheet.save(DEST/"contact-sheet.png")
    worst = max(r["meanRGBError"] for r in rows.values())
    lines = ["# Studio, iOS and Android","",
             "[Selected poses](contact-sheet.png) · [Checks and original image digests](review.json)","",
             "The left panel renders the packed take in Mac Metal. The other two are the same crop from the Android "
             "lane’s original iOS simulator and Android emulator stills. The app and studio use different lighting and "
             "backgrounds. The RGB error measures only the native pair in the Android lab’s original region, "
             "before cropping or scaling for this gallery.","",
             f'{len(rows)} of {available} primary poses had completed, passing captures at assembly time. '
             f'Maximum per-scene mean absolute RGB error was {worst:.4f} on a 0–255 scale. '
             "Each pair also has matching castHit packets or matching silence at the recorded tick. "
             "The displayed tick is a frozen sample. It cannot measure frame pacing or physical feedback.","",
             f'The supplied rig reports cover {rig["matches"]} compatible cue and rig combinations. '
             f'The NDK and Swift reports compare {rig["samples"]:,} poses. The maximum component error reported by the '
             f'Android lab is {rig["maxError"]:.8f}.',"",
             "| Name | Model | Sample tick | Contact | Native mean RGB error |","|---|---|---:|---:|---:|"]
    for key,r in rows.items():
        ticks = ", ".join(str(e["tick"]) for e in r["hits"]) or "—"
        lines.append(f'| [{key}]({r["shotFile"]}) | {r["model"]} | {r["tick"]} | {ticks} | {r["meanRGBError"]:.4f} |')
    (DEST/"index.md").write_text("\n".join(lines)+"\n")


def main(root):
    DEST.mkdir(exist_ok=True,parents=True)
    takes = read(OUT/"motion-catalog.json")["cues"]
    companions = {r["propCue"] for r in takes.values() if "propCue" in r}
    rig = rig_report(root,takes)
    rows = {}
    for group in GROUPS:
        for file in sorted((root/group).glob("cue-*/android-diff.json")):
            if not read(file).get("verified"): continue
            row,images = check(root,file,takes)
            cue = row["cue"]
            assert cue not in rows and cue not in companions
            compare(row,images)
            rows[cue]=row
            print(cue,row["tick"],round(row["meanRGBError"],4),flush=True)
    assert rows
    available = len(takes)-len(companions)
    guide(rows,rig,available)
    report = dict(poses=rows,availablePrimaries=available,rig=rig,sources="media/android")
    (DEST/"review.json").write_text(json.dumps(report,indent=2,sort_keys=True)+"\n")
    print(len(rows),"/",available,"camera comparisons",rig,flush=True)


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source",type=Path)
    main(parser.parse_args().source)
