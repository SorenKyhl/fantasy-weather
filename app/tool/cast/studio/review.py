"""Film the installed CST1 packages and decoded motion with the app's Metal pass.

No proxy cards or hand-placed poses in the moving comparisons. The camera,
playhead and lighting are identical within each pair. Stream raw pixels to
bound disk usage, then probe and decode the resulting H.264 movie.
"""
from __future__ import annotations

import argparse
import json
import os
from dataclasses import dataclass, replace
from functools import lru_cache
from pathlib import Path
import subprocess as sp
import sys

import numpy as np
from PIL import Image, ImageDraw
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from build_cities import ROOT, font
from city_catalog import TABLE
from catalogue import PAIRS, WEATHER_PAIRS
from rivalry import BEATS, DUELS, ROLES
from signatures import CITIES, STOPS

WORK = ROOT / ".cache/cast/studio-tools"
MEDIA = Path(os.getenv("CAST_MEDIA", Path.home()/"orchestrate/fantasy-weather/media/cast"))/"studio"
OUT = Path(os.getenv("CAST_OUTPUT", ROOT/"assets/cast"))
BG = "#101A2B"
PAPER = "#F4F8FF"
MUTED = "#AABAD4"
MINT = "#3BE6D2"
LINE = "#2A4058"
FPS = 60
SIZE = (1170, 960)
fonts = lru_cache(maxsize=24)(font)
SIZES = {"mascot": (220,164,148,132,44), "city": (126,96,64,44,28),
         "avatar": (132,126,96,44,24), "gauge": (152,96,44), "prize": (220,164,132,96,64,44,28)}


def draft_sizes(sizes,maximum,ratio):
    # d2919ad was fixed size. 7cedf90 fits each card stand to the phone.
    widths = (320,360,375,390,393,402,430,440)
    heights = [min(maximum,int(w*ratio)) for w in widths]
    return tuple(dict.fromkeys((*sizes,maximum,*heights)))


def point_sizes(group, name):
    sizes = SIZES.get(group, SIZES["prize"])
    # Compare the lab's anchor and the smaller anchor within the corner
    # window. These icons use the same quiet pose as the rest of the set.
    if name in ("pickGreat", "pickGood", "pickSmall"):
        return draft_sizes((*sizes,112,88),150,.32)
    # The live draft uses two stands, a centre stage and eight city slots.
    if name.startswith(("picked","arrive")): return (*sizes,164)
    if name=="sitOut": return draft_sizes(sizes,150,.38)
    if name in ("drop","backIn"): return draft_sizes(sizes,120,.26)
    if name=="lineUp": return (*sizes,42,38,36,34)
    # Extra untrimmed plates match feel_rewards.dart in 12150a9. The ticket
    # uses min(width - 24, 400) on a selection of phone and tablet widths.
    if name in ("titleGauge","titleSet","titleBeat"): return (*sizes,220,256,320,390,440)
    if name=="weekTrophy": return (*sizes,310)
    if name=="seasonTrophy": return (*sizes,350)
    if name.endswith("Badge"): return (*sizes,86,50)
    if name=="inviteTicket": return (*sizes,296,351,366,378,396,400)
    return sizes


@dataclass(frozen=True)
class Shot:
    title: str
    baseline: str
    scale: float
    beats: tuple[float, ...] = ()
    foot: float = .91
    pitch: float = 0
    center: float = .5


