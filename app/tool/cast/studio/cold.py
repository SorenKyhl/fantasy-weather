"""Compare actual CastLevel playback on the old and new cold thermometers."""
from __future__ import annotations

import json
import numpy as np
from PIL import Image
from review import (BG, FPS, LINE, MEDIA, MINT, MUTED, OUT, PAPER, SIZE, SIZES,
                    Shot, baseline, bounds, encode, header, render, text)

MODEL = "coldGauge"
SHOT = Shot("First ice","idle",.416,foot=.91,pitch=3)
STEPS = (0,.1,.25,.5,.73,1)
RESIZE = Image.Resampling.LANCZOS


def readings(path):
    sheet = Image.new("RGB",(1560,940),BG)
    draw = header(sheet,"Cold readings",MODEL,"Same scale   /   44 pt below")
    delta = []
    for row,folder in enumerate((baseline(MODEL),OUT)):
        y = 207+367*row
        text(draw,(47,y),("Original","Updated")[row],28,MUTED if not row else MINT,True)
        changes = []
        for i,fill in enumerate(STEPS):
            params = {"FILL":fill,"TEST_BOUNDS":1}
            art, = render(MODEL,SHOT,[0],1140,alpha=True,extra=params,folder=folder)
            bounds(art,(row,fill))
            dest = path/f"{round(fill*100):03}"
            if row:
                dest.mkdir(exist_ok=True)
                art.save(dest/"key.png")
                for size in SIZES["gauge"]:
                    for m in (1,2,3):
                        art.resize((size*m,)*2,RESIZE).save(dest/f"{size}pt@{m}x.png")
            x = 144+i*254
            icon = art.resize((252,252),RESIZE)
            sheet.paste(icon,(x-126,y+25),icon)
            small = art.resize((44,44),RESIZE)
            sheet.paste(small,(x-64,y+283),small)
            text(draw,(x+1,y+306),f"{fill:.0%}",24,PAPER,False)
            # Compare a composited 44 px icon to that package's own empty
            # reading at a fixed light phase. Count the changing pixels.
            bg = Image.new("RGB",(44,44),BG)
            bg.paste(small,(0,0),small)
            pixels = np.asarray(bg,dtype=np.int16)
            if fill == 0: empty = pixels
            distance = np.abs(pixels-empty).max(axis=-1)
            changes.append(dict(fill=fill,changedPixels=int((distance>=24).sum()),
                                absoluteChange=int(distance.sum())))
        delta.append(changes)
    sheet.save(path/"contact-sheet.png")
    for old,new in zip(*delta):
        assert new["absoluteChange"] >= old["absoluteChange"],(old,new)
    return dict(original=delta[0],updated=delta[1])


def playback(path):
    times = [i/FPS for i in range(121)]
    def frames():
        for fill in (.1,1):
            cfg = {"FILL":fill,"RISE":1,"TEST_BOUNDS":1}
            old = render(MODEL,SHOT,times,668,folder=baseline(MODEL),extra=cfg)
            new = render(MODEL,SHOT,times,668,extra=cfg)
            frame = Image.new("RGB",SIZE,BG)
            draw = header(frame,"Cold gauge",MODEL,"First step" if fill<1 else "Full scale")
            text(draw,(292,211),"Original",36,MUTED,True,"mm")
            text(draw,(877,211),"Updated",36,MINT,True,"mm")
            draw.line((585,186,585,786),LINE,2)
            text(draw,(50,891),"CastLevel   /   60 fps",32,MUTED)
            text(draw,(1120,891),f"Target   {fill:.0%}",32,MINT,True,"rm")
            for i,(a,b) in enumerate(zip(old,new,strict=True)):
                canvas = frame.copy()
                for col,im in enumerate((a,b)):
                    canvas.paste(im.resize((540,540),RESIZE),(22+585*col,228))
                    canvas.paste(im.resize((44,44),RESIZE),(270+585*col,783))
                if i==114 and fill<1:
                    canvas.save(path/"pair.png")
                    canvas.resize((390,320),RESIZE).save(path/"phone.png")
                yield canvas
    return encode(path/"film.mp4",frames())


if __name__ == "__main__":
    path = MEDIA/"coldGauge"/"readings"
    path.mkdir(exist_ok=True,parents=True)
    test = readings(path)
    test["film"] = playback(path)
    test["legend"] = ("RGB maximum absolute channel difference from each empty reading at 44 pixels. "
                      "Count pixels at 24 or greater. Sum differences over the full icon.")
    (path/"review.json").write_text(json.dumps(test,indent=2,sort_keys=True)+"\n")
    print(test["original"][1],test["updated"][1])
