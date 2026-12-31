"""Offline comparison for the cut proposal. Read the shipping folder, never write it."""
import json

import numpy as np
from PIL import Image, ImageDraw
from review import (BG, MINT, MUTED, PAPER, LINE, FPS, MEDIA, WORK, OUT, Shot, SHOTS, PAIRS,
                    bounds, catalog, render, encode, text)
from catalogue import PIECES, camera

TEST = WORK/"packing"
DRAW = TEST/"compatible"
DEST = MEDIA/"cut"
SIDE = 520
SIZE = (1170,1512)
AMBER = "#FFC54B"
BOOK = catalog()
KEYS = ("enter","stamp","scoredBuffalo","bigSnowCity","bigHeatHero","duelShakeBear","duelFlexBear",
        "duelStareDrop","spinFront","win","revealSeason","titleBeat")
OVERRIDES = {"duelFlexBear":"rivalFlexYeti","duelStareDrop":"rivalStareDrop"}


def opponent(key):
    return OVERRIDES.get(key,PAIRS.get(key,(None,None))[1])


def navy(rgba):
    return Image.alpha_composite(Image.new("RGBA",rgba.size,BG),rgba).convert("RGB")


def difference(a,b):
    diff = abs(np.asarray(a,dtype="i2")-np.asarray(b,dtype="i2"))
    heat = Image.fromarray(np.minimum(diff*8,255).astype("uint8"))
    return heat, int(diff.sum()), int(diff.max())


def compare(model,shot,key,times,side):
    def frames(folder):
        cue = BOOK.get(key)
        params = {"SPIN":1,"START":0,"STUDY":0}
        if cue:
            params = {"TAKE":folder/cue["file"]}
            if other := opponent(key):
                params["PROP_TAKE"] = folder/BOOK[other]["file"]
        return render(model,shot,times,side,cue,alpha=True,folder=folder,extra=params)
    for current,restored,trial in zip(*(frames(f) for f in (OUT,TEST,DRAW)),strict=True):
        for im in (current,trial):
            bounds(im,(model,key))
        # Check RGBA including the silhouette, before compositing or encoding.
        assert current.tobytes()==restored.tobytes(),(model,key)
        count = np.count_nonzero(np.maximum(np.asarray(current.getchannel("A")),
                                             np.asarray(trial.getchannel("A"))))
        a,b,c = navy(current),navy(restored),navy(trial)
        heat,error,peak = difference(a,c)
        yield (a,b,c,heat),dict(error=error,peak=peak,coveredPixels=int(count))


def view(stem):
    if stem in PIECES:
        return Shot(stem,"idle",**camera(stem)),None,0
    if stem.startswith("city"):
        return Shot(stem,"idle",.304,foot=.9,pitch=5),"idleWobble",.37
    if stem.endswith("Avatar"):
        key = "cheer"+stem.removesuffix("Avatar").capitalize()
        return SHOTS[key],key,.35
    if stem=="mascot":
        return SHOTS["cheerBig"],"cheerBig",.35
    if stem.endswith("Gauge"):
        key = "fillPulse"+stem.removesuffix("Gauge").capitalize()
        return SHOTS[key],key,.10
    assert stem=="lightning"
    return Shot(stem,"idle",.433,foot=.934,pitch=5),None,0