SHOTS = {
    "titleBeat": Shot("Fantasy Snowfall","idle",.222,(0,.179,.38,.525,.64,.857,1.079,1.5),foot=.89,pitch=2.45),
    "revealWeek": Shot("Week won","idle",.303,(0,.072,.181,.269,.48,.585,.693,1.05),pitch=5),
    "revealSeason": Shot("Season champion","idle",.287,(0,.121,.315,.476,.754,.85,.987,1.55),pitch=5),
    "revealSnow": Shot("Biggest snow","idle",.37,(0,.079,.16,.213,.375,.44,.622,.9),pitch=5),
    "revealUpset": Shot("Biggest upset","idle",.302,(0,.081,.206,.335,.417,.536,.624,.85),pitch=5),
    "revealLineup": Shot("Perfect lineup","idle",.342,(0,.074,.161,.271,.403,311/600,.637,1.05),pitch=5),
    "showInvite": Shot("Invite ticket","idle",.338,(0,.08,.206,.287,.45,.536,.619,.9),foot=.736),
    "enter": Shot("First launch", "welcome", .289, (0,.2,.35,.422,.583,.8,.937,1.2)),
    "cheerBig": Shot("The last pick", "landing", .303, (0,.073,.184,.35,.547,.7,.79,1)),
    "thumbsUp": Shot("Signed in", "wave", .326, (0,.057,.139,.25,.291,.363,.428,.6)),
    "yourTurn": Shot("Your turn", "point", .337, (0,.084,.169,.3,.385,.433,.566,.7)),
    "pointAtYou": Shot("You're up", "point", .333),
    "beckon": Shot("Come on over", "wave", .329),
    "pickSmall": Shot("Nice pick","cheer",.336,(0,.055,.145,.185,.215,.267,.37,.55)),
    "pickGood": Shot("Good pick","cheer",.294,(0,.073,.169,.266,.305,.469,.586,.8)),
    "pickGreat": Shot("Great pick","cheer",.239,(0,.087,.212,.44,.589,.813,.959,1.25)),
    "loss": Shot("Next time","oops",.333,(0,.127,.318,.435,.663,1.1,1.35,1.75)),
    "idleLook": Shot("Look around","wave",.337),
    "idleStretch": Shot("Morning stretch","wave",.321),
    "idleTap": Shot("Keep time","wait",.329),
    "weatherSnow": Shot("First flakes","snow",.298,(0,.23,.391,.475,.627,.85,1.177,1.65)),
    "weatherRain": Shot("Puddle jump","rain",.287,(0,.08,.26,256/600,.526,.665,.869,1.4)),
    "weatherHeat": Shot("A cool breeze","heat",.313,(0,.214,.357,.46,.707,.895,1.34,1.8)),
    "weatherCold": Shot("Cold snap","snow",.259,(0,.156,.275,.444,.608,.773,1.113,1.55)),
    "lineupNudge": Shot("One spot left", "wait", .290),
    "idleBreath": Shot("A little breath", "wave", .342),
    "leanClose": Shot("Rest on the gauge","lean",.282,(0,.184,.39,.71,1.32,1.987,2.296,2.9),foot=.852),
    "spinFront": Shot("Double spin","spin",.235,(0,.434,.71,1.257,1.582,2.623333,2.814,3.25),foot=.812,center=.433),
    "stamp": Shot("League created", "cheer", .266, (0,.067,.17,.3,.371,.42,.526,.8)),
    "win": Shot("Week won", "cheer", .264, (0,.094,.311,.512,.724,.9,1.12,1.4),center=.456),
    "drop": Shot("City pick", "idle", .168, (0,.13,.22,.259,.32,.366,.445,.6), pitch=5),
    "lineUp": Shot("All eight cities", "idle", .318, pitch=5),
    "sitOut": Shot("On the bench", "idle", .338, pitch=5),
    "backIn": Shot("Back in play", "idle", .316, pitch=5),
    "pickPop": Shot("A city picked", "idle", .314, pitch=5),
    "scored": Shot("A city scored", "idle", .333, pitch=5),
    "idleWobble": Shot("On the pedestal", "idle", .345, pitch=5),
    **{"fillPulse"+s: Shot("First point", "empty", .382,
                           (0,.04,.078,.1,.132,.18,.235,.35),pitch=3)
       for s in ("Heat","Cold","Snow","Rain")},
}
PORTRAITS = ("Bear","Bolt","Cactus","Drop","Penguin","Snowman","Sun","Yeti")
REACTIONS = {
    "picked": Shot("Chosen", "idle", .287,(0,.052,.119,.18,.246,.32,.381,.5)),
    "arrive": Shot("Friend joined", "idle", .225,(0,.045,.112,.2,.238,.286,.354,.45),foot=.604),
    "happy": Shot("Happy", "idle", .353),
    "smug": Shot("Smug", "idle", .344),
    "worried": Shot("Worried", "idle", .351),
    "shocked": Shot("Shocked", "idle", .315),
    "sad": Shot("Sad", "idle", .353),
    "taunt": Shot("Your move", "idle", .332,(0,.078,.228,.365,.51,.635,.809,1.1)),
    "cheer": Shot("Cheer", "idle", .285,(0,.074,.165,.336,.453,.6,.703,.95)),
}
for actor in PORTRAITS:
    for name, shot in REACTIONS.items():
        # The umbrella extends forward, then sweeps right in the 24° view.
        scale = min(.306,shot.scale) if actor == "Drop" else shot.scale
        SHOTS[name+actor] = replace(shot,scale=scale)
