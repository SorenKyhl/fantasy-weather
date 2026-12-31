"""Prove the 60 ms stagger with eight independent reads of one shared cue."""
import json
from PIL import Image, ImageDraw
from review import BG, FPS, LINE, MEDIA, MINT, MUTED, OUT, PAPER, TABLE, catalog, encode, header, render, text
from roster import camera

ACTORS = ("cityBuffalo","citySeattle","cityCheyenne","cityChicago","cityAtlanta",
          "cityPittsburgh","cityPhoenix","cityNewYork")
STEP = 36  # 36 / 600 = 60 ms. The cadence is not an integral number of frames.
SIZE = (1552,888)


def main():
    directory = MEDIA/"lineUp"
    directory.mkdir(exist_ok=True,parents=True)
    cue = catalog()["lineUp"]
    offsets = [STEP*n for n in range(8)]
    end = offsets[-1]+cue["duration"]
    ticks = [cue["impacts"][0]+s for s in offsets]
    assert ticks == [84,120,156,192,228,264,300,336]
    def frames():
        for slow in (1,3):
            times = [i/(FPS*slow) for i in range(round(FPS*slow*end/600)+1)]
            shots = []
            for i,actor in enumerate(ACTORS):
                shot = camera("lineUp")
                local = [max(0,t-offsets[i]/600) for t in times]
                for c in (None,cue):
                    # Keep only the final plate resolution in memory.
                    images = render(actor,shot,local,384,c,extra={"TEST_BOUNDS":1})
                    shots.append([im.resize((188,188),Image.Resampling.LANCZOS) for im in images])
            canvas = Image.new("RGB",SIZE,BG)
            draw = header(canvas,"All eight cities","lineUp","60 ms apart   /   "+("1×" if slow==1 else "⅓×"))
            text(draw,(45,212),"City idle",31,MUTED,True)
            draw.line((45,453,1507,453),LINE,2)
            text(draw,(45,496),"One hop each",31,MINT,True)
            for i,actor in enumerate(ACTORS):
                x = 118+188*i
                text(draw,(x,750),TABLE[actor][0],23,PAPER,True,"mm")
                text(draw,(x,789),f"+{offsets[i]*1000//600} ms",22,MUTED,False,"mm")
            for k,t in enumerate(times):
                frame = canvas.copy()
                draw = ImageDraw.Draw(frame)
                for i in range(8):
                    x = 24+188*i
                    frame.paste(shots[2*i][k],(x,234))
                    frame.paste(shots[2*i+1][k],(x,524))
                    draw.line((x+44,716,x+144,716),MINT if abs(t*600-ticks[i])<18 else LINE,5)
                if slow==3 and k == round(ticks[3]*FPS*slow/600):
                    frame.save(directory/"eight.png")
                    frame.resize((390,223),Image.Resampling.LANCZOS).save(directory/"eight-phone.png")
                yield frame
            for _ in range(24): yield frame
    movie = encode(directory/"eight.mp4",frames(),SIZE)
    meta = dict(slots=ACTORS,startTicks=offsets,hitTicks=ticks,ticksPerSecond=600,
                cueBytes=(OUT/cue["file"]).stat().st_size,film=movie)
    (directory/"eight.json").write_text(json.dumps(meta,indent=2)+"\n")
    print(meta)


if __name__ == "__main__":
    main()
