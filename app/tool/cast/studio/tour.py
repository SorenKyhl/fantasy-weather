"""Cut the local 60 fps proofs into a silent game-feel reel with chapters.

Only decoded Metal frames are used. For mosaics, take each right-hand
panel from its comparison. No time interpolation, motion filters or 2D
character deformation. The seat demo applies a flat clip at the rim.
"""
import json
import subprocess as sp
from PIL import Image, ImageDraw
from review import (BG, FPS, MEDIA, MINT, MUTED, PAPER, PORTRAITS, SIZE, SHOTS,
                    TABLE, WORK, catalog, encode, header, text)
from stagger import ACTORS

OUTPUT = (1170,1068)
CUT = (540,540,607,239)
CITY = (422,422,509,194)


def frames(path, count, size=SIZE, crop=None):
    # Bounded, sequential reads. No spool directory or intermediate images.
    filters = []
    if crop:
        filters.append("crop="+":".join(map(str,crop))+":exact=1")
    if size != SIZE or crop:
        filters.append(f"scale={size[0]}:{size[1]}:flags=lanczos")
    cmd = ["ffmpeg","-nostdin","-v","error","-xerror","-threads","2",
           "-i",str(path),"-an","-frames:v",str(count),"-filter_threads","2"]
    if filters: cmd.extend(["-vf",",".join(filters)])
    cmd.extend(["-pix_fmt","rgb24","-f","rawvideo","pipe:1"])
    with sp.Popen(cmd,stdout=sp.PIPE) as proc:
        for _ in range(count):
            buf = proc.stdout.read(size[0]*size[1]*3)
            assert len(buf) == size[0]*size[1]*3,(path,count)
            yield Image.frombytes("RGB",size,buf)
        assert not proc.stdout.read(1)
    assert proc.returncode==0


def pair(name, count, hold):
    for f in frames(MEDIA/name/"film.mp4",count):
        yield f
    for _ in range(hold): yield f


