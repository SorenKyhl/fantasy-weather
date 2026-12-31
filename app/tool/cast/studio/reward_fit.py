"""Fit the six earned pieces to the reward scenes in 12150a9.

Use the actual cast camera, uploaded skins and depth coverage on Mac Metal.
Guide lines delimit the viewport, safe area and the start of the badge title.
The two cameras use identical timing. Flutter's animated stand, shake,
confetti, travel to the shelf and share action are outside this test.
"""
from functools import lru_cache
import json
from math import floor

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from catalogue import APP, camera as front
from collection import WINDOW, fit
from framing import camera, extent
from review import BG, FPS, LINE, MEDIA, MINT, MUTED, PAPER, SHOTS, catalog, encode, header, text

DEST = MEDIA/"reward-fit"
SCREENS = [(320,700,25),(390,844,47),(420,912,62)]
TAKES = ["revealWeek","revealSeason","revealSnow","revealUpset","revealLineup","showInvite"]
CANVAS = (1170,1216)
PEACH = "#FFAD85"
LETTER_HEIGHT = .066
FONT = APP/"assets/fonts/Inter.ttf"  # Existing app font, SIL OFL.
# The server's invite alphabet. Stress cases are test strings only.
ALPHABET = "23456789ABCDEFGHJKMNPQRSTUVWXYZ"


@lru_cache(maxsize=20)
def face(size):
    font = ImageFont.truetype(str(FONT),size)
    font.set_variation_by_axes([14,900])
    return font


def letter_metrics(side,fraction):
    font = face(round(side*fraction))
    advances = {c:font.getlength(c) for c in ALPHABET}
    masks = {c:font.getmask(c).getbbox() for c in ALPHABET}
    widest = max(advances,key=advances.get)
    ink = max(box[2]-box[0] for box in masks.values())
    return dict(sidePx=side,fraction=fraction,emPx=font.size,widest=widest,cellPx=side*.08,
                advancePx=advances[widest],inkWidthPx=ink,inkGapPx=round(side*.08-ink,3))


def label(art,word,fraction):
    # Centre individual ink boxes exactly like six separate letter cells.
    size = art.width
    x,y,w,h = WINDOW
    font = face(round(size*fraction))
    ink = ImageDraw.Draw(art)
    for i,ch in enumerate(word):
        l,t,r,b = font.getbbox(ch)
        at = ((x+w*(i+.5)/6)*size-(l+r)/2, (y+h/2)*size-(t+b)/2)
        ink.text(at,ch,fill=PAPER,font=font)


def code_plate():
    # Stress the same six-column box on the real 3× ticket plates.
    checks = []
    sheet = Image.new("RGB",(1170,1264),BG)
    pen = header(sheet,"Code width","inviteTicket","Inter   /   900")
    for j,(size,color) in enumerate(((.086,MUTED),(LETTER_HEIGHT,MINT))):
        text(pen,(295+580*j,214),f"{size*100:g}% of the square",34,color,True,"mm")
    for row,(side,word) in enumerate(((296,"WWWWWW"),(366,"WMWMWM"),(396,"SAMPLE"))):
        original = Image.open(MEDIA/"inviteTicket"/f"{side}pt@3x.png").convert("RGBA")
        fit(original)
        for j,frac in enumerate((.086,LETTER_HEIGHT)):
            art = original.copy()
            check = letter_metrics(art.width,frac)
            assert check["widest"]=="W"
            assert (check["inkGapPx"]>0)==(j==1)
            if j==1: assert check["advancePx"]<check["cellPx"]
            checks.append(check)
            label(art,word,frac)
            art = art.resize((550,550),Image.Resampling.LANCZOS).crop((0,131,550,418))
            sheet.paste(art,(21+580*j,254+304*row),art)
    text(pen,(50,1196),"Stress samples only   /   Keep the code as app text",32,MUTED)
    sheet.save(DEST/"type.png")
    sheet.resize((390,421),Image.Resampling.LANCZOS).save(DEST/"type-phone.png")
    return checks


def dimensions(screen,cue,fitted):
    width,height,top = screen
    model = cue["rig"]
    fit_info = front(model)
    x = width/2
    if model=="weekTrophy":
        square = 310
        y = height*.585
        anchor = min(262,floor(.77*width))
    elif model=="seasonTrophy":
        square = 350
        y = height*.5
        anchor = min(262,floor(.61*width))
    elif model.endswith("Badge"):
        square = 86
        x = 67
        y = top+56
        anchor = 64
    else:
        assert model=="inviteTicket"
        square = min(width-24,400)
        y = height*.43
        anchor = min(262,floor(width*.62))
    if fitted:
        square = anchor/(2*fit_info["scale"])
    else:
        anchor = square*2*fit_info["scale"]
    if model.endswith("Badge") or model=="inviteTicket":
        y += (fit_info["foot"]-.5)*square
    return dict(width=width,height=height,topInset=top,square=square,anchorHeight=anchor,
                foot=[x,y],titleX=114 if model.endswith("Badge") else None)


