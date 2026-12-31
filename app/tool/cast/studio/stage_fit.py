"""Native anchor sweep at the two live stands and the end slots of the draft."""
import json
from math import floor
from PIL import Image, ImageDraw
from framing import extent
from review import (BG, FPS, LINE, MEDIA, MINT, MUTED, OUT, PAPER, SHOTS,
                    TABLE, WORK, catalog, encode, header, render, text)

DEST = MEDIA/"stage-fit"
WIDTHS = (320,390,440)
ALERT = "#FF9683"
DARK = "#071322"
LARGE = Image.Resampling.LANCZOS


def poses(key, model, view, times, resolution=1000, card=True):
    config = dict(VIEW_W=view["width"],VIEW_H=view["height"],VIEW_CARD=int(card),
                  ANCHOR_H=view["anchorHeight"],ANCHOR_X=view["foot"][0],
                  ANCHOR_Y=view["foot"][1],STUDY=0,TEST_BOUNDS=1)
    if key=="drop":
        config["PROP_TAKE"] = OUT/"motion-puffBurst.cue"
    return render(model,SHOTS[key],times,resolution,catalog()[key],alpha=True,
                  extra=config,runner=WORK/"screen")


def film_crop(pic, view, top, height):
    factor = pic.width/1000
    x = round((500-view["foot"][0])*factor)
    y = round((500-view["foot"][1]+top)*factor)
    return pic.crop((x,y,x+round(view["width"]*factor),y+round(height*factor)))


def stand(rows, cue, w, option, stem="mascot"):
    group = rows[cue,stem]["views"]
    return [v for v in group if v["width"]==w][option]


def read():
    data = json.loads((DEST/"points.json").read_text())
    assert len(data)==len(TABLE)*4+21
    return {(r["cue"],r["model"]):r for r in data}


