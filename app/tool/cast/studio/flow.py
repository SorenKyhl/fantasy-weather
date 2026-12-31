"""Review the simulator's live draft against native takes in the same framing.

The seven scenes use the d2919ad review from the screens lane. These are
visual comparisons. No simulator command, playback callback or haptic log
is inferred from the frame timestamps. The footage has no timing glyph.
"""
import argparse
import hashlib
import json
from math import ceil
from pathlib import Path
import subprocess as sp

from PIL import Image, ImageDraw
from review import BG, FPS, LINE, MEDIA, MINT, MUTED, PAPER, catalog, encode, header, text
from stage_fit import DARK, LARGE, film_crop, poses, read, stand

DEST = MEDIA/"flow"
# Actor windows omit the clock, one-time codes, typing and unrelated screens.
SIZE = (1170,1056)
CROP = (440,484)
TOP = 220
HOLD = 60
# ID, title, file no., estimated in point in ms, first and past-last
# 60 Hz samples, pose tick for inspection and the acting notes.
TAKES = [
    ("launch","Arrival",1,0,0,73,405,"Land, rebound, wave"),
    ("penguin","My character",2,1230,1,28,108,"Half turn and open arms"),
    ("stamp","League created",3,1305,2,59,252,"Two grips, one contact"),
    ("turn","Your turn",5,1245,3,27,180,"Point toward the player"),
    ("pick","Great pick",6,1250,1,81,312,"The toy lands first"),
    ("eight","Eight cities",7,1705,1,69,210,"Hold the apex over the wave"),
    ("swap","Choose seven",8,2220,1,25,192,"One sits out, one jumps in"),
]
# These are fingerprints of the reviewed cuts. Stop on a replacement
# recording until the action, source windows and privacy crop are rechecked.
FINGERPRINTS = {
    1:"5ce9ef3a666dd192",2:"09fa5ac501b8eb16",3:"66dfaebbe44c0ca5",
    5:"e4c3fc86a6d70269",6:"aec219ad8a5c31a0",7:"19319a089be2e667",8:"5daa634659a19d29"
}
CITIES = ("Buffalo","Seattle","Portland","SaltLakeCity","Atlanta","Boston","Denver","Minneapolis")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def transport(path, which, times):
    """Decode frames in input order, preserving the separate PTS table."""
    w,h = CROP
    cmd = ["ffmpeg","-v","error","-xerror","-nostdin","-threads","2","-i",str(path),"-an",
           "-filter_threads","2","-vf",f"scale=440:956:flags=lanczos,crop={w}:{h}:0:{TOP},settb=1/60,setpts=N",
           "-pix_fmt","rgb24","-fps_mode","passthrough","-enc_time_base","1:60","-f","rawvideo","pipe:1"]
    marked = set(which)
    shots = []
    with sp.Popen(cmd,stdout=sp.PIPE) as child:
        for k in range(len(times)):
            buf = child.stdout.read(w*h*3)
            assert len(buf)==w*h*3
            if k in marked: shots.append(Image.frombytes("RGB",CROP,buf))
        assert not child.stdout.read(1)
    assert child.returncode==0 and len(shots)==len(marked)
    return shots