def panel(art,view,word="",fraction=LETTER_HEIGHT):
    x,y = view["foot"]
    w = view["width"]
    side = view["square"]
    top = view["topInset"]
    # Enlarge the badge corner without changing its camera.
    span = w if not view["titleX"] else 158
    origin = 0 if not view["titleX"] else top-23
    factor = 536/span
    if word:
        pixels = art.width/1000
        edge = round(side*pixels)
        rect = round(art.width/2-edge/2),round(art.width/2-edge*.756)
        tile = art.crop((*rect,rect[0]+edge,rect[1]+edge))
        label(tile,word,fraction)
        art.paste(tile,rect)
    # All photos have the foot at their centre on a 1000 pt film gate.
    left = 500-x
    y0 = 500-y+origin
    rect = (left,y0,left+span,y0+790/factor)
    tile = art.crop(tuple(round(v*art.width/1000) for v in rect))
    out = Image.new("RGB",(536,790),"#17263B")
    p = ImageDraw.Draw(out)
    safe = round((top-origin)*factor)
    p.rectangle((0,0,535,safe),fill="#0D1525")
    p.line((0,safe,535,safe),MUTED,2)
    if view["titleX"]:
        pos = round(view["titleX"]*factor)
        p.line((pos,safe,pos,780),MUTED,2)
        text(p,(pos+17,safe+52),"Text",28,MUTED)
    tile = tile.resize(out.size,Image.Resampling.LANCZOS)
    out.paste(tile,(0,0),tile)
    return out


def window_check(obj,view):
    last = catalog()["showInvite"]["seconds"]
    end, = camera(obj,view,[last],3000)
    quiet, = camera(obj,view,[0],3000,quiet=True)
    assert end.tobytes()==quiet.tobytes()
    side = round(3*view["square"])
    x,y = round(1500-side/2),round(1500-side*.756)
    crop = end.crop((x,y,x+side,y+side))
    box = fit(crop)
    ink = np.asarray(crop.crop(box))
    check = letter_metrics(side,LETTER_HEIGHT)
    assert check["inkGapPx"]>0 and check["advancePx"]<check["cellPx"]
    check.update(maxBackgroundRGB=int(ink[:,:,:3].max()),alphaMin=int(ink[:,:,3].min()))
    return check


def record(screen,name,rows):
    cue = catalog()[name]
    obj = dict(cue=name,model=cue["rig"])
    w,h,top = screen
    views = [dimensions(screen,cue,i==1) for i in range(2)]
    frame = Image.new("RGB",CANVAS,BG)
    pen = header(frame,SHOTS[name].title,name,f"{w} × {h} pt")
    for j,view in enumerate(views):
        view.update(limits=[0]*4,clearance=1000)
        cap = "From still" if not j else "Fitted"
        text(pen,(298+574*j,211),f'{cap}   /   {view["anchorHeight"]:.0f} pt',34,MUTED if not j else MINT,True,"mm")
        if name=="showInvite":
            view["textWindow"] = window_check(obj,view)
    # 120 Hz actual posed geometry plus any exact contact off that grid.
    ticks = sorted(set(range(0,cue["duration"]+1,5))|set(cue["impacts"])|{cue["duration"]})
    t = [n/600 for n in ticks]
    shots = [camera(obj,v,t,1500) for v in views]
    best = None
    end = None
    start = sum(row["frames"] for row in rows)
    def compose(tiles,at,word=""):
        canvas = frame.copy()
        for j,(image,view) in enumerate(zip(tiles,views,strict=True)):
            pane = panel(image.copy(),view,word)
            canvas.paste(pane,(30+574*j,255))
        draw = ImageDraw.Draw(canvas)
        badge = views[0]["titleX"] is not None
        guide = "Top inset and title start" if badge else "Top inset"
        if word: guide = "Sample text after settle"
        text(draw,(44,1094),guide,32,MUTED)
        text(draw,(1123,1094),f"{at:.3f} s",32,MINT,True,"rm")
        for j,v in enumerate(views):
            margin = v["clearance"]
            msg = f"{abs(margin):.1f} pt outside" if margin<0 else f"{margin:.1f} pt clear"
            text(draw,(298+574*j,1162),msg,33,PEACH if margin<0 else MINT,True,"mm")
        return canvas
    count = 0
    for tick,a,b in zip(ticks,*shots,strict=True):
        images = (a,b)
        replace = False
        for j,(im,v) in enumerate(zip(images,views,strict=True)):
            limits = extent(im)
            v["limits"] = list(map(max,v["limits"],limits))
            x,y = v["foot"]
            space = [x,y-top,(v["titleX"] or w)-x,h-y]
            clearance = min(full-used for full,used in zip(space,limits))
            if clearance < v["clearance"]:
                v.update(clearance=clearance,tightestTick=tick)
                if j==0: replace=True
        if replace: best = compose(images,tick/600)
        if tick%10==0:
            count += 1
            yield compose(images,tick/600)
        if tick==cue["duration"]: end=images
    assert end is not None and best is not None
    assert views[1]["clearance"]>=5,(w,name,views[1])
    best.save(DEST/f"{name}-{w}.png")
    for k in range(1,55 if name=="showInvite" else 19):
        letters = "SAMPLE"[:max(0,min(6,int((k/FPS-.06)/.09)+1))] if name=="showInvite" and k/FPS>=.06 else ""
        canvas = compose(end,cue["seconds"]+k/FPS,letters)
        count+=1
        yield canvas
    if name=="showInvite": canvas.save(DEST/f"code-{w}.png")
    rows.append(dict(**obj,views=views,samples=len(ticks),startFrame=start,frames=count))
    print(w,name,*(round(v["clearance"],2) for v in views),flush=True)


