"""Screen-space proof with production anchor math and actual Metal coverage."""
import json
from math import ceil
from PIL import Image, ImageDraw
from review import (BG, FPS, LINE, MEDIA, MINT, MUTED, PAPER, WORK, SHOTS,
                    bounds, catalog, encode, header, render, text)

DEST = MEDIA/"framing"
PICK = MEDIA/"pickClock"
LARGE = Image.Resampling.LANCZOS
SCALES = {320:132,390:164}
TOYS = ("pickSmall","pickGood","pickGreat")


def views(item,width,height,side=False):
    return next(v for v in item["views"] if v["width"]==width and v["anchorHeight"]==height
                and (v["foot"][0] != width/2)==side)


def camera(item, view, stops, resolution=1500, quiet=False):
    config = dict(VIEW_W=view["width"],VIEW_H=view["height"],ANCHOR_H=view["anchorHeight"],
                  ANCHOR_X=view["foot"][0],ANCHOR_Y=view["foot"][1],STILL=int(quiet),
                  STUDY=0,TEST_BOUNDS=1)
    name = item["cue"]
    cue = catalog()[name]
    return render(item["model"],SHOTS[name],stops,resolution,cue,alpha=True,extra=config,
                  runner=WORK/"screen")


def extent(image):
    x,y,r,b = bounds(image,"film gate")
    unit = 1000/image.width
    return [500-x*unit,500-y*unit,r*unit-500,b*unit-500]


def clip(image,width,above,below):
    zoom = image.width/1000
    return image.crop(tuple(round(v*zoom) for v in (500-width/2,500-above,500+width/2,500+below)))


def check(item, view):
    samples = sorted(set(view["peaks"]))
    edges = list(zip(*(extent(img) for img in camera(item,view,[tick/600 for tick in samples],2000))))
    measured = [max(e) for e in edges]
    error = [round(v-max(0,m),2) for v,m in zip(view["limits"],measured)]
    print(item["cue"],view["width"],view["anchorHeight"],"delta",error,flush=True)
    return dict(cue=item["cue"],width=view["width"],anchorHeight=view["anchorHeight"],
                ticks=samples,pixels=measured,errorPt=error)


def timing(name, impact):
    cue = catalog()[name]
    mark, = cue["impacts"]
    start = impact-mark
    assert start >= 0
    return dict(cue=name,startTick=start,localTick=mark,contactTick=impact,
                endTick=start+cue["duration"])


def pick_clock(rows):
    """One moment clock. Do not alter playback speed to line up the three hits."""
    PICK.mkdir(parents=True,exist_ok=True)
    # FeelCue.at denotes a hit. The fall and the wind-up overlap on the great pick.
    drop = timing("drop",420)
    takes = [timing(name,600) for name in TOYS]
    assert [drop["startTick"]]+[c["startTick"] for c in takes] == [288,471,417,336]
    assert max(c["endTick"] for c in takes)==1086
    # The lab pauses the scene for 70 ms on the drop. Native takes use an
    # independent clock. Translate the target before subtracting the lead.
    with_stop = [timing(name,642) for name in TOYS]
    assert [c["startTick"] for c in with_stop] == [513,459,378]
    assert max(c["endTick"] for c in with_stop)==1128
    # Use the camera in the lower right of the phone, 34 pt bottom inset.
    # Frame samples land on the moment's grid. Preserve fractional clip times.
    frames = range(121)
    poses = {}
    records = {}
    for entry in takes:
        name = entry["cue"]
        data = rows[name]
        records[name] = {}
        times = [max(0,min(i*10,entry["endTick"])-entry["startTick"])/600 for i in frames]
        stops = sorted(set(times))
        assert entry["localTick"]/600 in stops
        for height in (112,88):
            ref = views(data,390,height,True)
            samples = camera(data,ref,stops,2000)
            strips = []
            worst = [0]*4
            for img in samples:
                edges = extent(img)
                worst = list(map(max,worst,edges))
                strips.append(clip(img,150,158,12))
            records[name][height] = worst
            if height==88:
                assert all(m < n-5 for m,n in zip(worst,[75,158,75,12])), (name,worst)
            poses[name,height] = [strips[stops.index(t)] for t in times]
            print("Pick",name,height,worst,flush=True)
    toy = dict(cue="drop",model="citySaltLakeCity")
    # A 36 pt toy in the fourth socket. The draft owns the dust ring.
    slot = dict(width=390,height=844,anchorHeight=36,foot=[44.9+3*(390-89.8)/7,155])
    moments = [max(0,min(i*10,drop["endTick"])-drop["startTick"])/600 for i in frames]
    stops = sorted(set(moments))
    art = [clip(img,90,103,9) for img in camera(toy,slot,stops,2000)]
    assert moments[42]==.22
    size = (1170,2292)
    base = Image.new("RGB",size,BG)
    pen = header(base,"One pick, three reactions","PICK","60 fps")
    text(pen,(58,217),"Salt Lake City",39,PAPER,True)
    text(pen,(58,273),"Toy lands at 0.70 s",32,MUTED)
    text(pen,(1112,217),"All three hit at 1.00 s",36,MINT,True,"rm")
    text(pen,(1112,273),"150 × 170 pt slot",31,MUTED,False,"rm")
    for j,height in enumerate((112,88)):
        text(pen,(299+572*j,441),f"Anchor   {height} pt",34,MUTED if j==0 else MINT,True,"mm")
    for i,entry in enumerate(takes):
        y = 476+587*i
        text(pen,(585,y+554),entry["cue"]+f'    /    start at {entry["startTick"]/600:.3f} s',
             32,PAPER,True,"mm")
        for j in range(2):
            x = 74+572*j
            pen.rounded_rectangle((x-2,y-2,x+451,y+511),20,fill="#16253B",outline=LINE,width=2)
    def movie():
        for f in frames:
            picture = base.copy()
            draw = ImageDraw.Draw(picture)
            if f*10>=drop["startTick"]:
                tile = art[stops.index(moments[f])]
                picture.paste(tile,(495,163),tile)
            draw.rounded_rectangle((58,390,1112,399),4,LINE)
            pos = 58+1054*f/120
            if f: draw.rounded_rectangle((58,390,pos,399),4,MINT)
            for mark in (42,60):
                x = 58+1054*mark/120
                draw.line((x,375,x,413),MINT if f>=mark else PAPER,5)
            draw.ellipse((pos-10,384,pos+10,404),fill=MINT)
            text(draw,(57,342),f"{f/60:0.3f} s",33,MINT,True)
            for i,name in enumerate(TOYS):
                for j,height in enumerate((112,88)):
                    tile = poses[name,height][f].resize((450,510),LARGE)
                    picture.paste(tile,(74+572*j,476+587*i),tile)
            if f in (42,60,81):
                picture.save(PICK/f"frame-{f:03}.png")
            if f==60:
                picture.save(PICK/"contact-sheet.png")
                picture.resize((390,764),LARGE).save(PICK/"phone.png")
            yield picture
    film = encode(PICK/"film.mp4",movie(),size)
    record = dict(film=film,ticksPerSecond=600,impacts=[drop,*takes],slot=slot,
                  filmClock="continuous",with70msHold=[drop,*with_stop],
                  heroFoot=[301,732],heroSlot=[150,170],metalLimits=records,
                  source="feel_moment.dart and feel_sound.dart in c10664c")
    (PICK/"review.json").write_text(json.dumps(record,indent=2)+"\n")


