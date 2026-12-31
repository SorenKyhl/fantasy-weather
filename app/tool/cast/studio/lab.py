"""Optional visual cue sheet beside feel's marked simulator recordings.

Use the original local B-*.mp4 files from the c10664c review, or the four
rewards from 12150a9 with --rewards. The left
panel only resamples their picture timestamps. The right panel reads the
packed cast with its own clock. Neither source contains the other panel.
"""
import argparse
from bisect import bisect_left
import hashlib
import json
from pathlib import Path
import subprocess as sp

from PIL import Image, ImageDraw
from review import BG, FPS, LINE, MEDIA, MINT, MUTED, PAPER, SHOTS, catalog, encode, header, render, text

DEST = MEDIA/"lab"
SIZE = (1170,1512)
CAPTURE = (525,1140)
# Scene milliseconds before hitstop. For untagged placements, an asterisk
# marks a proposal. On #9 the regular 60 ms wave is a study of all slots.
TOWNS = ["Buffalo","Seattle","Portland","SaltLakeCity","Atlanta","Boston","Minneapolis","Denver"]
SCENES = [
    ("launch","First launch",2700,[(850,70)],[("enter",850)]),
    ("signIn","Signed in",2300,[(900,50)],[("thumbsUp",900)]),
    ("character","Choose a character",2500,[(620,50),(1620,50)],
        [("pickedPenguin",620),("pickedSun",1620)]),
    ("league","League created",2700,[(560,90)],[("stamp",560)]),
    ("friend","A friend joins",3400,[(2540,60)],
        [("arrivePenguin",600),("arriveBear",1500),("arriveSun",2400)]),
    ("turn","Your turn",2500,[(720,60)],[("yourTurn",720)]),
    ("pick","City pick",2000,[(700,70)],[("drop",700,"citySaltLakeCity"),("pickGreat",1000)]),
    ("lastPick","The last pick",3200,[(700,70),(1500,90)],[("drop",700,"cityDenver"),("cheerBig",1500)]),
    ("eight","Eight cities",3400,[(800,60),(1880,90)],
        [("cheerBig",800)]+[("lineUp",1460+60*i,"city"+n) for i,n in enumerate(TOWNS)]),
    ("seven","Choose seven",2300,[(1100,60)],[("sitOut",1100,"cityMinneapolis"),("backIn",1100,"cityDenver")]),
    ("point","First point",2700,[(1000,50)],[("fillPulseSnow",500)]),
    ("win","Week won",3600,[(1400,100)],[("win",1400)]),
]
PROPOSALS = {"thumbsUp","lineUp","backIn"}
# In feel_rewards.dart the six whooshes denote starts. Keep the native
# contacts at the full authored precision, including tick 311 for lineup.
REWARDS = [
    ("trophy","Week trophy",3200,[(1120,80)],[("revealWeek",640)]),
    ("season","Season trophy",4600,[(2100,120)],[("revealSeason",1250)]),
    ("badges","Badge shelf",4200,[(525,30),(1785,30),(3268,30)],
        [("revealSnow",150),("revealUpset",1450),("revealLineup",2750)]),
    ("ticket","Invite ticket",4400,[(750,60)],[("showInvite",300)]),
]


def sample_times(path):
    info = json.loads(sp.check_output(["ffprobe","-v","error","-select_streams","v:0",
        "-show_entries","frame=best_effort_timestamp_time:stream=width,height","-of","json",path]))
    track, = info["streams"]
    assert (track["width"],track["height"])==(1260,2736)
    times = [float(f["best_effort_timestamp_time"]) for f in info["frames"]]
    assert times==sorted(times)
    return times