def guide(data):
    lines = ["# Reward clearances","",
        "[Film](film.mp4) · [Camera pairs](contact-sheet.png) · [Code width](type.png) · [Geometry](review.json)","",
        "The left side converts the still squares in the Play table lab to native anchor heights. "
        "The right side gives the turn, jump and unfolding wings more room. Both show the same packed take at full speed. "
        "Numbers under the panels are the tightest clearances observed so far. An orange number means the silhouette "
        "passed a side, the top safe line or the start of a badge title. The badge shots enlarge the top-left corner.",
        "",
        "Values in points use three hypothetical portrait viewports. Anchor coordinates are the foot. "
        "The Mac Metal check samples the depth pass every five ticks at 600 Hz and at exact impacts. "
        "The measurement grid is ⅔ pt. These are static anchors, with no inherited transition or screen shake. "
        "Allow extra space for the actual insets, glow, stands, shelf travel, overlays and share flight.","",
        "| View | Inset | Take | Left height | Left margin | Right height | Right foot | Right margin |",
        "|---|---:|---|---:|---:|---:|---|---:|"]
    for row in data:
        l,r=row["views"]
        w=r["width"]
        x,y=r["foot"]
        n=row["cue"]
        lines.append(f'| {w} × {r["height"]} | {r["topInset"]} | [{n}]({n}-{w}.png) | {l["anchorHeight"]:.1f} | '
                     f'{l["clearance"]:.1f} | {r["anchorHeight"]} | {x:g}, {y:.2f} | {r["clearance"]:.1f} |')
    lines.extend(["","## Invite text","",
        "For the ticket use a square of anchor height divided by 0.874. Centre it at x = 0.5 of the view width and y = 0.43 "
        "of its height. The foot is 0.256 square sides below the centre. Reserve the rectangle (0.16, 0.42, 0.48, 0.16) "
        "within that square. It stays opaque and dark in every final and reduced frame tested.",
        "",
        "Keep the code as six text cells. Each cell is 8% of the square. Inter Black at 8.6% can overlap on consecutive W glyphs. "
        "At 6.6% every character in the game alphabet fits across the tested widths. This test compares ink widths with FreeType "
        "at 3×. Check Flutter shaping, enlarged text and accessibility on the real screen. Use selectable text outside a small ticket.",
        "",
        "The example prints SAMPLE at 90 ms intervals after the ticket settles, starting 60 ms after local time 0.9 s. "
        "That gap comes from the lab’s hitstop. In Reduce Motion the code can appear immediately.",
        ""])
    (DEST/"index.md").write_text("\n".join(lines))


def main():
    DEST.mkdir(parents=True,exist_ok=True)
    rows = []
    check = code_plate()
    def film():
        for screen in SCREENS:
            for name in TAKES:
                yield from record(screen,name,rows)
    info = encode(DEST/"film.mp4",film(),CANVAS)
    assert sum(r["frames"] for r in rows)==int(info["nb_frames"])
    sheet = Image.new("RGB",(3*585,6*608),BG)
    for i,row in enumerate(rows):
        im = Image.open(DEST/f'{row["cue"]}-{row["views"][0]["width"]}.png')
        sheet.paste(im.resize((585,608),Image.Resampling.LANCZOS),(i//6*585,i%6*608))
    sheet.save(DEST/"contact-sheet.png")
    (DEST/"review.json").write_text(json.dumps(dict(film=info,records=rows,letters=check),indent=2)+"\n")
    guide(rows)
    print(info,flush=True)


if __name__=="__main__":
    main()
