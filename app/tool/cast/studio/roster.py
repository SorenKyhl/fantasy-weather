"""Film every city using identical cue files. Run after the studio bake.

One movie per toy, plus individual takes, alpha plates and frame-accurate
contact sheets. Each left panel uses the existing procedural city idle.
"""
from __future__ import annotations

import argparse
import json
import subprocess as sp
import sys
import traceback
from dataclasses import replace
from PIL import Image, ImageDraw
from review import (BG, FPS, LINE, MEDIA, MINT, MUTED, OUT, PAPER, SHOTS, point_sizes,
                    TABLE, bounds, catalog, encode, header, render, text)

ROOT = MEDIA/"cities"
WIDTH, HEIGHT = 960, 748
ACTIONS = ("drop", "pickPop", "scored", "lineUp", "sitOut", "backIn", "idleWobble")
LEGENDS = ("Land", "Pick", "Score", "Wave", "Bench", "Ready", "Idle")
POWDER = {"PROP_TAKE": OUT/"motion-puffBurst.cue"}
RESIZE = Image.Resampling.LANCZOS


def camera(key, zoom=1):
    scale = .159 if key == "drop" else .293
    return replace(SHOTS[key],scale=scale*zoom,foot=.892)


def transparent(folder, name, frame):
    l,t,r,b = bounds(frame,(folder,name))
    span = round(max(r-l,b-t)/.91)
    x,y = (l+r-span)//2,(t+b-span)//2
    art = frame.crop((x,y,x+span,y+span))
    for pt in point_sizes("city",name):
        for density in (1,2,3):
            small = art.resize((pt*density,)*2,RESIZE)
            assert small.getchannel("A").getextrema() == (0,255)
            small.save(folder/f"{pt}pt@{density}x.png")
    return art