def read():
    raw = json.loads((DEST/"points.json").read_text())
    return raw,{r["cue"]:r for r in raw if r["model"]=="mascot"}


GESTURES = ("enter","thumbsUp","stamp","yourTurn","cheerBig","win","pickGreat","spinFront")


def render_pair(row,width,stops,pixels):
    take = row["cue"]
    height = SCALES[width]
    gap = 24 if width==390 else 20
    left,right = [views(row,width,h) for h in (220,height)]
    w = 546
    top = left["height"]//2
    factor = w/width
    h = round((top+48)*factor)
    size = (1170,1080)
    layout = Image.new("RGB",size,BG)
    pen = header(layout,SHOTS[take].title,take,f"{width} × {left['height']} pt")
    for j,(scale,below) in enumerate(((220,12),(height,gap))):
        cx = 293+584*j
        text(pen,(cx,211),f"{scale} pt   /   {below} below",34,MUTED if not j else MINT,True,"mm")
        pen.rounded_rectangle((cx-274,257,cx+274,258+h),3,fill="#15263D",outline=LINE,width=2)
    first = camera(row,left,stops,pixels)
    second = camera(row,right,stops,pixels)
    for t,a,b in zip(stops,first,second,strict=True):
        picture = layout.copy()
        draw = ImageDraw.Draw(picture)
        for j,tile in enumerate((a,b)):
            x = 20+584*j
            cut = clip(tile,width,top,48).resize((w,h),LARGE)
            picture.paste(cut,(x,258),cut)
            curtain = 258+round((top+(gap if j else 12))*factor)
            draw.rectangle((x,curtain,x+w-1,258+h),fill=LINE)
            draw.line((x,curtain,x+w-1,curtain),MINT if j else MUTED,3)
        text(draw,(49,1020),"Centred foot   /   sheet edge",31,MUTED)
        text(draw,(1118,1020),f"{t:.3f} s",34,MINT,True,"rm")
        yield picture