def cut(root):
    # Only keep the selected actor windows. The original recordings may be
    # overwritten by later takes in the lab, so make a self-contained contact
    # sheet of the sampled pictures before creating the paired review.
    sources = {}
    for name,_,num,zero,begin,end,freeze,_ in TAKES:
        grid = [*range(begin*10,end*10,10),freeze]
        if num==1:
            path = root/"launch-samples.png"
        else:
            path, = root.glob(f"{num:02d}-*.mp4")
        hashed = digest(path)
        assert hashed.startswith(FINGERPRINTS[num]), (path,"changed cut")
        if num==1:
            # Seven consecutive cells of the original startup contact sheet,
            # sampled by ffmpeg fps=5 at about 4.9 through 6.1 seconds.
            sheet = Image.open(path).convert("RGB")
            assert sheet.size==(7*94,204)
            sheet.save(DEST/"launch-samples.png")
            shots = [sheet.crop((i*94,0,i*94+94,204)).resize((440,956),LARGE)
                     .crop((0,TOP,440,TOP+CROP[1])) for i in range(7)]
            times = [i/5 for i in range(7)]
            indices = [min(6,t//120) for t in grid]
            # A separate full resolution still records the end of the wave.
            still = root/"01-welcome-a.png"
            assert digest(still).startswith("7ed00cd5e6b8b9b0")
            shots.append(Image.open(still).convert("RGB").resize((440,956),LARGE)
                         .crop((0,TOP,440,TOP+CROP[1])))
            times.append(None)
            indices[-1] = 7
        else:
            info = json.loads(sp.check_output(["ffprobe","-v","error","-select_streams","v:0",
                "-show_entries","frame=best_effort_timestamp_time:stream=width,height","-of","json",path]))
            stream, = info["streams"]
            assert (stream["width"],stream["height"])==(1320,2868)
            all_pts = [float(f["best_effort_timestamp_time"]) for f in info["frames"]]
            assert all_pts==sorted(all_pts)
            ticks = [zero/1000+t/600 for t in grid]
            which = [min(range(len(all_pts)),key=lambda i:abs(all_pts[i]-t)) for t in ticks]
            shots = transport(path,which,all_pts)
            order = sorted(set(which))
            times = [all_pts[i] for i in order]
            indices = [order.index(i) for i in which]
        w,h = CROP
        tile = Image.new("RGB",(w*8,h*ceil(len(shots)/8)),BG)
        for i,frame in enumerate(shots): tile.paste(frame,((i%8)*w,(i//8)*h))
        strip = DEST/(name+"-windows.png")
        tile.save(strip)
        sources[name] = dict(file=path.name,sourceSHA256=hashed,windowsSHA256=digest(strip),
                             pictureSeconds=times,indices=indices,grid=grid,estimatedStartMs=zero)
        if num==1:
            sources[name].update(still=still.name,stillSHA256=digest(still),sampleRate=5)
        print("Source",name,len(shots),"frames",flush=True)
    (DEST/"sources.json").write_text(json.dumps(sources,indent=1)+"\n")


def actors(name, rows):
    def stage(key,stem="mascot",at=0):
        return key,stem,at,stand(rows,key,440,0,stem),True
    def view(height,x,y):
        return dict(width=440,height=956,anchorHeight=height,foot=[x,y])
    if name=="launch":
        return [("enter","mascot",0,view(164,220,539),False)]
    if name=="penguin": return [stage("pickedPenguin","penguinAvatar")]
    if name=="stamp": return [stage("stamp")]
    if name=="turn": return [stage("yourTurn")]
    if name=="pick": return [stage("drop","cityBuffalo"),stage("pickGreat",at=48)]
    if name=="eight":
        return [("cheerBig","mascot",0,view(164,220,622),False)]+[
            ("lineUp","city"+town,36*i,view(42,73+42*i,680),True) for i,town in enumerate(CITIES)]
    assert name=="swap"
    return [stage("sitOut","cityMinneapolis"),stage("backIn","cityDenver")]


def samples(name, step, source, rows):
    w,h = CROP
    sheet = DEST/(name+"-windows.png")
    assert source["windowsSHA256"]==digest(sheet)
    grid = source["grid"]
    cards = [Image.new("RGB",CROP,DARK) for _ in grid]
    actors_on_screen = []
    for key,stem,delay,view,card in actors(name,rows):
        cue = catalog()[key]
        # The row has reserved slots with a poster before each model plays.
        # Show tick zero there. An actor entering an empty stage starts blank.
        times = [max(0,t-delay) if key=="lineUp" else t-delay for t in grid]
        lookup = [min(t,cue["duration"]) for t in times]
        selected = sorted({t for t in lookup if t>=0})
        rendered = {}
        output = poses(key,stem,view,[t/600 for t in selected],1500,card)
        for t,im in zip(selected,output,strict=True):
            rendered[t] = film_crop(im,view,TOP,h).resize(CROP,LARGE)
        for frame,t in zip(cards,lookup,strict=True):
            if t>=0: frame.paste(rendered[t],(0,0),rendered[t])
        actors_on_screen.append(dict(cue=key,model=stem,startTick=delay,
                                     contacts=[t+delay for t in cue["impacts"]],
                                     endTick=delay+cue["duration"],view=view,card=card))
    with Image.open(sheet) as strip:
        assert strip.size==(8*w,ceil(len(source["pictureSeconds"])/8)*h)
        for k,(idx,tick,pic) in enumerate(zip(source["indices"],grid,cards,strict=True)):
            x,y = idx%8*w,idx//8*h
            camera = strip.crop((x,y,x+w,y+h))
            yield step(tick,camera,pic,k==len(grid)-1,actors_on_screen)


def caption(line):
    primary = line[0]
    text_hit = lambda t: f"{1000*t/600:.0f}"
    key = primary["cue"]
    if key=="drop": return "drop at 220 ms     /     pickGreat at 520 ms"
    if key=="cheerBig": return "cheerBig at 700 ms     /     8 hops, 60 ms apart"
    if key=="sitOut": return "sitOut at 267 ms     /     backIn at 320 ms"
    return key+"    /    Contact at "+text_hit(primary["contacts"][0])+" ms"


def panel(name, title, note, index):
    template = Image.new("RGB",SIZE,BG)
    d = header(template,title,f"{index:02d}   /   07","Onboarding   •   440 pt")
    text(d,(859,209),"Metal   /   Authored",32,MINT,True,"mm")
    text(d,(585,895),note,34,PAPER,True,"mm")
    def step(tick,actual,test,hold,actors_on_screen):
        frame = template.copy()
        pen = ImageDraw.Draw(frame)
        label = "iOS   /   Simulator"
        if name=="launch": label = "iOS   /   Separate still" if hold else "iOS   /   5 fps samples"
        text(pen,(311,209),label,32,PAPER,True,"mm")
        for x,image in ((311,actual),(859,test)):
            frame.paste(image.resize((528,581),LARGE),(x-264,253))
        pen.line((48,848,1122,848),LINE,2)
        text(pen,(585,951),caption(actors_on_screen),30,MINT,True,"mm")
        label = ("Pose study" if hold else "Playing")+"    /    "+str(round(tick*1000/600))+" ms"
        text(pen,(585,1014),label,28,MUTED,False,"mm")
        return frame,actual,test,actors_on_screen
    return step


def review():
    sources = json.loads((DEST/"sources.json").read_text())
    rows = read()
    pictures = []
    log = []
    def movie():
        start = 0
        for index,(name,title,num,zero,first,last,freeze,note) in enumerate(TAKES,1):
            source = sources[name]
            assert source["estimatedStartMs"]==zero
            assert source["grid"]==[*range(first*10,last*10,10),freeze]
            step = panel(name,title,note,index)
            for k,(frame,left,right,actors_on_screen) in enumerate(samples(name,step,source,rows)):
                if k==last-first:
                    print(name,start,freeze,caption(actors_on_screen),flush=True)
                    frame.save(DEST/(name+".png"))
                    pictures.append((title,freeze,left,right))
                    for _ in range(HOLD):
                        yield frame
                else:
                    yield frame
            frames = last-first+HOLD
            log.append(dict(name=name,source=num,start=start,frames=frames,freeze=freeze,
                            liveFrames=last-first,actors=actors_on_screen))
            start+=frames
    film = encode(DEST/"film.mp4",movie(),SIZE)
    report = dict(film=film,shots=log,source="d2919ad",holdFrames=HOLD,cropY=TOP,crop=CROP)
    (DEST/"review.json").write_text(json.dumps(report,indent=2)+"\n")
    board = Image.new("RGB",(1610,2150),BG)
    pen = header(board,"From the draft","PLAYBACK","iOS simulator   /   Mac Metal")
    for i,(title,tick,a,b) in enumerate(pictures):
        x,y = 45+(i%2)*783,183+(i//2)*490
        text(pen,(x,y+22),title,36,PAPER,True)
        text(pen,(x+724,y+22),f"{round(tick*1000/600)} ms",28,MUTED,False,"rm")
        for j,pic in enumerate((a,b)):
            board.paste(pic.resize((356,392),LARGE),(x+j*366,y+62))
    text(pen,(847,1740),"Reading the pairs",39,MINT,True)
    for j,line in enumerate(["Recorded on the left. Authored on the right.",
                             "Times follow the authored actor clock.",
                             "The welcome wave is a separate screenshot.",
                             "Other stills use the nearest recorded frame.",
                             "Each pair uses the same 440 pt viewport."]):
        text(pen,(847,1810+j*54),line,30,MUTED)
    board.save(DEST/"contact-sheet.png")
    lines = ["# Onboarding on the simulator","",
        "[Compare the seven scenes](film.mp4) · [One pose each](contact-sheet.png) · [Source clocks](sources.json)","",
        "The simulator recording from d2919ad is on the left. The right panel plays the shipping assets "
        "independently through the native Mac camera, with the same actor heights and stands. Each side "
        "shows rows 220–703 of a 440 × 956 pt screen. Each shot plays once and then pauses for one second "
        "on a labelled pose study. Draft completion uses the replay route.","",
        "The launch uses seven [5 fps pictures](launch-samples.png) saved from the original startup "
        "movie around 4.9–6.1 s. The lab later replaced that recording. The high resolution wave is a "
        "separate screenshot. The other six cuts sample the nearest recorded picture using its presentation "
        "timestamp. Matching pose changes gives approximate start times. These pictures cannot prove "
        "frame pacing or the delivery time of feedback. The inspector rounds milliseconds for display. "
        "Use the integer 600 Hz ticks in [review.json](review.json) for exact contacts.","",
        "Before each hop the right panel shows the toy's start pose in the reserved slot. The game "
        "uses its fallback picture. The lobby seat fill is a UI event without an authored cast take.","",
        "| Shot | Scene | Cues | Approximate movie origin |","|---|---|---|---|"]
    for entry,(_,title,num,zero,*_) in zip(log,TAKES,strict=True):
        launch = "5 fps strip" if num==1 else f"{zero/1000:.3f} s"
        keys = list(dict.fromkeys(a["cue"] for a in entry["actors"]))
        lines.append(f'| {num:02d} | [{title}]({entry["name"]}.png) | {", ".join(keys)} | {launch} |')
    (DEST/"index.md").write_text("\n".join(lines)+"\n")
    print(film,flush=True)


if __name__=="__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--cuts",type=Path,help="Original reviewed takes plus the 5 fps contact strip")
    args = parser.parse_args()
    DEST.mkdir(parents=True,exist_ok=True)
    if args.cuts: cut(args.cuts)
    review()
