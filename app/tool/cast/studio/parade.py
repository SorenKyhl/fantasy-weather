"""Portrait review of one rig on 72 different silhouettes.

Read the seven right hand panels of each toy's actual comparison. Leave
motion at 1x. A constant optical scale keeps the foot in the same place
when the wide fall camera cuts back to the close camera.
"""
import json
import tempfile

import numpy as np
from PIL import Image, ImageDraw
from review import BG, FPS, MINT, PAPER, SHOTS, TABLE, WORK, encode, header, text
from roster import ACTIONS, ROOT
from tour import CITY, frames

W, H = 144, 228
SIZE = (1170, 162 + 9*H + 90)
NAMES = sorted(TABLE, key=lambda k: TABLE[k][0])
RESIZE = Image.Resampling.LANCZOS


def strip(model, store, counts):
    folder = ROOT/model
    total = json.loads((folder/"review.json").read_text())["frames"]
    assert total == sum(counts.values())
    shots = frames(folder/"film.mp4",total,(246,246),CITY)
    start = 0
    for key,n in counts.items():
        meta = json.loads((folder/key/"review.json").read_text())
        assert int(meta["film"]["nb_frames"]) == n
        lens = meta["camera"]
        size = round(246*.159/lens["scale"])
        assert size in (246,133) and lens["foot"]==.892, (model,key,lens)
        for k in range(n):
            source = next(shots)
            if size==246:
                image = source.crop((51,0,195,H))
            else:
                image = Image.new("RGB",(W,H),source.getpixel((1,1)))
                image.paste(source.resize((size,size),RESIZE),((W-size)//2,round(.892*(246-size))))
            store[start+k] = np.asarray(image)
        start += n
    assert next(shots,None) is None


def delay(action, index):
    # Whole frames for this montage. See stagger.py for the exact 36-tick phase test.
    row,col = divmod(index,8)
    if action=="lineUp": return round(.06*col*FPS)
    if action=="drop": return 4*row+2*col
    if action=="idleWobble": return 0
    return 2*(row+col if action!="backIn" else 15-row-col)


def program(plates, counts, cuts):
    offset = t = 0
    for k,(action,n) in enumerate(counts.items(),1):
        delays = [delay(action,i) for i in range(72)]
        length = n+max(delays)
        cuts.append(dict(name=action,start=t,end=t+length,delayFrames=delays))
        slate = Image.new("RGB",SIZE,BG)
        draw = header(slate,"72 city toys",action,SHOTS[action].title)
        text(draw,(48,SIZE[1]-45),f"{k} / 7     •     One shared rig",31,PAPER,True)
        text(draw,(1122,SIZE[1]-45),"28 pt   /   60 fps",30,MINT,True,"rm")
        for frame in range(length):
            out = slate.copy()
            for i,lag in enumerate(delays):
                f = max(0,min(n-1,frame-lag))
                tile = Image.fromarray(plates[i,offset+f])
                out.paste(tile,(9+i%8*W,162+i//8*H))
            if frame == length-1 and action=="scored":
                out.save(ROOT/"all.png")
                out.resize((390,SIZE[1]//3),RESIZE).save(ROOT/"all-phone.png")
            yield out
        offset += n
        t += length


def main():
    assert len(NAMES)==72
    base = ROOT/NAMES[0]
    counts = {k:int(json.loads((base/k/"review.json").read_text())["film"]["nb_frames"]) for k in ACTIONS}
    cuts = []
    # Sequential per-movie decode, one scratch file. No 72-way ffmpeg process tree.
    with tempfile.TemporaryFile(dir=WORK) as scratch:
        plates = np.memmap(scratch,dtype=np.uint8,mode="w+",shape=(72,sum(counts.values()),H,W,3))
        for i,model in enumerate(NAMES):
            strip(model,plates[i],counts)
            if i%8==7: print(i+1,model,flush=True)
        result = encode(ROOT/"all.mp4",program(plates,counts,cuts),SIZE)
        del plates
    assert int(result["nb_frames"]) == cuts[-1]["end"]
    (ROOT/"all.json").write_text(json.dumps(dict(film=result,cities=NAMES,chapters=cuts),indent=2)+"\n")
    print(result,flush=True)


if __name__=="__main__":
    main()
