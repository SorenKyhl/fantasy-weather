"""Re-encode the original fallback plates in scratch. No edits to app assets."""
from concurrent.futures import ThreadPoolExecutor
from io import BytesIO
import json
import os
from pathlib import Path
import subprocess as sp

import numpy as np
from PIL import Image
from review import OUT, TABLE, WORK, Shot, render
from build_cities import PLATE, SIZES
from catalog import entries
from catalogue import PIECES, camera

TEST = WORK/"packing"
ART = Path(os.environ.get("CAST_SOURCE",Path.home()/"orchestrate/fantasy-weather/ux/onboarding/assets"))
STILLS = entries("all")


def plate(stem,side):
    if stem in PIECES:
        lens = Shot(stem,"idle",**camera(stem))
    else:
        lens = Shot(stem,"idle",.433,foot=.934,pitch=5)
    pic, = render(stem,lens,[0],side,alpha=True,extra={"SPIN":1,"START":0,"STUDY":0})
    return pic


def measure(name,base,trial,quality):
    source = OUT/name
    assert source.read_bytes()==base,("Different original fallback",name)
    a,b = [Image.open(BytesIO(data)).convert("RGBA") for data in (base,trial)]
    assert a.size==b.size and a.getchannel("A").tobytes()==b.getchannel("A").tobytes(),name
    assert len(trial)<len(base),name
    (TEST/name).write_bytes(base)
    (TEST/"compatible"/name).write_bytes(trial)
    under = Image.new("RGBA",a.size,"#101A2B")
    delta = abs(np.asarray(Image.alpha_composite(under,a),dtype="i2")[:,:,:3]-
                np.asarray(Image.alpha_composite(under,b),dtype="i2")[:,:,:3])
    hit = np.asarray(a.getchannel("A"))>0
    return dict(file=name,original=len(base),candidate=len(trial),width=a.width,quality=quality,
                coveredPixels=int(hit.sum()),error=int(delta.sum()),peak=int(delta.max()),
                foregroundMAE=round(float(delta[hit].mean()),5))


def webp(pic,q):
    buf = BytesIO()
    pic.save(buf,"WEBP",quality=q,alpha_quality=100,method=6)
    return buf.getvalue()


def actor(stem):
    if stem in STILLS:
        key = STILLS[stem]
        source = ART/(key+".png")
        if key.startswith(("a_","c_")):
            source = WORK.parent/"guide"/(stem+"-still.png")
        def encode(q):
            return sp.check_output(["cwebp","-quiet","-q",str(q),"-alpha_q","92","-m","6",
                                    "-resize","512","512","-metadata","none",source,"-o","-"])
        return [measure(stem+".webp",encode(91),encode(80),80)]
    if stem in PIECES:
        pic = plate(stem,1536).resize((512,512),Image.Resampling.LANCZOS)
        return [measure(stem+".webp",webp(pic,94),webp(pic,80),80)]
    assert stem in TABLE
    # Keep all three optical sizes, including the tighter crop on 28 and 44.
    pic = plate(stem,PLATE)
    l,t,r,b = pic.getbbox()
    gap = min(l,t,PLATE-r,PLATE-b)
    rows = []
    for pt,pad in zip(SIZES,(0,10,17),strict=True):
        z = max(0,min(pad,gap-round(2*PLATE/(3*pt))))
        im = pic.crop((z,z,PLATE-z,PLATE-z)).resize((3*pt,3*pt),Image.Resampling.LANCZOS)
        name = stem+("-"+str(pt) if pt<96 else "")+".webp"
        rows.append(measure(name,webp(im,94),webp(im,76),76))
    return rows


if __name__=="__main__":
    items = []
    with ThreadPoolExecutor(max_workers=3) as pool:
        for results in pool.map(actor,[*STILLS,*PIECES,*TABLE]):
            items.extend(results)
            if len(items)%10==0: print("Checked",len(items),"stills",flush=True)
    assert {i["file"] for i in items}=={p.name for p in OUT.glob("*.webp")}
    (TEST/"stills.json").write_text(json.dumps(items,indent=2,sort_keys=True)+"\n")
    print("WebPs",len(items),"saved",sum(i["original"]-i["candidate"] for i in items))
