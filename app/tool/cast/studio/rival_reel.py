"""Two simultaneous matchups, one playhead per pair. The grip grid compares all eight opponents."""
from __future__ import annotations
from concurrent.futures import ThreadPoolExecutor
import json

from PIL import Image, ImageDraw
from inventory import duel_costs
from review import (BG, MINT, MUTED, PAPER, LINE, FPS, MEDIA, OUT, SHOTS,
                    bounds, catalog, encode, render, text)
from rivalry import DUELS, BEATS, OPPONENT, ROLES

DEST = MEDIA/"rivalry"
SIZE = 1170,1512
RESIZE = Image.Resampling.LANCZOS
PAGES = (("Bear","Sun"),("Cactus","Yeti"),("Bolt","Snowman"),("Penguin","Drop"))


def crop(art, width, label):
    # Preserve the floor and scale through the entire arc, including
    # shots with a long hold and no marks near the edge.
    x,y,r,b = bounds(art,label)
    a = round(art.height*.265)
    z = round(art.height*.734)
    assert y>a and b<z,(label,y,b,a,z)
    return art.crop((0,a,art.width,z)).resize((width,round(width*.469)),RESIZE)


def grips(book):
    # A bright frame marks the v1 catalog opponent in each row. We still
    # test the support plane for every other combination in the authoring rig.
    sheet = Image.new("RGB",(2556,1668),BG)
    d = ImageDraw.Draw(sheet)
    text(d,(52,62),"FANTASY SNOWFALL    /    STUDIO GRIP TEST",35,MINT,True)
    text(d,(50,149),"64 handshakes",78,PAPER,True)
    text(d,(2510,152),"Teal marks the 8 defaults. All 64 pairs share the same clock.",37,MUTED,anchor="rm")
    players = list(OPPONENT)
    for i,who in enumerate(players):
        text(d,(368+285*i,256),who,34,PAPER,True,"mm")
        text(d,(42,358+159*i),who,34,PAPER,True)
    def snap(key):
        l,r = key
        c = book["duelShake"+l]
        partner = book["rivalShake"+r]
        frame, = render(c["rig"],SHOTS[c["name"]],[c["hit"]],540,c,alpha=True,
                        extra={"PROP_TAKE":OUT/partner["file"]})
        return crop(frame,279,l+r)
    tests = [(l,r) for l in players for r in players]
    with ThreadPoolExecutor(max_workers=2) as workers:
        for i,((left,right),image) in enumerate(zip(tests,workers.map(snap,tests),strict=True)):
            x = 228+285*(i%8)
            y = 291+159*(i//8)
            color = MINT if right==OPPONENT[left] else LINE
            d.rounded_rectangle((x,y,x+278,y+147),18,outline=color,width=4 if color==MINT else 2)
            sheet.paste(image,(x,y+7),image)
    text(d,(50,1617),"LEFT    /    rows",30,MUTED,True)
    text(d,(1280,1617),"RIGHT    /    columns",30,MUTED,True,"mm")
    text(d,(2510,1617),"288 ticks   ·   0.480 s",32,MINT,True,"rm")
    sheet.save(DEST/"grips.png",optimize=True)


def comparison(book):
    image = Image.new("RGB",(2500,2464),BG)
    d = ImageDraw.Draw(image)
    text(d,(60,61),"FANTASY SNOWFALL    /    RIVALRY",34,MINT,True)
    text(d,(57,151),"One clock, two players",82,PAPER,True)
    text(d,(2440,153),"Reduce Motion    /    32 stills",41,MUTED,anchor="rm")
    for j,(beat,(label,_,_)) in enumerate(BEATS.items()):
        x = 332+529*j
        text(d,(x+258,261),label,43,PAPER,True,"mm")
        for i,who in enumerate(OPPONENT):
            y = 309+i*266
            key = "duel"+beat+who
            if j==0:
                d.line((56,y,2445,y),LINE,3)
                text(d,(66,y+88),who,40,MINT,True)
                text(d,(66,y+153),"vs "+OPPONENT[who],33,MUTED)
            c = book[key]
            frame, = render(c["rig"],SHOTS[key],[0],710,c,alpha=True,extra={"STILL":1})
            art = crop(frame,521,key)
            image.paste(art,(x,y+4),art)
    image.save(DEST/"contact-sheet.png",optimize=True)


def background(page,lefts,beat):
    view = Image.new("RGB",SIZE,BG)
    d = ImageDraw.Draw(view)
    label = BEATS[beat][0]
    text(d,(54,59),"FANTASY SNOWFALL    /    RIVALRY",31,MINT,True)
    text(d,(1116,59),f"ROUND    {page:02}   /   04",32,MUTED,anchor="rm")
    text(d,(52,154),label,86,PAPER,True)
    for j,who in enumerate(lefts):
        y = 305+557*j
        d.line((56,y-64,1114,y-64),LINE,3)
        text(d,(320,y),who,46,MINT if beat=="Flex" else PAPER,True,"mm")
        text(d,(850,y),OPPONENT[who],46,MINT if beat=="Slump" else PAPER,True,"mm")
        text(d,(585,y),"VS",30,MUTED,True,"mm")
    return view


def stage(page,who,beat,cues,record):
    names = ["duel"+beat+actor for actor in who]
    takes = [cues[k] for k in names]
    hero = takes[0]
    assert takes[1]["impacts"]==hero["impacts"] and takes[1]["duration"]==hero["duration"]
    times = [i/FPS for i in range(round(hero["seconds"]*FPS))]
    body = background(page,who,beat)
    streams = [render(t["rig"],SHOTS[t["name"]],times,798,t,alpha=True) for t in takes]
    impact = (hero["impacts"][0]+9)//10
    for i,actors in enumerate(zip(*streams,strict=True)):
        canvas = body.copy()
        d = ImageDraw.Draw(canvas)
        for slot,frame in enumerate(actors):
            shot = crop(frame,986,(names[slot],i))
            canvas.paste(shot,(92,329+557*slot),shot)
        lit = impact<=i<impact+8
        if lit: d.rounded_rectangle((723,102,1110,200),49,fill=MINT)
        text(d,(918,151),f'Hit    {hero["hit"]:.3f} s',43,BG if lit else MINT,True,"mm")
        for j,k in enumerate(BEATS):
            begin = 61+j*266
            visible = k==beat
            d.line((begin,1380,begin+245,1380),LINE,7)
            if visible:
                d.line((begin,1380,begin+round(245*(i+1)/len(times)),1380),MINT,7)
            text(d,(begin+122,1440),BEATS[k][0],33,PAPER if visible else MUTED,visible,"mm")
        if page==1 and i==impact:
            canvas.save(DEST/(beat+".png"),optimize=True)
        yield canvas
    record.append(dict(names=names,hit=hero["impacts"][0],contactFrame=impact,
                       start=sum(v["count"] for v in record),count=len(times)))


def main():
    book = catalog()
    assert sorted(k for pair in PAGES for k in pair)==sorted(OPPONENT)
    assert all(OPPONENT[r]==l for l,r in OPPONENT.items())
    DEST.mkdir(exist_ok=True,parents=True)
    grips(book)
    comparison(book)
    print("64 grip samples and 32 quiet pairs",flush=True)
    record = []
    def run():
        for i,pair in enumerate(PAGES):
            for beat in BEATS:
                yield from stage(i+1,pair,beat,book,record)
            print(pair,flush=True)
    movie = encode(DEST/"film.mp4",run(),size=SIZE)
    prices = duel_costs()
    data = dict(film=movie,matches=record,opponents=OPPONENT,costs=prices)
    (DEST/"review.json").write_text(json.dumps(data,indent=2)+"\n")
    notes(book,prices)
    print(movie,sum(v["total"] for v in prices.values()),"bytes")


def notes(book,prices):
    lines = ["# Rivalry","","[Film](film.mp4) · [32 quiet pairs](contact-sheet.png) · [64 grip tests](grips.png) · [Clock](review.json)","",
             "Two matchups at once. The four beats run at their original speed. The hit label lights on the first film frame "
             "at or after the authored tick. The pair starts and finishes in the same pose. All feedback belongs to the left track.",
             "","The teal frames mark the eight defaults. Omit both partner fields to select the default. With globe’s rivalry "
             "override, set both fields to play any of the 64 pairs, including mirrors. Use the same beat on both sides. "
             "For example, place or play `bearAvatar` with `duelFlexBear`, `prop: yetiAvatar` and `propCue: rivalFlexYeti`. "
             "Only the left sends feedback. These are offline renders. The left cue films compare with the start. The right "
             "cue films isolate the other player beside the same performance.","",
             "Use the left character’s model as the anchor and request its primary. The rows below show the catalog defaults. "
             "Each pair adds zero mesh bytes and triangles. The last column is the geometry drawn for the two actors.","",
             "| Match | Primary | Partner | Seconds | Hit | Quiet | Cues in bytes | Catalog bytes | Total bytes | Triangles |",
             "|---|---|---|---:|---:|---:|---:|---:|---:|---:|"]
    for k,(_,other) in DUELS.items():
        beat,l,r = ROLES[k]
        c = book[k]
        price = prices[k]
        triangles = sum(json.loads((MEDIA/book[a]["rig"]/"review.json").read_text())["triangles"]
                        for a in (k,other))
        lines.append(f'| {l} vs {r} | [{k}](../{k}/film.mp4) | [{other}](../{other}/film.mp4) | '
                     f'{c["seconds"]} | {c["impacts"][0]} | {c["still"]} | {price["cues"]:,} | '
                     f'{price["index"]:,} | {price["total"]:,} | {triangles:,} |')
    (DEST/"index.md").write_text("\n".join(lines)+"\n")


if __name__=="__main__":
    main()
