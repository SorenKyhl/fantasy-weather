"""Check the quiet front pose of every collectible and fit a sample code."""
import json
from PIL import Image, ImageDraw
import numpy as np
from review import (BG, LINE, MEDIA, MINT, MUTED, OUT, PAPER, SHOTS, Shot, catalog,
                    fonts, header, render, text)
from catalogue import PRIZES, camera

# x, y, width, height in the whole, untrimmed, square front-facing plate.
WINDOW = (.16,.42,.48,.16)
RESIZE = Image.Resampling.LANCZOS


def prizes():
    takes = [cue for cue in catalog().values() if cue["rig"] in PRIZES]
    assert sorted(cue["rig"] for cue in takes) == sorted(PRIZES)
    for c in takes:
        name = c["rig"]
        assert c["still"] == c["duration"] and len(c["impacts"]) == 1 and not c["loop"]
        shot = Shot("Front","idle",**camera(name))
        common = {"TEST_BOUNDS":1,"STUDY":0}
        original, = render(name,shot,[0],1240,alpha=True,extra={**common,"SPIN":1})
        end, = render(name,shot,[c["seconds"]],1240,c,alpha=True,extra=common)
        still, = render(name,shot,[0],1240,c,alpha=True,extra={**common,"STILL":1})
        assert end.tobytes() == still.tobytes(), (name,"quiet and end pose differ")
        difference = np.abs(np.asarray(end,dtype=np.int16)-np.asarray(original,dtype=np.int16))
        print(name,"different RGBA samples at rest",np.count_nonzero(difference),flush=True)
        assert np.count_nonzero(difference)==0, (name,"visible seam against neutral front")
        assert original.tobytes() == Image.open(MEDIA/name/"key.png").tobytes(), name


def fit(art):
    x,y,w,h = WINDOW
    side = art.width
    box = tuple(round(a*side) for a in (x,y,x+w,y+h))
    rgb = np.asarray(art.crop(box))
    assert rgb[:,:,3].min() == 255 and np.max(rgb[:,:,:3]) < 128, (box,rgb.max(axis=(0,1)))
    return box


def plate():
    path = MEDIA/"inviteTicket"
    bare = Image.open(path/"key.png").convert("RGBA")
    webp = Image.open(OUT/"inviteTicket.webp").convert("RGBA")
    for plate in (bare,webp): fit(plate)
    guide = Image.new("RGB",(1170,784),BG)
    draw = header(guide,"Invite ticket","inviteTicket","Six characters")
    draw.line((585,182,585,695),LINE,2)
    text(draw,(292,225),"Shipped",33,MUTED,True,"mm")
    text(draw,(877,225),"Sample overlay",33,MINT,True,"mm")
    for i,art in enumerate((bare,webp)):
        art = art.resize((546,546),RESIZE)
        x0,y0,x1,y1 = fit(art)
        if i:
            # Deliberately stress the available width and avoid a live code.
            for size in range(70,5,-1):
                face = fonts(size,True)
                a,b,c,d = face.getbbox("WWWWWW")
                if c-a < x1-x0 and d-b < y1-y0:
                    break
            word = "SAMPLE"
            a,b,c,d = face.getbbox(word)
            ImageDraw.Draw(art).text(((x0+x1-a-c)/2,(y0+y1-b-d)/2),word,font=face,fill=PAPER)
        guide.paste(art,(19+585*i,184),art)
    text(draw,(48,731),"Text stays separate. Draw once the ticket settles.",31,MUTED)
    guide.save(path/"code-fit.png")
    guide.resize((390,261),RESIZE).save(path/"code-phone.png")
    result = dict(normalizedXYWH=WINDOW,characters=6,maximumTestedWidth="WWWWWW",
                  testFont="Nunito Black",emPerSide=size/546,afterSeconds=.9,camera=camera("inviteTicket"))
    (path/"code-guide.json").write_text(json.dumps(result,indent=2)+"\n")
    print(result)


if __name__ == "__main__":
    prizes()
    plate()