for key, (label, _, _, size) in CITIES.items():
    SHOTS["idle"+key] = Shot(label+" · Idle","idleWobble",min(.349,size+.037),pitch=5)
    SHOTS["scored"+key] = Shot(label+" · Score","scored",size,STOPS[key],pitch=5)
WEATHER_STOPS = {
    "Snow": ("Snow dump", .185, (0,.188,.359,.475,.815,1.08,1.223,1.65)),
    "Rain": ("Rain burst", .213, (0,.203,.341,.49,.619,.742,1.054,1.55)),
    "Heat": ("Heat shimmer", .235, (0,.19,.316,.46,.707,1.012,1.291,1.8)),
    "Cold": ("Cold snap", .274, (0,.197,.334,.475,.718,.956,1.271,1.75)),
}
for weather_key in WEATHER_PAIRS:
    kind = weather_key[3:-4]
    label, size, stops = WEATHER_STOPS[kind]
    old = "weather"+kind if weather_key.endswith("Hero") else "scored"
    SHOTS[weather_key] = Shot(label,old,size,stops,pitch=0 if weather_key.endswith("Hero") else 5,
                              center=.466 if kind=="Heat" else .5,
                              foot=.873 if weather_key.endswith("City") else .91)
for name in DUELS:
    beat,left,right = ROLES[name]
    title,_,stops = BEATS[beat]
    SHOTS[name] = Shot(title,"Starting pose",.145,stops,foot=.683,pitch=0)
COMPANIONS = {mate: k for k,(_,mate) in PAIRS.items()}
for mate, parent in COMPANIONS.items():
    linked = SHOTS[parent]
    SHOTS[mate] = Shot(linked.title,"Right alone" if parent in DUELS else "Solo prop",linked.scale,linked.beats,
                       linked.foot,linked.pitch,linked.center)


def catalog():
    return {c["name"]: c for c in json.loads((WORK/"takes.json").read_text())}


def text(draw, pos, word, size, fill=PAPER, heavy=False, anchor="lm"):
    draw.text(pos, word, font=fonts(size, heavy), fill=fill, anchor=anchor)


@lru_cache(maxsize=16)
def baseline(model):
    if not model.endswith("Avatar") and model != "coldGauge":
        return OUT
    folder = WORK/"original"
    folder.mkdir(exist_ok=True,parents=True)
    old = sp.check_output(["git","show",f"3dbbcb5:app/assets/cast/{model}.cast"],cwd=ROOT)
    target = folder/(model+".cast")
    if not target.exists() or target.read_bytes() != old:
        tmp = folder/(model+str(os.getpid())+".tmp")
        tmp.write_bytes(old)
        tmp.replace(target)
    return folder


