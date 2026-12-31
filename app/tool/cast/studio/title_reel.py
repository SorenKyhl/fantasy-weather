"""First launch. Shoot the two catalog actors at their real times."""
from __future__ import annotations
import json
from math import pi,sin

from PIL import Image, ImageDraw
from inventory import addition
from review import BG, MINT, MUTED, PAPER, MEDIA, ROOT, SHOTS, catalog, encode, render, text
from winter import (ICE, FINE, actor, ease, glint, glow, impact, landscape, sky, snow)

DEST = MEDIA/"title"
SIZE = 1170,1512
CUE = "titleBeat"
ICON = ROOT/"ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png"
MARKS = (0,.217,.38,.513,.64,.807,.962,1.5)


def scene():
    s = sky(SIZE,.492)
    landscape(s,.785)
    return s


def frame(backdrop,image,t):
    w,h = backdrop.size
    pic = backdrop.copy()
    snow(pic,t)
    beat = ease(.597,1.151,t)
    kick = sin(pi*ease(.346,.532,t))
    focus = 1404+420*beat+48*kick
    x,y = w*.5,h*.787
    glow(pic,x,y+3,w*.82,w*.131,(65,101,171),146)
    glow(pic,x,y+4,w*.677,w*.067,(49,71,131),166)
    impact(pic,x,y,t-.38)
    impact(pic,x,y-focus*.38,t-.64,energy=.536)
    for i,(a,b,p) in enumerate(((.17,.158,24),(.837,.234,29),(.763,.083,14),(.094,.435,17),
                               (.882,.492,22),(.27,.306,15),(.69,.383,11))):
        r = p*(.71+.33*sin(i*3.21+t*(5+i*.127)))
        glint(pic,a*w,b*h,r,angle=.17*sin(i+3*t))
    shot = SHOTS[CUE]
    box = actor(pic,image,(shot.center,shot.foot),(x,y),focus/image.width,shadow=(.27,14,16),safe=24)
    for i,(a,b) in enumerate(((.273,.605),(.759,.565),(.088,.737),(.89,.699),(.335,.247))):
        u = ease(1.046+.061*i,1.386+.061*i,t)
        glint(pic,a*w,b*h,(i%2*8+24)*sin(pi*u),angle=u*.686-.39)
    snow(pic,t,front=True)
    return pic,box


def stills(backdrop,raw):
    sheet = Image.new("RGB",(2064,1740),BG)
    d = ImageDraw.Draw(sheet)
    text(d,(47,70),"FANTASY SNOWFALL    /    FIRST LAUNCH",36,MINT,True)
    text(d,(46,150),"From the icon to the title",77,PAPER,True)
    text(d,(2016,147),"1.50 s   ·   One hit at 380 ms",40,MUTED,True,"rm")
    labels = ("Lift","Turn","Land","Rebound","Snow cap","First word","Both words","Hold")
    for i,(im,t,label) in enumerate(zip(raw,MARKS,labels,strict=True)):
        pic,_ = frame(backdrop,im,t)
        x,y = 46+i%4*496,231+i//4*748
        sheet.paste(pic.resize((478,618),FINE),(x,y))
        text(d,(x+3,y+665),label,36,MINT if t==.38 else PAPER,True)
        text(d,(x+473,y+665),f"{round(t*1000)} ms",30,MUTED,anchor="rm")
        if t==1.5: pic.save(DEST/"lockup.png")
    sheet.save(DEST/"contact-sheet.png")
    # Keep the real icon, quiet pose and turntable separate from the moving reel.
    page = Image.new("RGB",(1776,826),BG)
    d = ImageDraw.Draw(page)
    text(d,(48,68),"FANTASY SNOWFALL    /    APP ICON AND CAST",34,MINT,True)
    for i,(item,label) in enumerate(((ICON,"Installed art"),(MEDIA/CUE/"hit.png","228   ·   Contact"),
                                       (MEDIA/CUE/"reduced.png","900   ·   Reduce Motion"))):
        s = Image.open(item).convert("RGBA")
        s = s.crop(s.getbbox())
        s.thumbnail((504,504),FINE)
        x = (i*2+1)*296
        page.paste(s,(x-s.width//2,415-s.height//2),s)
        text(d,(x,739),label,35,PAPER,True,"mm")
    page.save(DEST/"reference.png")


def main():
    DEST.mkdir(parents=True,exist_ok=True)
    backdrop = scene()
    cue = catalog()[CUE]
    def shoot(times):
        return render(cue["rig"],SHOTS[CUE],times,2048,cue,alpha=True)
    samples = []
    def film():
        times = [i/60 for i in range(90)]
        for t,image in zip(times,shoot(times),strict=True):
            p,box = frame(backdrop,image,t)
            samples.append(box)
            yield p
    movie = encode(DEST/"film.mp4",film(),SIZE)
    stills(backdrop,shoot(MARKS))
    costs = addition(["titleGauge"],[CUE,"titleSet"])
    info = dict(film=movie,cue=CUE,rig=cue["rig"],prop="titleGauge",propCue="titleSet",costs=costs,
                contact=228,snow=384,still=900,firstContactFrame=23,frames=samples)
    (DEST/"review.json").write_text(json.dumps(info,indent=2)+"\n")
    (DEST/"index.md").write_text(f"""# Fantasy Snowfall · First launch

[One take at 60 fps](film.mp4) · [Exact poses](contact-sheet.png) · [App icon beside the two poses](reference.png) · [Final frame](lockup.png)

Use the snowGauge anchor at the centre with titleBeat and the titleGauge / titleSet partner. Start no live reading. The gauge drops at 380 ms (tick 228) and the layer of snow lands at 640 ms (384). Only the first contact is signalled. Hold both at 1.50 s (900) for Reduce Motion. The name sits on the second model with an individually rigged joint for each raised Nunito letter.

At 390 × 844 try an anchor height of 206 pt at (195, 603). Allow for the whole fall and the second word’s overshoot. The film uses a gentle camera move, sky, snow and a forest for the pitch. The app receives just the two skins and their motions. Lane feel decides placement.

| Actor | Model | Cue | Triangles |
|---|---|---|---:|
| Meter | snowGauge | [titleBeat](../titleBeat/film.mp4) | 23,084 |
| Lettering | [titleGauge](../titleGauge/film.mp4) | [titleSet](../titleSet/film.mp4) | 12,402 |

Added {costs['total']:,} B. The new mesh costs {costs['skins']:,} B, WebP {costs['stills']:,} B, both tracks {costs['cues']:,} B and catalog rows {costs['index']:,} B. [Frame bounds and timing](review.json) · [Transparent Reduce Motion](../titleBeat/reduced.png)
""")
    print(movie,costs)


if __name__=="__main__":
    main()