def plates(city, model, path, cue, shot, extra):
    total = cue["seconds"]
    mark = cue["hit"] if cue["impacts"] else .5*total
    times = list(shot.beats) if shot.beats else [i*total/7 for i in range(8)]
    times[min(range(1,7),key=lambda i:abs(times[i]-mark))] = mark
    times.sort()
    frames = list(render(model,shot,times,896,cue,alpha=True,extra=extra,summary=path/"mesh.json"))
    quiet, later = render(model,shot,[0,7.3],896,cue,alpha=True,extra={**extra,"STILL":1})
    assert quiet.tobytes() == later.tobytes(), (model,cue["name"],"still")
    quiet.save(path/"reduced.png")
    hero = frames[times.index(mark)]
    hero.save(path/"hit.png")
    pose = quiet if not cue["impacts"] else hero
    pose.save(path/"key.png")
    art = transparent(path,cue["name"],pose)
    sheet = Image.new("RGB",(1360,942),BG)
    draw = header(sheet,city,cue["name"],f"{total:g} s   /   {shot.title}")
    for i,(pic,t) in enumerate(zip(frames,times)):
        bounds(pic,(model,cue["name"],t))
        x,y = 29+(i%4)*330,171+(i//4)*374
        scale = pic.resize((321,321),RESIZE)
        sheet.paste(scale,(x,y),scale)
        hit = bool(cue["impacts"]) and abs(t-mark) < .00001
        label = ("HIT   " if hit else "")+f"{t:.3f} s"
        text(draw,(x+160,y+336),label,26,MINT if hit else MUTED,hit,"mm")
    sheet.save(path/"contact-sheet.png")
    return art,times


def comparison(city, model, path, cue, shot, extra):
    name = cue["name"]
    duration = cue["seconds"]
    # Preserve full-speed cadence, including the first frame and the
    # settled endpoint. The exact 600 Hz hit is also on the sheet.
    times = [i/FPS for i in range(round(duration*FPS)+1)]
    stage = Image.new("RGB",(WIDTH,HEIGHT),BG)
    draw = ImageDraw.Draw(stage)
    text(draw,(36,40),"FANTASY SNOWFALL",23,MINT,True)
    text(draw,(WIDTH-36,40),name,24,MUTED,False,"rm")
    text(draw,(36,95),city,47,PAPER,True)
    text(draw,(WIDTH-36,96),shot.title,27,PAPER,False,"rm")
    draw.line((37,138,WIDTH-37,138),LINE,2)
    draw.line((WIDTH//2,155,WIDTH//2,614),LINE,2)
    text(draw,(240,176),"City idle",28,MUTED,True,"mm")
    text(draw,(720,176),name+("  +  powder" if extra else ""),28,MINT,True,"mm")
    text(draw,(36,702),"60 fps   /   "+f"{duration:g} s",25,MUTED)
    label = f'Hit   {cue["hit"]:g} s' if cue["impacts"] else "Loop"
    text(draw,(WIDTH-36,702),label,25,MINT,True,"rm")
    def frames():
        idle = render(model,shot,times,512)
        new = render(model,shot,times,512,cue,extra=extra)
        key = cue["hit"] if cue["impacts"] else duration*.5
        for k,(a,b) in enumerate(zip(idle,new,strict=True)):
            canvas = stage.copy()
            canvas.paste(a.resize((422,422),RESIZE),(29,194))
            canvas.paste(b.resize((422,422),RESIZE),(509,194))
            draw = ImageDraw.Draw(canvas)
            x = 39+882*times[k]/duration
            draw.rounded_rectangle((39,640,921,646),3,LINE)
            if k: draw.rounded_rectangle((39,640,x,646),3,MINT)
            if cue["impacts"]:
                h = 39+882*key/duration
                draw.line((h,629,h,658),PAPER,3)
            draw.ellipse((x-8,635,x+8,651),MINT)
            if k == round(key*FPS):
                canvas.save(path/"pair.png")
                canvas.resize((390,304),RESIZE).save(path/"phone.png")
            yield canvas
        if not cue["loop"]:
            for _ in range(12):
                yield canvas
    return encode(path/"film.mp4",frames(),(WIDTH,HEIGHT))


def toy(model, takes, zoom=1):
    city,subject,_ = TABLE[model]
    path = ROOT/model
    path.mkdir(exist_ok=True,parents=True)
    sheet = Image.new("RGB",(1360,982),BG)
    draw = header(sheet,city,model,subject)
    captures = []
    for i,key in enumerate(ACTIONS,1):
        cue = takes[key]
        shot = camera(key,zoom)
        directory = path/key
        directory.mkdir(exist_ok=True)
        extra = POWDER if key == "drop" else {}
        art,times = plates(city,model,directory,cue,shot,extra)
        movie = comparison(city,model,directory,cue,shot,extra)
        mesh = json.loads((directory/"mesh.json").read_text())
        meta = dict(**cue,**mesh,bytes=(OUT/cue["file"]).stat().st_size,stops=times,
                    camera=vars(shot),film=movie)
        if extra:
            meta.update(prop="snowPuff",propCue="puffBurst")
            for img in ("key.png","phone.png","pair.png","hit.png","reduced.png"):
                (path/img).write_bytes((directory/img).read_bytes())
            for pt in point_sizes("city",key):
                for density in (1,2,3):
                    file = f"{pt}pt@{density}x.png"
                    (path/file).write_bytes((directory/file).read_bytes())
        captures.append(meta)
        (directory/"review.json").write_text(json.dumps(meta,indent=2,sort_keys=True)+"\n")
        x,y = 33+(i%4)*330,196+(i//4)*397
        icon = art.resize((298,298),RESIZE)
        sheet.paste(icon,(x,y),icon)
        text(draw,(x+149,y+329),LEGENDS[i-1],30,MINT,True,"mm")
    still, = render(model,camera("scored",zoom),[0],896,alpha=True)
    box = bounds(still,model)
    still = still.crop(box)
    still.thumbnail((270,270),RESIZE)
    sheet.paste(still,(182-still.width//2,345-still.height//2),still)
    text(draw,(182,525),"City idle",30,MUTED,True,"mm")
    sheet.save(path/"contact-sheet.png")
    playlist = "".join("file "+key+"/film.mp4\n" for key in ACTIONS)
    sp.run(["ffmpeg","-y","-nostdin","-v","error","-protocol_whitelist","file,pipe","-f","concat",
            "-safe","0","-i","pipe:0","-c","copy","-movflags","+faststart","film.mp4"],
            cwd=path,check=True,input=playlist.replace("file ","file file:").encode())
    movie = path/"film.mp4"
    sp.run(["ffmpeg","-v","error","-xerror","-threads","3","-i",movie,"-f","null","-"],check=True)
    count = int(sp.check_output(["ffprobe","-v","error","-select_streams","v:0","-show_entries","stream=nb_frames",
                                  "-of","csv=p=0",movie]))
    assert count == sum(int(m["film"]["nb_frames"]) for m in captures)
    meta = dict(model=model,city=city,subject=subject,triangles=mesh["triangles"],additionalModelBytes=0,
                sharedCues=list(ACTIONS),sharedBytes=sum(m["bytes"] for m in captures),
                propBytes=(OUT/"snowPuff.cast").stat().st_size,propCueBytes=(OUT/"motion-puffBurst.cue").stat().st_size,
                frames=count)
    (path/"review.json").write_text(json.dumps(meta,indent=2,sort_keys=True)+"\n")
    print(model,mesh["triangles"],"triangles",count,"frames",flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("models",nargs="*")
    parser.add_argument("--zoom",type=float,default=1)
    parser.add_argument("--resume",action="store_true")
    args = parser.parse_args()
    takes = catalog()
    assert {f.stem for f in OUT.glob("city*.cast")} == set(TABLE)
    failures = []
    for model in args.models or TABLE:
        if args.resume and (ROOT/model/"review.json").exists():
            continue
        try:
            toy(model,takes,args.zoom)
        except Exception:
            traceback.print_exc()
            failures.append(model)
    print("City failures",failures,flush=True)
    if failures: sys.exit(1)


if __name__ == "__main__":
    main()