def sheet(rows):
    board = Image.new("RGB",(1584,1580),BG)
    d = header(board,"Great pick","DRAFT","Widest reach   /   825 ms into the take")
    text(d,(438,215),"Earlier stands",37,PAPER,True,"mm")
    text(d,(1176,215),"Current fit",37,MINT,True,"mm")
    checks = []
    for i,w in enumerate(WIDTHS):
        for option,x in enumerate((438,1176)):
            y = 261+423*i
            a = stand(rows,"pickGreat",w,option)
            b = stand(rows,"drop",w,option,"cityBuffalo")
            tick = a["peaks"][0]
            assert tick==495
            ground = round(a["foot"][1])-227
            pic, = poses("pickGreat","mascot",a,[tick/600],2000)
            obj, = poses("drop","cityBuffalo",b,[.6],2000)
            margin = a["foot"][0]-extent(pic)[0]
            theory = a["foot"][0]-a["limits"][0]
            assert abs(margin-theory)<.65
            checks.append(dict(width=w,option=option,anchor=a["anchorHeight"],
                               leftMetal=round(margin,2),leftSkin=round(theory,2),tick=tick))
            panel = Image.new("RGB",(w*2,504),DARK)
            for v,im in [(a,pic),(b,obj)]:
                layer = film_crop(im,v,ground,252)
                panel.paste(layer,(0,0),layer)
            width = round(1.34*w)
            board.paste(panel.resize((width,338),LARGE),(x-width//2,y))
            col = ALERT if margin < 6 else MINT
            d.line((x-width//2,y,x-width//2,y+337),col,3)
            label = f"{abs(margin):.1f} pt cut" if margin < 0 else f"{margin:.1f} pt clear"
            text(d,(x,y+375),f"{w} pt    /    {a['anchorHeight']} + {b['anchorHeight']}    /    "+label,31,col,True,"mm")
        d.line((52,y+408,1532,y+408),LINE,2)
    text(d,(792,1553),"Buffalo at rest   •   Independent Metal render   •   Same animation and clock",25,MUTED,False,"mm")
    board.save(DEST/"contact-sheet.png")
    return checks


def measure(rows):
    # Conservative independent maxima. The actors need not hit their
    # extremes at the same time, so a negative gap is only a warning.
    reports = []
    for w in WIDTHS:
        for opt in (0,1):
            boxes = {}
            for name in ("pickSmall","pickGood","pickGreat","drop","sitOut","backIn","lineUp"):
                views = [stand(rows,name,w,opt,stem) for (key,stem) in rows if key==name]
                if name == "lineUp":
                    ends = [stand(rows,name,w,opt*2+e,stem) for (key,stem) in rows if key==name
                            for e in (0,1)]
                    guard = min(min(v["foot"][0]-v["limits"][0],
                                    w-v["foot"][0]-v["limits"][2]) for v in ends)
                    pitch = min(42,(w-16)/8) if opt else 42
                    boxes[name] = dict(pitch=pitch,height=ends[0]["anchorHeight"],
                                       required=pitch*8,edge=round(guard,2))
                else:
                    x,y = views[0]["foot"]
                    a,b,c,d = (max(col) for col in zip(*(v["limits"] for v in views)))
                    boxes[name] = dict(height=views[0]["anchorHeight"],foot=[round(x,2),round(y,2)],
                                       left=round(x-a,2),top=round(y-b,2),right=round(x+c,2),bottom=round(y+d,2))
            gaps = {n:round(boxes["backIn" if n=="sitOut" else "drop"]["left"]-boxes[n]["right"],2)
                    for n in ("pickSmall","pickGood","pickGreat","sitOut")}
            if opt:
                assert min(gaps.values())>=11 and boxes["lineUp"]["required"]<=w-16
                assert boxes["lineUp"]["edge"]>=7
                assert min(min(row["left"],w-row["right"]) for name,row in boxes.items() if name!="lineUp")>=11
            reports.append(dict(width=w,compact=bool(opt),bounds=boxes,gaps=gaps))
    return reports


def layers(rows, cue, stem, w, opt, ticks, top):
    v = stand(rows,cue,w,opt,stem)
    last = catalog()[cue]["duration"]
    stops = sorted({min(t,last) for t in ticks if t>=0})
    strips = {}
    for tick,im in zip(stops,poses(cue,stem,v,[t/600 for t in stops],1500),strict=True):
        pic = film_crop(im,v,top,410)
        x,y,r,b = pic.getchannel("A").getbbox()
        strips[tick] = (pic.crop((x,y,r,b)),(x,y))
    return [strips.get(min(t,last)) for t in ticks]


def movie(rows, reports):
    size = (1170,940)
    labels = ("Earlier stands","Current fit")
    def frames():
        for w in WIDTHS:
            top = round(stand(rows,"pickGreat",w,0)["foot"][1])-351
            for pick in (True,False):
                what = "Great pick" if pick else "Swap"
                left,hero = ("pickGreat","mascot") if pick else ("sitOut","cityMinneapolis")
                right,toy = ("drop","cityBuffalo") if pick else ("backIn","cityDenver")
                # Last display time before the stage closes. Then hold the
                # widest reach or the exchange contact with a distinct label.
                stop = 840 if pick else 312
                start = 48 if pick else 0
                peak = start+495 if pick else catalog()[left]["impacts"][0]
                ticks = [*range(0,stop,10),peak]
                plates = []
                for opt in (0,1):
                    one = layers(rows,left,hero,w,opt,[t-start for t in ticks],top)
                    two = layers(rows,right,toy,w,opt,ticks,top)
                    stats = next(r for r in reports if r["width"]==w and r["compact"]==bool(opt))
                    plates.append((one,two,stats["bounds"]))
                template = Image.new("RGB",size,BG)
                draw = header(template,what,"DRAFT",f"{w} pt    /    Card anchor")
                side = round(w*1.23)
                for opt,x in enumerate((298,872)):
                    text(draw,(x,214),labels[opt],35,PAPER if not opt else MINT,True,"mm")
                    limits = plates[opt][2]
                    text(draw,(x,795),f'{limits[left]["height"]} pt    +    {limits[right]["height"]} pt',30,MUTED,False,"mm")
                for k,tick in enumerate(ticks):
                    hold = k==len(ticks)-1
                    board = template.copy()
                    draw = ImageDraw.Draw(board)
                    for i,(one,two,_) in enumerate(plates):
                        box = Image.new("RGB",(round(w*1.5),615),DARK)
                        for layer in (one[k],two[k]):
                            if layer:
                                img,xy = layer
                                box.paste(img,xy,img)
                        x = (298,872)[i]-side//2
                        board.paste(box.resize((side,504),LARGE),(x,253))
                        draw.line((x,253,x,756),MINT if i else ALERT,3)
                    draw.line((54,839,1116,839),LINE,3)
                    elapsed = round(1000*tick/600)
                    caption = "Freeze on the widest reach" if pick else "Freeze on the exchange"
                    text(draw,(585,888),f"{caption if hold else 'Live speed'}    /    {elapsed} ms",33,
                         MINT if hold else PAPER,True,"mm")
                    for _ in range(42 if hold else 1):
                        yield board
                print(w,what,"frames",len(ticks)-1+42,flush=True)
    return encode(DEST/"film.mp4",frames(),size)


def main():
    rows = read()
    checks = sheet(rows)
    reports = measure(rows)
    film = movie(rows,reports)
    report = dict(source="d2919ad",current="7cedf90",film=film,studies=len(rows),cameraCount=sum(len(r["views"]) for r in rows.values()),
                  checks=checks,views=reports)
    (DEST/"review.json").write_text(json.dumps(report,indent=2)+"\n")
    lines = ["# The draft at three widths","",
             "[Compare both stands](film.mp4) · [Widest reach](contact-sheet.png) · [Bounds](review.json)","",
             "Each left panel uses the actual d2919ad anchors. The right panel matches the 7cedf90 layout. "
             "The camera, takes, hit times and screen sizes match within each pair. At the widest reach the "
             "confetti, part of the mascot rig, extends farther than its body. Both cuts use Mac Metal.","",
             "| Width | Placement | Left edge at reach | Small gap | Good gap | Great gap | Swap gap | Eight slots |",
             "|---|---|---|---|---|---|---|---|"]
    for check,row in zip(checks,reports,strict=True):
        layout = "7cedf90" if row["compact"] else "d2919ad"
        gap = " | ".join(f"{n:.1f}" for n in row["gaps"].values())
        lines.append(f'| {row["width"]} | {layout} | {check["leftMetal"]:.1f} | {gap} | {row["bounds"]["lineUp"]["required"]:g} |')
    lines += ["","Widths and gaps in points. Each gap compares the outermost vertices of two independent "
              "sweeps at 120 Hz plus the marked hits and still. Negative gaps warn of possible crowding. "
              "Actors can reach their extremes at different times or heights. The edge column uses actual Metal pixels.","",
              "For width w, 7cedf90 sets left x to .31 and right x to .76. Use the smaller of the current size and "
              "floor(.32w) for the mascot, floor(.38w) for sitOut and floor(.26w) for the right toy. "
              "Keep the same y. Use min(42,(w−16)/8) for row pitch and four points less for height. "
              "The line study places end slots at y .71, close to the captured sheet on the Max. "
              "Check actual layout and safe insets on the phone.",""]
    (DEST/"index.md").write_text("\n".join(lines))


if __name__=="__main__":
    main()