def render(model, shot, times, pixels, cue=None, *, angle=0, alpha=False, summary=None, extra=None,
           standalone=False, folder=OUT, runner=WORK/"render"):
    """Read exactly the requested timestamps, including non-video-frame hits."""
    cfg = dict(CENTER=shot.center, FOOT=shot.foot, SCALE=shot.scale, PITCH=shot.pitch,
               GROUND=BG[1:], FRAMES=len(times), STOPS=",".join(f"{t:.7f}" for t in times),
               ANGLE=angle, STUDY=1, SIZE=pixels, FPS=FPS, OPAQUE_CUTOUT=int(alpha),
               CLIP="wave", ACTION="", STILL=0, GLIMMER=0, SPIN=0, RISE=0, CYCLE=0)
    if cue:
        cfg["TAKE"] = OUT/cue["file"]
        cfg["TEST_BOUNDS"] = int(not standalone)
        if not standalone:
            if cue["name"] in COMPANIONS:
                parent = COMPANIONS[cue["name"]]
                cfg["PROP_TAKE"] = cfg["TAKE"]
                cfg["TAKE"] = OUT/("motion-"+parent+".cue")
                hero = catalog()[parent]["rig"]
                model = "cityBuffalo" if hero == "city" else hero
            elif cue["name"] in PAIRS and cue["name"] != "drop":
                cfg["PROP_TAKE"] = OUT/("motion-"+PAIRS[cue["name"]][1]+".cue")
    elif shot.baseline in ("scored","idleWobble") or shot.baseline.startswith("weather"):
        cfg["TAKE"] = OUT/("motion-"+shot.baseline+".cue")
    elif shot.baseline in ("lean","spin"):
        cfg.update(ACTION=shot.baseline,FILL=.73,TEST_BOUNDS=1)
    elif shot.baseline == "empty":
        cfg["FILL"] = 0
    elif shot.baseline != "idle":
        cfg["CLIP"] = shot.baseline
    if summary:
        cfg["SUMMARY_PATH"] = summary
    if extra:
        cfg.update(extra)
    env = {k: v for k,v in os.environ.items() if k not in ("TAKE","PROP_TAKE","SUMMARY_PATH")}
    env.update({k: str(v) for k,v in cfg.items()})
    cmd = [runner, folder/(model+".cast"), "-"]
    with sp.Popen(cmd, stdout=sp.PIPE, env=env, cwd=ROOT) as child:
        for t in times:
            buf = child.stdout.read(4*pixels*pixels)
            if len(buf) != 4*pixels*pixels:
                raise RuntimeError((model,cue,t,"short Metal frame",child.wait()))
            image = Image.frombytes("RGBA", (pixels,pixels), buf)
            yield image if alpha else image.convert("RGB")
        assert not child.stdout.read(1)
        if child.wait():
            raise sp.CalledProcessError(child.returncode, cmd)


def bounds(image, label, gap=1):
    alpha = image.getchannel("A")
    box = alpha.getbbox()
    if not box:
        raise ValueError((label,"blank render"))
    l,t,r,b = box
    edge = min(l,t,image.width-r,image.height-b)
    if edge < gap:
        raise ValueError((label,"clipped",box,image.size))
    return box


def plates(path, model, shot, cue, times, *, sizes=None):
    # Preserve anchor on a timed contact sheet. For standalone icons trim
    # only transparent margins and record the resulting foot and centre.
    renders = list(render(model,shot,times,1140,cue,alpha=True,summary=path/"mesh.json"))
    for time, im in zip(times,renders):
        bounds(im,(model,cue["name"],time))
    hero, later = render(model,shot,[0,7.3],1320,cue,alpha=True,extra={"STILL":1})
    assert hero.tobytes() == later.tobytes(), (model,cue["name"],"moving reduced pose")
    hero.save(path/"reduced.png",optimize=True)
    if cue["name"] in COMPANIONS:
        moment = .286 if cue["name"] == "puffBurst" else cue["still"]/600
        hero, = render(model,shot,[moment],1320,cue,alpha=True,standalone=True,summary=path/"mesh.json")
    x,y,r,b = bounds(hero,(model,cue["name"],"hero"))
    span = round(max(r-x,b-y)/.908)
    left,top = (x+r-span)//2,(y+b-span)//2
    art = hero.crop((left,top,left+span,top+span))
    rig = cue["rig"]
    group = "gauge" if rig.endswith("Gauge") else "avatar" if rig.endswith("Avatar") else rig
    if rig in TABLE: group = "city"
    for pt in sizes or point_sizes(group, cue["name"]):
        for mult in (1,2,3):
            small = art.resize((pt*mult,)*2,Image.Resampling.LANCZOS)
            dest = path/f"{pt}pt@{mult}x.png"
            small.save(dest, optimize=True)
            with Image.open(dest) as check:
                assert check.mode == "RGBA" and check.size == (pt*mult,)*2
                assert check.getchannel("A").getextrema()[0] == 0
    # These two keep the original camera registration and hit timing.
    moment = cue["hit"] if cue["impacts"] else cue["still"]/600
    if cue["name"] in COMPANIONS:
        moment = catalog()[COMPANIONS[cue["name"]]]["hit"]
    impact, = render(model,shot,[moment],1140,cue,alpha=True)
    bounds(impact,(model,cue["name"],"impact"))
    impact.save(path/"hit.png",optimize=True)
    hero.save(path/"key.png",optimize=True)
    return renders, dict(cx=(shot.center*hero.width-left)/span,foot=(shot.foot*hero.height-top)/span,
                         scale=shot.scale*hero.width/span)