def array(paths,count,actors,title,label,duration,hit=None,seats=False,hold=15,cities=False):
    w,h = SIZE
    n = len(paths)
    size = 364 if seats else 272
    imgs = [list(frames(p/"film.mp4",count,(size,size),CITY if cities else CUT)) for p in paths]
    background = Image.new("RGB",SIZE,BG)
    draw = header(background,title,label,f"{n} "+("cities" if cities else "gauges" if n==4 else "portraits"))
    text(draw,(50,892),"60 fps   /   "+f"{duration:g} s",31,MUTED)
    extra = f"Hit   {round(hit,3):g} s" if hit else "Held expression"
    if seats: extra = "Seat mask    /    "+extra
    text(draw,(1120,892),extra,32,MINT,True,"rm")
    columns = n//2
    for k in range(count):
        canvas = background.copy()
        draw = ImageDraw.Draw(canvas)
        for j,strip in enumerate(imgs):
            cx = round((j%columns+.5)*w/columns)
            y = 168+(j//columns)*318
            img = strip[k]
            if seats:
                # Let the game own the rim. Its only stand-in here is a
                # straight crop just below the face, on both seat rows.
                img = img.crop((44,0,320,194))
                canvas.paste(img,(cx-138,y+15))
                draw.line((cx-103,y+209,cx+103,y+209),MINT,4)
            else:
                canvas.paste(img,(cx-136,y))
            text(draw,(cx,y+275),actors[j],25,MUTED,True,"mm")
        yield canvas
    for _ in range(hold): yield canvas


def wave():
    for f in frames(MEDIA/"lineUp/eight.mp4",68,size=(1170,670)):
        canvas = Image.new("RGB",SIZE,BG)
        canvas.paste(f,(0,111))
        draw = ImageDraw.Draw(canvas)
        text(draw,(42,838),"One shared cue",40,PAPER,True)
        text(draw,(1126,838),"36 ticks between slots",30,MINT,True,"rm")
        yield canvas


def sections():
    data = catalog()
    def show(key,hold=15):
        c = data[key]
        count = 1+round(c["seconds"]*FPS)
        return key,SHOTS[key].title,pair(key,count,hold)
    def portraits(key,title):
        c = data[key+"Bear"]
        return key,title,array([MEDIA/(key+n) for n in PORTRAITS],round(c["seconds"]*FPS)+1,
                               list(PORTRAITS),title,key,c["seconds"],c["hit"],seats=key=="arrive")
    def towns(key):
        c = data[key]
        return key,SHOTS[key].title,array([MEDIA/"cities"/m/key for m in ACTORS],
              round(c["seconds"]*FPS)+1,[TABLE[m][0] for m in ACTORS],SHOTS[key].title,key,
              c["seconds"],c["hit"],cities=True)
    yield show("enter")
    yield show("thumbsUp")
    yield portraits("picked","Choose a character")
    yield show("stamp")
    yield portraits("arrive","A friend joins")
    yield show("yourTurn")
    yield show("drop")
    yield show("cheerBig")
    yield "lineUp","All eight cities",wave()
    yield towns("sitOut")
    yield towns("backIn")
    gauges = ["Rain","Snow","Heat","Cold"]
    yield "fillPulse","First point",array([MEDIA/("fillPulse"+k) for k in gauges],22,gauges,
                                           "First point","fillPulse",.35,.1,hold=28)
    yield show("win",25)
    for key in ("pointAtYou","beckon","pickSmall","pickGood","pickGreat","loss","lineupNudge"):
        yield show(key)
    for key in ("idleBreath","idleLook","idleStretch","idleTap"):
        yield show(key,0)
    for key in ("weatherSnow","weatherRain","weatherHeat","weatherCold"):
        yield show(key)
    yield show("leanClose",8)
    yield show("spinFront",11)
    yield "readings","Cold gauge",pair("coldGauge/readings",242,0)
    yield towns("drop")
    yield towns("pickPop")
    yield towns("scored")
    yield show("idleWobble",0)
    for key in ("happy","smug","worried","shocked","sad","taunt","cheer"):
        yield portraits(key,SHOTS[key+"Bear"].title)
    for key in ("revealWeek","revealSeason","revealSnow","revealUpset","revealLineup","showInvite"):
        yield show(key,24)


def group(i):
    if i<13: return "Game feel"
    if i<20: return "Mascot reactions"
    if i<24: return "Ambient life"
    if i<28: return "Weather"
    if i<31: return "Gauge polish"
    if i<35: return "City toys"
    if i<42: return "Avatars"
    return "Collections"


def assemble(short):
    chapters = []
    scenes = list(sections())
    if short:
        scenes = scenes[:13]
    # The choosing-seven brief includes both sitOut and backIn.
    marks = [i if i < 10 else i-1 for i in range(13)] if short else list(range(len(scenes)))
    steps = len(set(marks))
    destination = MEDIA/("game-feel.mp4" if short else "film.mp4")
    def program():
        n = 0
        for i,(key,title,clip) in enumerate(scenes):
            label = group(i)
            ch = dict(name=key,title=title,section=label,start=n)
            chapters.append(ch)
            footer = Image.new("RGB",(1170,108),"#17263B")
            draw = ImageDraw.Draw(footer)
            text(draw,(49,55),f"{marks[i]+1:02} / {steps}",28,MINT,True)
            text(draw,(187,55),label,31,PAPER,True)
            for j in range(steps):
                color = MINT if j==marks[i] else MUTED if j<marks[i] else "#35516A"
                length = 624//steps
                x = 505+length*j
                draw.rounded_rectangle((x,46,x+length-5,65),3,color)
            for f in clip:
                canvas = Image.new("RGB",OUTPUT,BG)
                canvas.paste(f,(0,0))
                canvas.paste(footer,(0,960))
                n += 1
                yield canvas
            ch.update(end=n)
            print(f"{key} {ch['start']}–{n}",flush=True)
    intermediate = WORK/("assembled-"+destination.name)
    result = encode(intermediate,program(),OUTPUT)
    metadata = intermediate.with_suffix(".txt")
    lines = [";FFMETADATA1","title=Fantasy Snowfall • Cast Studio","artist=Fantasy Snowfall"]
    for c in chapters:
        lines.extend(["[CHAPTER]","TIMEBASE=1/60",f"START={c['start']}",f"END={c['end']}",
                      f"title={c['section']} • {c['title']}"])
    metadata.write_text("\n".join(lines)+"\n")
    sp.run(["ffmpeg","-y","-nostdin","-v","error","-i",intermediate,"-i",metadata,
            "-map","0:v:0","-map_metadata","1","-map_chapters","1","-c","copy","-movflags","+faststart",
            destination],check=True)
    details = json.loads(sp.check_output(["ffprobe","-v","error","-count_frames","-select_streams","v",
                         "-show_entries","stream=nb_read_frames","-show_chapters","-of","json",destination]))
    assert int(details["streams"][0]["nb_read_frames"])==int(result["nb_frames"])
    assert len(details["chapters"])==len(chapters)
    for actual,c in zip(details["chapters"],chapters):
        assert abs(float(actual["start_time"])-c["start"]/FPS)<.0011
    (MEDIA/("game-feel.json" if short else "chapters.json")).write_text(json.dumps(dict(film=result,chapters=chapters),indent=2)+"\n")
    print(result,flush=True)


if __name__=="__main__":
    assemble(True)
    assemble(False)