def model_pages(models):
    assert len(models)==100
    for i,row in enumerate(models):
        if i%20==0:
            page = 1+i//20
            sheet = Image.new("RGB",(2440,3320),BG)
            d = ImageDraw.Draw(sheet)
            text(d,(56,65),f"MODEL STUDY     /     {page} OF 5",40,MINT,True)
            text(d,(2384,65),"Savings per model with the index change only",38,MUTED,anchor="rm")
            for x in (50,1250):
                for j,key in enumerate(("Today","Restored","Rounded","Change ×8")):
                    text(d,(x+144+j*286,154),key,34,(PAPER,MINT,AMBER,MUTED)[j],True,"mm")
        name = row["name"]
        shot,key,t = view(name)
        (images,stat), = compare(name,shot,key,[t],240)
        row.update(view=dict(cue=key,seconds=t,**stat))
        x,y = 50+(i%2)*1200,206+(i%20//2)*309
        d.line((x,y,x+1140,y),LINE,2)
        text(d,(x+8,y+34),name,35,PAPER,True)
        text(d,(x+1132,y+34),f'{row["triangles"]:,} tris    ·    save {row["bytes"]-row["indices"]:,} B',
             31,MUTED,anchor="rm")
        for j,image in enumerate(images):
            sheet.paste(image,(x+24+j*286,y+62))
        if i%20==19:
            sheet.save(DEST/f"models-{page}.png")
            print(page,name,flush=True)


def fallback_page(stills):
    sheet = Image.new("RGB",(2410,3800),BG)
    d = ImageDraw.Draw(sheet)
    text(d,(58,70),"FALLBACKS    /    LARGEST MEAN COLOR CHANGES",42,MINT,True)
    text(d,(58,148),"Three examples per size. Same alpha at every pixel. Original pixels shown at 1×.",43,PAPER,True)
    for j,label in enumerate(("Today","Trial","Change ×8")):
        text(d,(1000+548*j,248),label,38,(PAPER,AMBER,MUTED)[j],True,"mm")
    y = 303
    for side in (84,132,288,512):
        rows = sorted((s for s in stills if s["width"]==side),key=lambda s:-s["foregroundMAE"])
        for row in rows[:3]:
            a,b = [navy(Image.open(p/row["file"]).convert("RGBA")) for p in (OUT,DRAW)]
            heat,error,peak = difference(a,b)
            assert (error,peak)==(row["error"],row["peak"])
            h = max(142,side+24)
            d.line((58,y,2352,y),LINE,2)
            text(d,(58,y+h//2-23),row["file"],35,PAPER,True)
            text(d,(58,y+h//2+27),f'{side} px    ·    Q{row["quality"]}    ·    mean {row["foregroundMAE"]:.2f} / 255',30,MUTED)
            for j,image in enumerate((a,b,heat)):
                sheet.paste(image,(1000+548*j-side//2,y+(h-side)//2))
            y += h
    assert y <= sheet.height
    sheet.save(DEST/"fallbacks.png")


def layout(k,key,triangles):
    sheet = Image.new("RGB",SIZE,BG)
    d = ImageDraw.Draw(sheet)
    text(d,(46,60),f"STORAGE TEST     /     {k+1:02} OF {len(KEYS)}",32,MINT,True)
    text(d,(1124,60),f"{triangles:,} TRIANGLES",30,MUTED,True,"rm")
    text(d,(44,132),SHOTS[key].title,58,PAPER,True)
    for ix,title in enumerate(("Shipped","Restored · exact","Current reader trial","Trial difference ×8")):
        x = 308+554*(ix%2)
        y = 218+600*(ix//2)
        tint = (PAPER,MINT,AMBER,MUTED)[ix]
        d.rounded_rectangle((x-270,y-35,x+270,y+554),30,outline=LINE,width=3)
        text(d,(x,y+7),title,36,tint,True,"mm")
    line = "  +  ".join(filter(None,[key,opponent(key)]))
    text(d,(46,1459),line,33,PAPER,True)
    text(d,(1124,1459),f'{BOOK[key]["impacts"][0]} ticks',32,MINT,True,"rm")
    return sheet


def sequence(model_rows):
    tris = {r["name"]:r["triangles"] for r in model_rows}
    chapters = []
    sheet = Image.new("RGB",(2500,3560),BG)
    d = ImageDraw.Draw(sheet)
    text(d,(56,68),"CONTACTS     /     FIRST FRAME AT OR AFTER THE HIT",43,MINT,True)
    for x in (48,1277):
        for j,title in enumerate(("Today","Restored","Reader trial","Change ×8")):
            text(d,(x+144+j*288,157),title,38,(PAPER,MINT,AMBER,MUTED)[j],True,"mm")
    def frames():
        start = 0
        for k,key in enumerate(KEYS):
            c = BOOK[key]
            model = "cityBuffalo" if c["rig"]=="city" else c["rig"]
            timed = [i/FPS for i in range(round(c["seconds"]*FPS))]
            at = (c["impacts"][0]+9)//10
            other = opponent(key)
            count = tris[model]+(tris[BOOK[other]["rig"]] if other else 0)
            back = layout(k,key,count)
            error = peak = covered = 0
            worst = (0,-1)
            for i,(images,stat) in enumerate(compare(model,SHOTS[key],key,timed,SIDE)):
                error += stat["error"]
                peak = max(peak,stat["peak"])
                covered += stat["coveredPixels"]
                mean = stat["error"]/(3*stat["coveredPixels"])
                if mean>worst[1]:
                    worst = (i,mean)
                tile = back.copy()
                draw = ImageDraw.Draw(tile)
                for j,image in enumerate(images):
                    tile.paste(image,(48+554*(j%2),242+600*(j//2)))
                text(draw,(1124,132),f'{round(1000*timed[i]):,} ms',44,MINT if i>=at else MUTED,True,"rm")
                x = 46+1078*i/(len(timed)-1)
                marker = 46+1078*at/(len(timed)-1)
                draw.line((46,1404,1124,1404),LINE,7)
                draw.line((46,1404,x,1404),MINT,7)
                draw.line((marker,1389,marker,1419),PAPER,4)
                draw.ellipse((x-10,1394,x+10,1414),MINT)
                if i==at:
                    x,y = 48+1229*(k%2),230+550*(k//2)
                    d.line((x,y,x+1156,y),LINE,3)
                    text(d,(x+12,y+61),key,47,PAPER,True)
                    text(d,(x+1140,y+61),f'{c["impacts"][0]} ticks    ·    frame {i}',33,MUTED,anchor="rm")
                    for j,image in enumerate(images):
                        sheet.paste(image.resize((282,282),Image.Resampling.LANCZOS),(x+4+288*j,y+129))
                    text(d,(x+12,y+470),model+("   +   "+BOOK[other]["rig"] if other else ""),34,MINT,True)
                    text(d,(x+1140,y+470),f"{count:,} triangles",33,MUTED,anchor="rm")
                if key=="win" and i==at:
                    tile.save(DEST/"cover.png")
                yield tile
            chapters.append(dict(cue=key,model=model,propCue=other,triangles=count,start=start,
                                 end=start+len(timed),tick=c["impacts"][0],contactFrame=at,
                                 peak=peak,coveredPixels=covered,error=error,
                                 foregroundMAE=round(error/(3*covered),5),
                                 worstFrame=worst[0],worstMean=round(worst[1],5)))
            start += len(timed)
            print(key,start,chapters[-1]["foregroundMAE"],worst,flush=True)
    movie = encode(DEST/"film.mp4",frames(),size=SIZE)
    sheet.save(DEST/"contact-sheet.png")
    return dict(film=movie,chapters=chapters)


if __name__=="__main__":
    DEST.mkdir(exist_ok=True,parents=True)
    models = json.loads((TEST/"packing.json").read_text())
    model_pages(models)
    fallback_page(json.loads((TEST/"stills.json").read_text()))
    result = sequence(models)
    (TEST/"captures.json").write_text(json.dumps(dict(models=models,**result),indent=2)+"\n")