def header(canvas, title, name, second, bottom=160):
    w = canvas.width
    draw = ImageDraw.Draw(canvas)
    text(draw,(50,45),"FANTASY SNOWFALL",29,MINT,True)
    text(draw,(w-50,45),"CAST   /   "+name,28,MUTED,False,"rm")
    text(draw,(48,111),title,61,PAPER,True)
    text(draw,(w-50,112),second,32,PAPER,False,"rm")
    draw.line((50,bottom,w-50,bottom),LINE,2)
    return draw


def contact(path, model, shot, cue, times, pictures):
    sheet = Image.new("RGB",(1360,1040),BG)
    draw = header(sheet, shot.title, cue["name"], f'{cue["seconds"]:g} s   /   {model}')
    for i,(pic,when) in enumerate(zip(pictures,times)):
        x,y = 22+(i%4)*330,179+(i//4)*421
        art = pic.resize((325,325),Image.Resampling.LANCZOS)
        sheet.paste(art,(x,y),art)
        hit = bool(cue["impacts"]) and abs(when-cue["hit"])<.0001
        if hit:
            draw.rounded_rectangle((x+43,y+336,x+282,y+392),radius=28,fill=MINT)
        word = f'{when:.3f} s'
        text(draw,(x+162,y+364),("HIT   " if hit else "")+word,28,BG if hit else MUTED,hit,"mm")
    sheet.save(path/"contact-sheet.png",optimize=True)


def backdrop(shot,cue,model,speed):
    image = Image.new("RGB",SIZE,BG)
    draw = header(image,shot.title,cue["name"],speed)
    x = SIZE[0]//2
    draw.line((x,186,x,786),LINE,2)
    text(draw,(x//2,211),shot.baseline,36,MUTED,True,"mm")
    text(draw,(3*x//2,211),cue["name"],36,MINT,True,"mm")
    text(draw,(50,900),f'{model}   /   {cue["seconds"]:g} s',32,MUTED)
    text(draw,(SIZE[0]-50,900),f'Hit   {cue["hit"]:g} s' if cue["impacts"] else "Loop" if cue["loop"] else "Silent",32,MINT,True,"rm")
    return image


def encode(dst, frames, size=SIZE, fps=FPS):
    cmd = ["ffmpeg","-nostdin","-y","-loglevel","error","-f","rawvideo","-pix_fmt","rgb24",
           "-s",f"{size[0]}x{size[1]}","-r",str(fps),"-i","pipe:0","-an","-c:v","libx264",
           "-threads","4","-preset","veryfast","-crf","15","-pix_fmt","yuv420p",
           "-movflags","+faststart",str(dst)]
    count = 0
    with sp.Popen(cmd,stdin=sp.PIPE) as movie:
        for image in frames:
            assert image.size == size and image.mode == "RGB"
            movie.stdin.write(image.tobytes())
            count += 1
    if movie.returncode:
        raise sp.CalledProcessError(movie.returncode,cmd)
    info = json.loads(sp.check_output(["ffprobe","-v","error","-select_streams","v:0",
                                      "-show_entries","stream=width,height,nb_frames,r_frame_rate",
                                      "-of","json",dst]))["streams"][0]
    assert int(info["nb_frames"]) == count and info["r_frame_rate"] == f"{fps}/1"
    sp.run(["ffmpeg","-v","error","-xerror","-threads","3","-i",dst,"-f","null","-"],check=True)
    return info


def film(path,model,shot,cue):
    # Front at real speed, then a true double-sampled view from 24 degrees.
    # The slower shot is for checking elbow clearance and secondary motion.
    duration = cue["seconds"]
    def frames():
        for pace,angle in [(1,0),(2,24)]:
            times = [i/(FPS*pace) for i in range(round(duration*FPS*pace)+1)]
            frame = backdrop(shot,cue,model,"Front   /   1×" if pace==1 else "24°   /   ½×")
            if cue["name"] in COMPANIONS:
                old = render(model,shot,times,640,cue,angle=angle,standalone=True)
            elif cue["name"] in DUELS:
                base, = render(model,shot,[0],640,cue,angle=angle)
                old = (base for _ in times)
            else:
                old = render(model,shot,times,640,angle=angle,folder=baseline(model))
            new = render(model,shot,times,640,cue,angle=angle)
            for k,(a,b) in enumerate(zip(old,new,strict=True)):
                canvas = frame.copy()
                for index,src in enumerate((a,b)):
                    art = src.resize((540,540),Image.Resampling.LANCZOS)
                    canvas.paste(art,(22+585*index,239))
                draw = ImageDraw.Draw(canvas)
                x = 54+1062*times[k]/duration
                marker = 54+1062*cue["hit"]/duration
                draw.rounded_rectangle((54,826,1116,833),4,LINE)
                if x > 54: draw.rounded_rectangle((54,826,x,833),4,MINT)
                if cue["impacts"]: draw.line((marker,807,marker,851),PAPER,4)
                draw.ellipse((x-10,819,x+10,839),fill=MINT)
                key = cue["hit"] if cue["impacts"] else cue["still"]/600
                if cue["name"] == "puffBurst":
                    key = .286
                if abs(times[k]-key) < .5/(FPS*pace)+.00001 and pace==1:
                    canvas.save(path/"pair.png",optimize=True)
                    canvas.resize((390,320),Image.Resampling.LANCZOS).save(path/"phone.png")
                yield canvas
            if not cue["loop"]:
                for _ in range(14):
                    yield canvas
    return encode(path/"film.mp4", frames())


def review(cue, model, path=None):
    name = cue["name"]
    shot = SHOTS[name]
    path = path or MEDIA/name
    path.mkdir(parents=True,exist_ok=True)
    times = list(shot.beats) if shot.beats else [i*cue["seconds"]/7 for i in range(8)]
    if not shot.beats and cue["impacts"]:
        times[min(range(len(times)),key=lambda k:abs(times[k]-cue["hit"]))] = cue["hit"]
    renders,registration = plates(path, model, shot, cue, times)
    contact(path,model,shot,cue,times,renders)
    info = film(path,model,shot,cue)
    meta = {**cue, **json.loads((path/"mesh.json").read_text()),"bytes":(OUT/cue["file"]).stat().st_size,
            "camera":vars(shot),"trimmed":registration,"film":info,"stops":times}
    if name in COMPANIONS:
        meta["pairedWith"] = COMPANIONS[name]
    if name in PAIRS and name != "drop":
        meta["prop"], meta["propCue"] = PAIRS[name]
    (path/"review.json").write_text(json.dumps(meta,indent=2,sort_keys=True)+"\n")
    print(name,model,info["nb_frames"],"frames",meta["triangles"],"triangles",meta["bytes"],"bytes",flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cues",nargs="*")
    parser.add_argument("--model")
    args = parser.parse_args()
    takes = catalog()
    for key in args.cues or takes:
        cue = takes[key]
        model = args.model or {"city":"cityBuffalo"}.get(cue["rig"],cue["rig"])
        review(cue,model)