def pictures(path, times):
    # Normalize only transport timestamps in this raw pipe. Scene selection
    # uses the original variable presentation times from ffprobe.
    w,h = CAPTURE
    cmd = ["ffmpeg","-nostdin","-v","error","-xerror","-threads","2","-i",str(path),"-an",
           "-filter_threads","2","-vf",f"scale={w}:{h}:flags=lanczos,settb=1/60,setpts=N",
           "-pix_fmt","rgb24","-fps_mode","passthrough","-enc_time_base","1:60","-f","rawvideo","pipe:1"]
    frames = []
    with sp.Popen(cmd,stdout=sp.PIPE) as proc:
        for _ in times:
            buf = proc.stdout.read(w*h*3)
            assert len(buf)==w*h*3,path
            frames.append(Image.frombytes("RGB",CAPTURE,buf))
        assert not proc.stdout.read(1)
    assert proc.returncode==0
    marks = [min(lo for lo,hi in img.crop((2,h//2-3,7,h//2+3)).getextrema())>225 for img in frames]
    # The 8 pt left-edge square in FeelMomentView disappears at first play.
    first = marks.index(True)
    start = marks.index(False,first)
    assert start-first >= 2 and .2 < times[start]-times[first] < 1, (path,first,start)
    return frames[start:],times[start:]


def stamp(t):
    return f"{t/600:.3f} s"


def offset(impact,holds):
    return impact + sum(length for t,length in holds if t<impact)


def plan(event,holds,at_start=False):
    name,scene,*model = event
    cue = catalog()[name]
    local, = cue["impacts"]
    # Native playback runs through hitstop. Include earlier stops only.
    scheduled = offset(scene,holds)
    assert (scheduled*3)%5==0
    start = scheduled*3//5 - (0 if at_start else local)
    tick = start+local
    scene_hit = round(scene+(local*5/3 if at_start else 0),3)
    if at_start:
        assert round(scene_hit) in [t for t,_ in holds]
    assert start>=0
    return dict(cue=name,model=model[0] if model else cue["rig"],sceneHitMs=scene_hit,
                scheduleMs=scene,marks="start" if at_start else "hit",
                elapsedHitMs=round(tick*5/3,3),startTick=start,localImpact=local,hitTick=tick,
                endTick=start+cue["duration"],study=name in PROPOSALS)


def strip(entry,side):
    name,actor = entry["cue"],entry["model"]
    cue = catalog()[name]
    fir = entry["startTick"]
    # Keep exact sub-frame cue phase. Never snap the hit to an earlier frame.
    first = (fir+9)//10
    last = (entry["endTick"]+9)//10
    stops = [min(cue["seconds"],(i*10-fir)/600) for i in range(first,last+1)]
    images = []
    for picture in render(actor,SHOTS[name],stops,max(460,side),cue,alpha=True):
        if name.startswith("arrive"):
            # The game's seat is an external clip. Rehearse with its rim
            # in the same relative position as the short reel.
            h = int(picture.height*194/364)
            picture = picture.crop((0,0,picture.width,h))
        if name=="lineUp":
            picture.thumbnail((116,116),Image.Resampling.LANCZOS)
        else:
            picture.thumbnail((side,side),Image.Resampling.LANCZOS)
        images.append(picture)
    def at(i):
        if i<first and name not in ("lineUp","backIn","sitOut"): return None
        return images[max(0,min(len(images)-1,i-first))]
    return at


def beat(canvas,entry,sample,tick,cx,top,side):
    draw = ImageDraw.Draw(canvas)
    name = entry["cue"]
    hit = entry["hitTick"]
    active = hit<=tick<hit+74
    label = name+(" *" if entry["study"] else "")
    text(draw,(cx,top),label,34,MINT if tick>=hit else PAPER,True,"mm")
    tile = sample(tick//10)
    if tile:
        x = cx-tile.width//2
        y = top+47+(side-tile.height)//2
        canvas.paste(tile,(x,y),tile)
        if name.startswith("arrive"):
            draw.line((cx-111,y+tile.height,cx+111,y+tile.height),MINT,4)
    y = top+side+83
    if active:
        draw.rounded_rectangle((cx-118,y-24,cx+118,y+24),24,MINT)
    text(draw,(cx,y),f'Hit   {round(entry["sceneHitMs"])/1000:g} s',30,BG if active else MUTED,active,"mm")


def episode(source,n,scene,log,dest,rewards):
    key,title,length,holds,events = scene
    file = source/("B-"+key+".mp4")
    captures,original = pictures(file,sample_times(file))
    times = [t-original[0] for t in original]
    real = offset(length,holds)
    count = int(min(real/1000,times[-1])*FPS)+1
    cues = [plan(e,holds,rewards) for e in events]
    end = max(t["endTick"] for t in cues)
    assert end <= (count-1)*10,(key,end,count)
    dims = {1:(525,471,0),2:(374,303,540),3:(248,260,376),9:(416,326,0)}
    side,top,step = dims[len(events)]
    samples = [strip(e,side) for e in cues]
    meta = dict(scene=key,title=title,clips=cues,holdsMs=holds,elapsedMs=real,frames=count,
                firstFrame=sum(row["frames"] for row in log),
                file=file.name,sha256=hashlib.sha256(file.read_bytes()).hexdigest(),
                originalStart=original[0],originalEnd=original[-1])
    event_log = file.with_suffix(".json")
    if event_log.exists():
        events = json.loads(event_log.read_text())
        assert events["moment"]==key,event_log
        meta["flutterCues"] = [{"ms":item["ms"],"name":item["sfx"]} for item in events["sounds"]]
    log.append(meta)
    print(key,count,real,round(times[-1],3),flush=True)
    base = Image.new("RGB",SIZE,BG)
    chapter = f"{n+13:02}   /   16" if rewards else f"{n+1:02}   /   12"
    pen = header(base,title,chapter,"Moment clock")
    text(pen,(302,209),"Play table   /   Flutter",34,MUTED,True,"mm")
    text(pen,(868,209),"Studio   /   Metal",34,MINT,True,"mm")
    pen.line((585,241,585,1392),LINE,2)
    main = cues[-1]["hitTick"] if key!="eight" else cues[0]["hitTick"]
    for i in range(count):
        tick = i*10
        moment = tick/600
        j = min(bisect_left(times,moment),len(times)-1)
        if j and abs(times[j-1]-moment) <= abs(times[j]-moment): j -= 1
        pic = base.copy()
        pic.paste(captures[j],(39,249))
        draw = ImageDraw.Draw(pic)
        if len(cues)==9:
            beat(pic,cues[0],samples[0],tick,868,top,side)
            text(draw,(868,952),"lineUp *   /   60 ms",32,PAPER,True,"mm")
            for k,at in enumerate(samples[1:]):
                x,y = 632+(k%4)*120,992+(k//4)*134
                img = at(i)
                pic.paste(img,(x,y),img)
        else:
            for k,e in enumerate(cues):
                beat(pic,e,samples[k],tick,868,top+step*k,side)
        if any(e["study"] for e in cues):
            text(draw,(868,1353),"* Suggested timing",27,MUTED,False,"mm")
        if key=="ticket":
            text(draw,(868,1200),"The interface adds the code",29,MUTED,False,"mm")
        scene_ms = tick*5/3
        for at,hold in holds:
            if scene_ms >= at: scene_ms = max(at,scene_ms-hold)
        text(draw,(49,1451),f"Scene   {scene_ms/1000:.3f} s",32,PAPER,True)
        text(draw,(1120,1451),"Elapsed   "+stamp(tick),32,MINT,True,"rm")
        if i==(main+9)//10:
            meta.update(contactFrame=i,capturePTS=original[j],contactSceneMs=round(scene_ms,3))
            pic.save(dest/(key+".png"))
        yield pic


def guide(log,dest=DEST,rewards=False):
    source = "12150a9" if rewards else "c10664c"
    count = "4 reward scenes" if rewards else "12 moments"
    order = ("In the four reward scenes, the tag on the whoosh marks a **start**. "
             "Add prior holds to the scene start and let the clip run at its native speed. "
             "The third badge hits at local tick 311 or 518⅓ ms. The lab rounds that to 518 ms. "
             "The ticket’s first letter is due at 1200 ms on the scene clock, 60 ms after its final native frame."
             if rewards else
             "In these scenes, the cast tag marks a **hit**. Add earlier holds to the target, then subtract the local hit "
             "to get the start. An asterisk marks a proposed placement. The eight-city study uses the requested 60 ms wave, "
             "ending on the eighth count. The lab fills its shelf at 110 ms intervals.")
    lines = [
        "# Cast beside Play table · "+count,"",
        f"[{count}](film.mp4) · [Contact sheet](contact-sheet.png) · [Frame and event data](review.json)","",
        f"Left is lane feel’s original iPhone Air simulator recording of Flutter stills and effects in {source}. "
        "Right is an independent Mac Metal performance from the shipping cast. This is a silent timing study. "
        "The two players never shared a renderer.",
        "",
        "Zero is the first picture without the lab’s white play marker. The left panel uses the nearest original frame by presentation time. "
        "The right panel advances in 10-tick steps at 60 fps. Each still uses the first step at or past a hit. "
        "A recording can show the lead-in on that frame because Flutter, Metal and the recorder have separate clocks. "
        "Inspect review.json for the actual Flutter cue log when available. These offsets cannot establish phone latency.",
        "",
        "Start and end are on the elapsed display clock. Scene hit excludes freezes. "+order+
        " For feedback, listen for castHit from the committed frame.",
        "",
        "| Cut in film | Scene | Take | Model | Start ms | Scene hit ms | Elapsed hit ms | End ms |",
        "|---:|---|---|---|---:|---:|---:|---:|"]
    for row in log:
        for entry in row["clips"]:
            tag = " \\*" if entry["study"] else ""
            lines.append(f'| {row["firstFrame"]/FPS:.2f} s | [{row["title"]}]({row["scene"]}.png) | '
                         f'{entry["cue"]}{tag} | {entry["model"]} | {entry["startTick"]*5/3:g} | '
                         f'{entry["sceneHitMs"]} | {entry["elapsedHitMs"]} | {entry["endTick"]*5/3:g} |')
    for row in log:
        recorded = row["originalEnd"]-row["originalStart"]
        if recorded+1/FPS<row["elapsedMs"]/1000:
            lines.extend(["",f'The {row["title"]} source ends at {recorded:.3f} s of {row["elapsedMs"]/1000:g} s. '
                          "All cast motions have finished by then. The cut ends with the recording."])
    if (MEDIA/"simulator/contact-sheet.png").exists():
        lines.extend(["","For native iOS pose comparisons see [the simulator sheet](../simulator/contact-sheet.png)."])
    (dest/"index.md").write_text("\n".join(lines)+"\n")


def main(source,rewards=False):
    dest = MEDIA/"lab-rewards" if rewards else DEST
    dest.mkdir(parents=True,exist_ok=True)
    groups = REWARDS if rewards else SCENES
    log = []
    def all_scenes():
        for i,scene in enumerate(groups):
            yield from episode(source,i,scene,log,dest,rewards)
    film = encode(dest/"film.mp4",all_scenes(),SIZE)
    columns = 2 if rewards else 3
    sheet = Image.new("RGB",(columns*585,len(log)//columns*756),BG)
    for i,entry in enumerate(log):
        im = Image.open(dest/(entry["scene"]+".png"))
        sheet.paste(im.resize((585,756),Image.Resampling.LANCZOS),(i%columns*585,i//columns*756))
    sheet.save(dest/"contact-sheet.png")
    assert sum(row["frames"] for row in log)==int(film["nb_frames"])
    guide(log,dest,rewards)
    version = "12150a9" if rewards else "c10664c"
    (dest/"review.json").write_text(json.dumps(dict(source=version+" • Play table • iPhone Air simulator",
        film=film,ticksPerSecond=600,scenes=log),indent=2)+"\n")
    print(film,flush=True)


if __name__=="__main__":
    args=argparse.ArgumentParser(description=__doc__)
    args.add_argument("source",type=Path)
    args.add_argument("--rewards",action="store_true")
    arg=args.parse_args()
    main(arg.source,arg.rewards)