def takes(rows):
    # Peak of the entrance, strike, jump, farthest extension of the crown.
    samples = [("enter",1),("stamp",3),("cheerBig",1),("win",2)]
    for width in SCALES:
        sheet = Image.new("RGB",(1560,1440),BG)
        for i,(key,edge) in enumerate(samples):
            row = rows[key]
            tick = views(row,width,220)["peaks"][edge]
            frame, = render_pair(row,width,[tick/600],2000)
            frame.save(DEST/f"{key}-{width}.png")
            frame.resize((390,360),LARGE).save(DEST/f"{key}-{width}-phone.png")
            sheet.paste(frame.resize((780,720),LARGE),(780*(i%2),720*(i//2)))
        sheet.save(DEST/("contact-sheet.png" if width==390 else "contact-sheet-320.png"))
    def shots():
        for width in (390,320):
            for key in GESTURES:
                cue = catalog()[key]
                frames = [i/FPS for i in range(round(cue["seconds"]*FPS)+1)]
                for image in render_pair(rows[key],width,frames,1000):
                    yield image
                for _ in range(12): yield image
    return encode(DEST/"film.mp4",shots(),(1170,1080))


def guide(raw,rows):
    lines = [
        "# Onboarding clearances","",
        "The anchor is the foot. Values are whole logical points from that foot, rounded outwards, "
        "for the foreground mesh and any companion. The order is **left / above / right / below**. "
        "Read these as measured minima for two example cameras. Leave extra room for shadows, particles and safe insets. "
        "Measure the actual overlay if the anchor, view, safe area or globe centre moves.","",
        "The Mac check uses the production CastCommand parser, CastCueLibrary, CastPlayback, CastAnchor and Projection. "
        "It projects the skinned vertices every 5 ticks at 600 Hz, plus contacts, still ticks and final poses. "
        "The paired captures use the same camera and the Metal depth buffer. The lines show a hypothetical sheet edge. "
        "They do not depict actual Flutter windows. Crossfades from a different pose are excluded.","",
        "[Film](film.mp4) · [390 pt](contact-sheet.png) · [320 pt](contact-sheet-320.png) · "
        "[Pick timing](../pickClock/film.mp4) · [All samples](points.json)","",
        "| Mascot | 320 at 132 | 320 at 220 | 390 at 164 | 390 at 220 |","|---|---|---|---|---|"]
    def fmt(r): return " / ".join(str(ceil(v)) for v in r["limits"])
    for k,r in rows.items():
        cols = [fmt(views(r,w,h)) for w in (320,390) for h in (SCALES[w],220)]
        lines.append(f'| [{k}](../{k}/film.mp4) | '+" | ".join(cols)+" |")
    lines.extend(["","### The pick clock","",
        "The hero footprint matches the 150 × 170 pt window in the lab. Keep 12 pt below the feet. "
        "The small reference has the feet at (231, 622). The large one has a 34 pt bottom safe inset, with feet at (301, 732). "
        "The city touches down at 700 ms. One of the three reactions hits at 1000 ms. "
        "Use castHit for the submitted frame. The controller's play command restarts a gesture. "
        "The pickClock film uses a continuous clock.","",
        "| Clip | Start (ms) | Local impact (ticks) | Scene impact (ms) | End (ms) | 390 at 88 | 390 at 112 |",
        "|---|---:|---:|---:|---:|---|---|"])
    record = json.loads((PICK/"review.json").read_text())
    for c in record["impacts"]:
        n = c["cue"]
        ends = [fmt(views(rows[n],390,h,True)) for h in (88,112)] if n in TOYS else ["—","—"]
        lines.append(f'| {n} | {c["startTick"]*5//3} | {c["localTick"]} | {c["contactTick"]*5//3} | '
                     f'{c["endTick"]*5//3} | '+" | ".join(ends)+" |")
    lines.extend(["","With the Play table lab’s 70 ms hold at 700 ms, the scene still hits at 1000 ms. "
        "Native motion advances through the hold, so all three reactions now aim for 1070 ms of elapsed time. "
        "The good reaction starts during the hold. The great one begins before it.","",
        "| Clip | Elapsed start (ms) | Elapsed impact (ms) | Elapsed end (ms) |",
        "|---|---:|---:|---:|"])
    for c in record["with70msHold"]:
        lines.append(f'| {c["cue"]} | {c["startTick"]*5//3} | {c["contactTick"]*5//3} | {c["endTick"]*5//3} |')
    lines.extend(["","[Exact timing data](../pickClock/review.json) · [Contact poses](../pickClock/contact-sheet.png)","",
        "The JSON describes "+str(len(raw))+" performances. Each view lists foot, anchorHeight, viewport, samples, "
        "limits, peak ticks, the contact extent and the quiet extent. A negative contact or quiet value means the whole "
        "silhouette stays on the other side of the foot. A zero contact vector on a silent take means no impact.",""])
    (DEST/"index.md").write_text("\n".join(lines))


def main():
    raw,rows = read()
    pick_clock(rows)
    guide(raw,rows)
    results = [check(rows[name],views(rows[name],w,h)) for name in GESTURES
               for w in SCALES for h in (220,SCALES[w])]
    for name in TOYS:
        for w in SCALES:
            for h in (88,112):
                results.append(check(rows[name],views(rows[name],w,h,True)))
    delta = max(abs(d) for r in results for d in r["errorPt"])
    assert delta<2, delta
    movie = takes(rows)
    (DEST/"review.json").write_text(json.dumps(dict(metal=results,largestDifferencePt=delta,
        performances=len(raw),projections=sum(v["samples"] for r in raw for v in r["views"]),
        film=movie),indent=2)+"\n")
    print(len(results),"Metal comparisons. Max difference",delta,movie,flush=True)


if __name__=="__main__":
    main()
