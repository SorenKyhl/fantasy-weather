"""Sample both the shared and local city tracks at the same real-time clock."""
from __future__ import annotations
import json

from PIL import Image, ImageDraw
from inventory import city_costs
from review import (BG, MINT, MUTED, PAPER, LINE, FPS, MEDIA, TABLE,
                    Shot, bounds, catalog, encode, render, text)
from signatures import CITIES, SIGNATURES, STOPS

DEST = MEDIA/"signatures"
SIZE = 1170,1512
TILE = 376
RESIZE = Image.Resampling.LANCZOS
HOLD = 0.135
SECTIONS = (
    ("Fresh powder",("Buffalo","Denver","Cheyenne")),
    ("Brass and lights",("NewOrleans","Cleveland","LosAngeles")),
    ("High winds",("Miami","Seattle","Chicago")),
    ("In bloom",("Phoenix","Portland","Orlando")),
    ("Three landings",("SanAntonio","Bangor","Reno")),
    ("Running water",("KansasCity","SiouxFalls")),
    ("From the pool",("Boston","Houston")),
)


def scene(title,keys,page):
    frame = Image.new("RGB",SIZE,BG)
    d = ImageDraw.Draw(frame)
    text(d,(56,56),"FANTASY SNOWFALL    /    CITY SIGNATURES",29,MINT,True)
    text(d,(1114,56),f"{page:02}   /   {len(SECTIONS):02}",31,MUTED,anchor="rm")
    text(d,(52,145),title,80,PAPER,True)
    text(d,(275,255),"Shared",37,MUTED,True,"mm")
    text(d,(895,255),"Signature",37,MINT,True,"mm")
    text(d,(585,256),"CITY",25,MUTED,True,"mm")
    d.line((55,300,1115,300),LINE,3)
    for i,key in enumerate(keys):
        y = center(i,len(keys))
        title = CITIES[key][0]
        text(d,(585,y-30),title,40,PAPER,True,"mm")
        if i+1 < len(keys): d.line((55,y+190,1115,y+190),LINE,2)
    return frame


def center(i,n):
    return 870+round((i-(n-1)/2)*380)


def action(name,book,score_frame,count,shared):
    first,second = book["idle"+name],book["scored"+name]
    model = second["rig"]
    # Each loop reaches its neutral seam exactly at the switch. Both
    # scores start on that frame. Neither column is retimed to line up hits.
    for part,source,times in [
            ("idleWobble",first,[i/FPS for i in range(-score_frame,0)]),
            ("scored",second,[i/FPS for i in range(count-score_frame)])]:
        cue = book[part] if shared else source
        scale = CITIES[name][3]
        camera = Shot(name,"idle",scale,foot=.90,pitch=5)
        plan = [t+cue["seconds"] if t<0 else t for t in times]
        assert min(plan)>=-1e-6
        for image in render(model,camera,plan,TILE,cue,alpha=True):
            bounds(image,(model,part))
            yield image


