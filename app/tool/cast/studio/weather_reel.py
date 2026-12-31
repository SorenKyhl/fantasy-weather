"""Compare both primary rigs and inspect every city at its weather contact."""
from concurrent.futures import ThreadPoolExecutor
import json

from PIL import Image, ImageDraw
from catalogue import WEATHER_PAIRS
from inventory import weather_costs
from review import (BG, MINT, MUTED, PAPER, LINE, FPS, MEDIA, SHOTS, TABLE,
                    bounds, catalog, encode, fonts, render, text)

DEST = MEDIA/"weather"
SIZE = 1170,1512
RESIZE = Image.Resampling.LANCZOS
SCENES = (
    ("Snow","cityBuffalo","Catch the cap. Shake it loose."),
    ("Rain","citySeattle","Duck under the shower. Shake dry."),
    ("Heat","cityPhoenix","A slow wilt. One last flick of the fan."),
    ("Cold","cityCheyenne","Huddle tight. Break the ice."),
)


def roster(kind,book):
    key = "big"+kind+"City"
    take,shot = book[key],SHOTS[key]
    plate = Image.new("RGB",(1960,2740),BG)
    draw = ImageDraw.Draw(plate)
    text(draw,(48,58),"FANTASY SNOWFALL    /    WEATHER REWARDS",32,MINT,True)
    text(draw,(46,147),shot.title+"    /    72 toys",72,PAPER,True)
    text(draw,(1912,154),f'{take["hit"]:.3f} s',40,MINT,True,"rm")
    def picture(model):
        img, = render(model,shot,[take["hit"]],430,take,alpha=True)
        box = bounds(img,model)
        return img.resize((218,218),RESIZE),box
    log = {}
    with ThreadPoolExecutor(max_workers=2) as workers:
        for i,(model,(image,box)) in enumerate(zip(TABLE,workers.map(picture,TABLE),strict=True)):
            x,y = 24+239*(i%8),226+277*(i//8)
            draw.line((x+12,y,x+217,y),LINE,2)
            plate.paste(image,(x+6,y+5),image)
            label = TABLE[model][0]
            size = 26
            while fonts(size,True).getlength(label)>220: size -= 1
            text(draw,(x+114,y+245),label,size,PAPER,True,"mm")
            log[model] = box
    plate.save(DEST/(kind+"-toys.png"),optimize=True)
    return log


def backdrop(page,kind,model,caption,hero,toy):
    plate = Image.new("RGB",SIZE,BG)
    draw = ImageDraw.Draw(plate)
    take = SHOTS[hero["name"]]
    text(draw,(58,63),"FANTASY SNOWFALL    /    WEATHER REWARDS",30,MINT,True)
    text(draw,(1112,63),f"{page:02}    /    04",32,MUTED,anchor="rm")
    text(draw,(55,166),take.title,92,PAPER,True)
    text(draw,(58,251),caption,40,MUTED)
    draw.line((58,314,1112,314),LINE,3)
    text(draw,(302,376),TABLE[model][0],40,PAPER,True,"mm")
    text(draw,(868,376),"Mascot",40,PAPER,True,"mm")
    draw.line((585,438,585,975),LINE,2)
    draw.line((58,1045,1112,1045),LINE,3)
    text(draw,(58,1131),"Reduce Motion",42,MINT,True)
    text(draw,(58,1201),"Hold both actors",36,PAPER)
    text(draw,(58,1254),"on a quiet frame.",36,PAPER)
    text(draw,(58,1323),f'Tick {hero["still"]}   /   600 Hz',29,MUTED)
    for x,who,c in [(555,model,toy),(904,"mascot",hero)]:
        pic, = render(who,SHOTS[c["name"]],[0],690,c,alpha=True,extra={"STILL":1})
        bounds(pic,c["name"])
        img = pic.resize((344,344),RESIZE)
        plate.paste(img,(x-172,1052),img)
    return plate


def sequence(page,kind,model,caption,book,record):
    toy,hero = [book["big"+kind+who] for who in ("City","Hero")]
    assert toy["impacts"]==hero["impacts"] and toy["duration"]==hero["duration"]
    hit, = hero["impacts"]
    ticks = list(range(0,hero["duration"]+1,10))
    # Show the exact impact in the overview even on a half-frame tick.
    # The uncut individual comparisons always run in real time first.
    times = [t for t in ticks if t<hit]+[hit]*24+[t for t in ticks if t>hit]
    start = times.index(hit)
    scene = backdrop(page,kind,model,caption,hero,toy)
    feeds = [render(who,SHOTS[c["name"]],[t/600 for t in times],668,c,alpha=True)
             for who,c in [(model,toy),("mascot",hero)]]
    for i,(tick,a,b) in enumerate(zip(times,*feeds,strict=True)):
        frame = scene.copy()
        d = ImageDraw.Draw(frame)
        for x,image in [(302,a),(868,b)]:
            bounds(image,(kind,i))
            pic = image.resize((552,552),RESIZE)
            frame.paste(pic,(x-276,412),pic)
        if tick==hit:
            d.rounded_rectangle((378,940,792,1015),38,fill=MINT)
        word = "IMPACT" if tick==hit else "ELAPSED"
        text(d,(585,978),f"{word}    {tick/600:.3f} s",36,BG if tick==hit else MINT,True,"mm")
        d.line((56,1448,1114,1448),LINE,7)
        d.line((56,1448,56+round(1058*tick/toy["duration"]),1448),MINT,7)
        if i==start:
            frame.save(DEST/(kind+".png"),optimize=True)
        yield frame
    record.append(dict(kind=kind,model=model,first=sum(r["frames"] for r in record),
                       frames=len(times),stop=start,ticks=times,hit=hit))


def main():
    DEST.mkdir(parents=True,exist_ok=True)
    book,record = catalog(),[]
    tests = {}
    for kind,_,_ in SCENES:
        tests[kind] = roster(kind,book)
        print(kind,len(tests[kind]),"contact portraits",flush=True)
    def play():
        for page,(kind,model,caption) in enumerate(SCENES):
            yield from sequence(page+1,kind,model,caption,book,record)
    movie = encode(DEST/"film.mp4",play(),size=SIZE)
    board = Image.new("RGB",(2*SIZE[0],2*SIZE[1]),BG)
    for i,(kind,_,_) in enumerate(SCENES):
        with Image.open(DEST/(kind+".png")) as frame:
            board.paste(frame,((i%2)*SIZE[0],(i//2)*SIZE[1]))
    board.save(DEST/"contact-sheet.png",optimize=True)
    prices = weather_costs()
    (DEST/"review.json").write_text(json.dumps(dict(film=movie,weather=record,costs=prices,
                                                       toys=tests),indent=2)+"\n")
    lines = ["# Weather rewards","","[Film](film.mp4) · [All four pairs](contact-sheet.png) · [Ticks and bounds](review.json)","",
             "The overview pauses at contact for 24 frames. The individual films run at full speed, then half speed at 24°. "
             "Each primary has a single contact. The quiet picture holds the same two actors. The toy takes fit all 72 cities.","",
             "| Primary | Prop | Companion | Seconds | Hit tick | Still tick |",
             "|---|---|---|---:|---:|---:|"]
    for name,(stem,mate) in WEATHER_PAIRS.items():
        r = book[name]
        lines.append(f'| [{name}](../{name}/film.mp4) | [{stem}](../{stem}/film.mp4) | [{mate}](../{mate}/film.mp4) | '
                     f'{r["seconds"]} | {r["impacts"][0]} | {r["still"]} |')
    lines += ["","The added size covers each model and still once, four cue files and five catalog entries per weather type.","",
              "| Prop | CST1 | WebP | Cues | Catalog | Total bytes | Added triangles | All 72 at impact |",
              "|---|---:|---:|---:|---:|---:|---:|---|"]
    for (kind,_,_), (stem,cost) in zip(SCENES,prices.items(),strict=True):
        count = json.loads((MEDIA/stem/"review.json").read_text())["triangles"]
        lines.append(f'| {stem} | {cost["skins"]:,} | {cost["stills"]:,} | {cost["cues"]:,} | {cost["index"]:,} | '
                     f'{cost["total"]:,} | {count:,} | [Sheet]({kind}-toys.png) |')
    (DEST/"index.md").write_text("\n".join(lines)+"\n")
    print(movie,sum(v["total"] for v in prices.values()),"bytes")


if __name__=="__main__":
    main()