def paint(page,title,keys,book,record):
    # A clean seam for each loop. Take at most the last two seconds so
    # the short shared idle and each local gesture meet at neutral.
    switch = 120
    count = switch+round((max(book["scored"+k]["seconds"] for k in keys)+HOLD)*FPS)
    scene0 = scene(title,keys,page)
    motions = [action(k,book,switch,count,shared) for k in keys for shared in (True,False)]
    for frame,panels in enumerate(zip(*motions,strict=True)):
        view = scene0.copy()
        draw = ImageDraw.Draw(view)
        for i,key in enumerate(keys):
            y = center(i,len(keys))
            for x,image in zip((275,895),panels[2*i:2*i+2]):
                view.paste(image,(x-TILE//2,y-TILE//2),image)
            hit = book["scored"+key]["hit"]
            now = (frame-switch)/FPS
            lit = hit<=now<hit+.118
            value = "Idle" if now<0 else f"{hit:.2f} s"
            if lit:
                draw.rounded_rectangle((495,y+15,675,y+84),34,fill=MINT)
            text(draw,(585,y+48),value,35,BG if lit else MINT if now>=0 else MUTED,True,"mm")
        if frame==switch+(book["scored"+keys[0]]["impacts"][0]+9)//10:
            view.save(DEST/(keys[0]+".png"),optimize=True)
        draw.line((60,1461,1110,1461),LINE,6)
        draw.line((60,1461,60+round(1050*frame/(count-1)),1461),MINT,6)
        yield view
    assert frame==count-1
    record.append(dict(name=title,keys=keys,start=sum(s["frames"] for s in record),frames=count,
                       switch=switch,hits=[book["scored"+key]["impacts"][0] for key in keys]))


def contact(book,prices):
    # Pair the two authored quiet poses from 3× plates. The score still
    # is its impact tick. No reprojection or hand posing.
    keys = list(CITIES)
    sheet = Image.new("RGB",(1800,2470),BG)
    d = ImageDraw.Draw(sheet)
    text(d,(60,65),"FANTASY SNOWFALL    /    17 CITY TOYS   +   2 FROM THE POOL",34,MINT,True)
    text(d,(58,157),"City signatures",84,PAPER,True)
    text(d,(1730,160),"Idle    /    Scored",39,MUTED,True,"rm")
    for i,key in enumerate(keys):
        x = 30+(i%3)*580
        y = 238+(i//3)*316
        label = CITIES[key][0]
        d.line((x+24,y,x+556,y),LINE,2)
        text(d,(x+34,y+41),label,34,PAPER,True)
        text(d,(x+536,y+42),f'{book["scored"+key]["hit"]:.2f} s',30,MINT,False,"rm")
        for j,kind in enumerate(("idle","scored")):
            with Image.open(MEDIA/(kind+key)/"96pt@3x.png") as plate:
                pic = plate.resize((236,236),RESIZE)
            sheet.paste(pic,(x+36+268*j,y+60),pic)
    text(d,(655,2197),"Houston and Boston",38,PAPER,True)
    text(d,(655,2261),"Two extra examples from the wider draft pool.",34,MUTED)
    text(d,(655,2333),f"{sum(row[-1] for row in prices.values()):,} bytes with the catalog. All original skins.",34,MINT,True)
    sheet.save(DEST/"contact-sheet.png",optimize=True)


def main():
    DEST.mkdir(parents=True,exist_ok=True)
    book = catalog()
    assert ["city"+k for k in list(CITIES)[:16]]==list(TABLE)[:16]
    assert set(k for _,keys in SECTIONS for k in keys)==set(CITIES)
    assert list(STOPS)==list(CITIES) and len(SIGNATURES)==39
    prices = city_costs()
    contact(book,prices)
    record = []
    def run():
        for i,(title,keys) in enumerate(SECTIONS):
            yield from paint(i+1,title,keys,book,record)
    movie = encode(DEST/"film.mp4",run(),size=SIZE)
    data = dict(film=movie,scenes=record,costs=prices)
    (DEST/"review.json").write_text(json.dumps(data,indent=2)+"\n")
    lines = ["# City signatures","", "[Film](film.mp4) · [Poses](contact-sheet.png) · [Timings](review.json)","",
             "Both sides switch from idle to score together. The left uses the shared wobble and pulse. "
             "The right uses a movement made for the object. The number lights up at its own impact. "
             "The quiet left pose at the end of a long beat is the shared pulse’s final hold.","",
             "The first 16 rows are the two sample teams. Cheyenne completes the request. "
             "Boston and Houston are the other two examples from the draft pool. Each row links to both comparisons. "
             "The catalog cost includes a separator per new entry. Buffalo’s cost includes the two muzzle jets and four "
             "snow arcs on the existing snowPuff mesh. Other toys draw one skin. No extra geometry ships.","",
             "| City | Silent loop | Scored take | Hit tick | Cue bytes | Catalog bytes | Total bytes | Triangles |",
             "|---|---|---|---:|---:|---:|---:|---:|"]
    for key,(raw,table,total) in prices.items():
        rec = json.loads((MEDIA/("scored"+key)/"review.json").read_text())
        triangles = rec["triangles"]
        if key=="Buffalo": triangles += json.loads((MEDIA/"bisonFlurry/review.json").read_text())["triangles"]
        lines.append(f"| {CITIES[key][0]} | [idle{key}](../idle{key}/film.mp4) | "
                     f'[scored{key}](../scored{key}/film.mp4) | {rec["impacts"][0]} | {raw:,} | {table:,} | '
                     f'{total:,} | {triangles:,} |')
    (DEST/"index.md").write_text("\n".join(lines)+"\n")
    print(movie,sum(x[2] for x in prices.values()),"bytes")


if __name__=="__main__":
    main()
