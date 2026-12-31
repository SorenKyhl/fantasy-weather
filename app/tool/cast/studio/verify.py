"""Re-open each proof and count decoded frames against the shipping catalog."""
import argparse
import hashlib
import json
import subprocess as sp
from PIL import Image
from review import (MEDIA, OUT, FPS, SHOTS, SIZES, TABLE, catalog, point_sizes)
from models import TITLES
from roster import ACTIONS
from signatures import CITIES, SIGNATURES
from inventory import addition, city_costs, weather_costs, duel_costs
from rivalry import DUELS, OPPONENT, BEATS


def check_movie(file, measured):
    expected = int(measured["nb_frames"] if isinstance(measured,dict) else measured)
    cmd = ["ffprobe","-v","error","-threads","2","-count_frames","-show_entries",
           "stream=codec_name,codec_type,width,height,r_frame_rate,nb_frames,nb_read_frames,pix_fmt",
           "-of","json",str(file)]
    out = sp.run(cmd,check=True,capture_output=True)
    assert not out.stderr,(file,out.stderr)
    streams = json.loads(out.stdout)["streams"]
    # A chaptered MP4 also carries QuickTime's timed chapter metadata.
    assert all(t["codec_type"] in ("video", "data") for t in streams),file
    track, = [s for s in streams if s["codec_type"] == "video"]
    assert track["codec_type"] == "video" and track["codec_name"] == "h264",file
    assert track["r_frame_rate"] == f"{FPS}/1" and track["pix_fmt"] == "yuv420p",file
    assert int(track["nb_frames"]) == int(track["nb_read_frames"]) == expected,(file,track,expected)
    if isinstance(measured,dict):
        for key in ("width","height"):
            assert track[key] == measured[key],(file,key)
    return expected


def inspect(path, clip=None, model=None, *, roster=False, decode=True):
    record = json.loads((path/"review.json").read_text())
    combined = "sharedCues" in record
    if model:
        assert record["model"] == model,(path,model)
        assert (OUT/(model+".cast")).is_file(),model
    if clip:
        for field in ("name","rig","duration","still","impacts","hit","loop","seconds"):
            assert record[field] == clip[field],(path,field)
        assert record["bytes"] == (OUT/clip["file"]).stat().st_size, path
        assert len(record["stops"]) == 8,path
        if clip["impacts"]:
            assert min(abs(t-clip["hit"]) for t in record["stops"]) < 1/1200,path
        for field in ("prop","propCue"):
            if field in clip and (clip["name"]!="drop" or roster):
                assert record[field]==clip[field],(path,field)
    if model and not clip and not combined:
        assert record["bytes"] == (OUT/(model+".cast")).stat().st_size
        assert record["stillBytes"] == (OUT/(model+".webp")).stat().st_size
    count = 0
    if model:
        assert record["triangles"] > 0,path
        kind = ("mascot" if model == "mascot" else "avatar" if model.endswith("Avatar") else
                "city" if model.startswith("city") else "gauge" if model.endswith("Gauge") else "prize")
        key = "drop" if combined else clip["name"] if clip else model
        for pt in point_sizes(kind,key):
            for scale in (1,2,3):
                f = path/f"{pt}pt@{scale}x.png"
                if combined: assert f.read_bytes()==(path/"drop"/f.name).read_bytes()
                with Image.open(f) as im:
                    assert im.size == (pt*scale,pt*scale),(f,im.size)
                    assert im.mode=="RGBA" and im.getchannel("A").getextrema()==(0,255),f
                count += 1
    required = ["pair.png","phone.png","contact-sheet.png"]
    if model: required.append("key.png")
    if clip or combined: required.extend(["hit.png","reduced.png"])
    for name in required:
        f = path/name
        with Image.open(f) as im:
            im.load()
            if name=="phone.png": assert im.width==390,path
            if name in ("key.png","hit.png","reduced.png"):
                assert im.mode=="RGBA" and im.getchannel("A").getbbox(),path
            if name=="contact-sheet.png": assert im.width >= 1200,path
        count += 1
    movie = path/"film.mp4"
    assert movie.stat().st_size > 1024,path
    n = check_movie(movie,record["frames" if combined else "film"]) if decode else 0
    return {"name":str(path.relative_to(MEDIA)),"frames":n,"images":count,"bytes":movie.stat().st_size}


def overview(report):
    sources = {"film.mp4":"chapters.json", "game-feel.mp4":"game-feel.json",
               "cities/all.mp4":"cities/all.json","pickClock/film.mp4":"pickClock/review.json",
               "framing/film.mp4":"framing/review.json","reward-fit/film.mp4":"reward-fit/review.json"}
    paths = [MEDIA,MEDIA/"cities",MEDIA/"pickClock",MEDIA/"framing",MEDIA/"reward-fit"]
    for group in ("cut","store","title","rivalry","weather","signatures","stage-fit","flow","lab","lab-rewards"):
        if (MEDIA/group/"review.json").exists():
            sources[group+"/film.mp4"] = group+"/review.json"
            paths.append(MEDIA/group)
    if (MEDIA/"simulator/captures.json").exists():
        paths.append(MEDIA/"simulator")
        frames = json.loads((MEDIA/"simulator/captures.json").read_text())["frames"]
        assert len(frames)>0
        for frame in frames:
            assert frame["cue"] in SHOTS and (MEDIA/"simulator"/frame["screenshot"]).is_file(),frame
        assert (MEDIA/"simulator/contact-sheet.png").exists()
    if (MEDIA/"platforms/review.json").exists():
        directory = MEDIA/"platforms"
        paths.append(directory)
        native = json.loads((directory/"review.json").read_text())
        data = json.loads((OUT/"motion-catalog.json").read_text())["cues"]
        # Preserve the scope of a previous completed lab. New catalog rows
        # must never inherit a capture or compatibility claim by proximity.
        covered = native["rig"].get("tracks")
        if covered is None:
            covered = {k for pose in native["poses"].values() for k in pose["primaryAndCompanion"]}
        assert set(covered)<=set(data)
        assert native["rig"]["matches"]==sum(len(TABLE) if data[k]["rig"]=="city" else 1 for k in covered)
        for key,entry in native["poses"].items():
            assert key in data and entry["cue"]==key and entry["meanRGBError"]<.4
            assert set(entry["captureHashes"])=={"ios","android"}
            ticks = [t for t in data[key]["impacts"] if t<=entry["tick"]]
            assert ticks==[e["tick"] for e in entry["hits"]]
            with Image.open(directory/entry["shotFile"]) as image:
                assert image.size==(1752,926)
        assert (directory/"contact-sheet.png").is_file()
        report["platforms"] = dict(poses=len(native["poses"]),primary=native["availablePrimaries"],
                                   compatible=native["rig"]["matches"])
    reels = {}
    for path,record in sources.items():
        info = json.loads((MEDIA/record).read_text())
        n = check_movie(MEDIA/path,info["film"])
        if "chapters" in info:
            chapters = info["chapters"]
            assert chapters[0]["start"]==0 and chapters[-1]["end"]==n
            assert all(a["end"] == b["start"] for a,b in zip(chapters,chapters[1:]))
        if path=="cut/film.mp4":
            from packing_notes import verify as check_packing
            check_packing(info)
            assert (MEDIA/"cut/index.md").is_file() and (MEDIA/"cut/index.html").is_file()
        elif path=="store/film.mp4":
            from store_reel import MOVIE, SCENES, SIZES, file_info, record
            directory = MEDIA/"store"
            assert n==1200 and len(chapters)==len(SCENES)==6
            assert info["bundleBytes"]==info["addedTriangles"]==0
            assert info["preview"]==file_info(MEDIA/path)
            assert (info["film"]["width"],info["film"]["height"])==MOVIE
            for source in info["inputs"]:
                assert file_info(OUT/source["file"])==source
            for scene,row in zip(SCENES,chapters,strict=True):
                for k,v in record(scene).items(): assert row[k]==v,(k,row[k],v)
                assert row["end"]-row["start"]==scene.length
                for still,size in zip(row["renders"],SIZES,strict=True):
                    png = directory/still["file"]
                    for k,v in file_info(png).items(): assert still[k]==v
                    assert still["meanVideoError"]<8
                    with Image.open(png) as art:
                        assert art.size==size and art.mode=="RGB"
            for name in ("index.html","index.md","contact-sheet.png","comparison.png","motion.png","cover.png"):
                assert (directory/name).is_file()
        elif path=="title/film.mp4":
            cues = catalog()
            assert info["costs"]==addition(["titleGauge"],["titleBeat","titleSet"])
            assert info["cue"]=="titleBeat" and info["propCue"]=="titleSet"
            assert n==90 and len(info["frames"])==n and info["firstContactFrame"]==23
            assert cues["titleBeat"]["impacts"]==[info["contact"]]==[228]
            assert cues["titleSet"]["impacts"]==[] and info["snow"]==384
            for key in ("titleBeat","titleSet"):
                assert cues[key]["duration"]==cues[key]["still"]==info["still"]==n*10
            assert all(min(x,y,1170-r,1512-b)>=24 for x,y,r,b in info["frames"])
            for name in ("reference","contact-sheet","lockup"):
                assert (MEDIA/"title"/(name+".png")).is_file()
        elif path=="rivalry/film.mp4":
            assert info["costs"]==duel_costs() and info["opponents"]==OPPONENT
            assert (MEDIA/"rivalry/grips.png").is_file() and (MEDIA/"rivalry/contact-sheet.png").is_file()
            assert all((MEDIA/"rivalry"/(beat+".png")).is_file() for beat in BEATS)
            names, clock, cues = [], 0, catalog()
            # The default opponent can be replaced by any avatar, including
            # the same player. Validate all 256 ordered tracks and clocks.
            for beat in BEATS:
                for left in OPPONENT:
                    hero = cues["duel"+beat+left]
                    assert hero["rig"]==left.lower()+"Avatar" and len(hero["impacts"])==1
                    for right in OPPONENT:
                        mate = cues["rival"+beat+right]
                        assert mate["rig"]==right.lower()+"Avatar" and not mate["impacts"]
                        assert all(mate[k]==hero[k] for k in ("duration","still","loop"))
            for row in info["matches"]:
                assert row["start"]==clock and row["contactFrame"]==(row["hit"]+9)//10
                assert len(row["names"])==2
                for name in row["names"]:
                    assert name in DUELS and cues[name]["impacts"]==[row["hit"]]
                    assert row["count"]*10==cues[name]["duration"]
                    assert not cues[DUELS[name][1]]["impacts"]
                    names.append(name)
                clock += row["count"]
            assert sorted(names)==sorted(DUELS) and clock==n
        elif path=="weather/film.mp4":
            assert info["costs"]==weather_costs()
            assert list(info["toys"])==["Snow","Rain","Heat","Cold"] and len(info["weather"])==4
            clock, cues = 0, catalog()
            for row in info["weather"]:
                kind = row["kind"]
                assert list(info["toys"][kind])==list(TABLE)
                assert (MEDIA/"weather"/(kind+"-toys.png")).is_file()
                assert (MEDIA/"weather"/(kind+".png")).is_file()
                assert row["first"]==clock and row["frames"]==len(row["ticks"])
                for who in ["City","Hero"]:
                    cue = cues["big"+kind+who]
                    assert cue["impacts"]==[row["hit"]]
                    assert row["ticks"][-1]==cue["duration"]
                assert row["ticks"].index(row["hit"])==row["stop"]
                assert row["ticks"].count(row["hit"])==24
                clock+=row["frames"]
            assert clock==n
        elif path=="signatures/film.mp4":
            assert info["costs"]==city_costs()
            names, clock, cues = [], 0, catalog()
            for scene in info["scenes"]:
                assert scene["start"]==clock and scene["switch"]==2*FPS
                assert [cues["scored"+k]["impacts"][0] for k in scene["keys"]]==scene["hits"]
                names.extend(scene["keys"])
                clock+=scene["frames"]
            assert clock==n and sorted(names)==sorted(CITIES)
        elif "scenes" in info:
            clock = 0
            cues = catalog()
            folder = (MEDIA/path).parent
            assert len(info["scenes"])==(4 if folder.name=="lab-rewards" else 12)
            for scene in info["scenes"]:
                assert scene["firstFrame"]==clock and scene["contactFrame"]<scene["frames"]
                assert (folder/(scene["scene"]+".png")).is_file()
                for take in scene["clips"]:
                    cue = cues[take["cue"]]
                    assert cue["impacts"]==[take["localImpact"]]
                    assert take["startTick"]+take["localImpact"]==take["hitTick"]
                    assert take["startTick"]+cue["duration"]==take["endTick"]<scene["frames"]*10
                    scene_ms = take["scheduleMs"]
                    elapsed = scene_ms + sum(length for t,length in scene["holdsMs"] if t<scene_ms)
                    at_start = take["marks"]=="start"
                    assert elapsed*3==take["startTick" if at_start else "hitTick"]*5
                    assert abs(take["sceneHitMs"]-scene_ms-(take["localImpact"]*5/3 if at_start else 0))<.001
                    assert abs(take["elapsedHitMs"]-take["hitTick"]*5/3)<.001
                clock+=scene["frames"]
            assert clock==n
        if "with70msHold" in info:
            for plain,paused in zip(info["impacts"],info["with70msHold"],strict=True):
                delta = 0 if plain["cue"]=="drop" else 42
                assert plain["localTick"]==paused["localTick"]
                assert all(plain[k]+delta==paused[k] for k in ("startTick","contactTick","endTick"))
        if path=="flow/film.mp4":
            root = MEDIA/"flow"
            shots = info["shots"]
            sources = json.loads((root/"sources.json").read_text())
            assert [row["source"] for row in shots]==list(range(1,9))
            clock = 0
            cues = catalog()
            for shot in shots:
                assert shot["start"]==clock and shot["frames"]==shot["liveFrames"]+info["holdFrames"]
                clock+=shot["frames"]
                name = shot["name"]
                src = sources[name]
                assert (root/(name+".png")).is_file()
                strip = root/(name+"-windows.png")
                assert hashlib.sha256(strip.read_bytes()).hexdigest()==src["windowsSHA256"]
                assert len(src["grid"])==len(src["indices"])==shot["liveFrames"]+1
                assert max(src["indices"])<len(src["pictureSeconds"]) and src["grid"][-1]==shot["freeze"]
                if name=="launch":
                    assert src["sampleRate"]==5 and src["pictureSeconds"][-1] is None
                else:
                    for i,tick in zip(src["indices"],src["grid"],strict=True):
                        assert abs(src["pictureSeconds"][i]-src["estimatedStartMs"]/1000-tick/600)<.06
                for actor in shot["actors"]:
                    c = cues[actor["cue"]]
                    assert actor["model"] in (TABLE if c["rig"]=="city" else [c["rig"]])
                    assert actor["contacts"]==[actor["startTick"]+v for v in c["impacts"]]
                    assert actor["endTick"]==actor["startTick"]+c["duration"]
            assert clock==n
            assert shots[3]["actors"][0]["contacts"]==[120]
            assert [a["contacts"][0] for a in shots[5]["actors"]]==[132,312]
            assert [a["startTick"] for a in shots[6]["actors"][1:]]==[i*36 for i in range(8)]
        if path=="stage-fit/film.mp4":
            assert info["studies"]==4*len(TABLE)+21 and n==600
            assert info["cameraCount"]==(info["studies"]+len(TABLE))*18
            assert info["current"]=="7cedf90"
            titles = json.loads((MEDIA/"stage-fit/headroom.json").read_text())
            assert len(titles["cases"])==9 and len(titles["pictures"])==3
            for case in titles["cases"]:
                assert min(case["horizontalGap"],case["swapGap"],case["edge"])>=10
                assert all(r["after"]>=8 for r in case["titles"].values())
            assert all(p["coveragePt2"][1]==0 for p in titles["pictures"])
            assert (MEDIA/"stage-fit/headroom.png").is_file()
            assert len(info["views"])==len(info["checks"])==6
            for row,check in zip(info["views"],info["checks"],strict=True):
                assert check["width"]==row["width"] and bool(check["option"])==row["compact"]
                assert abs(check["leftMetal"]-check["leftSkin"])<.65
                if row["compact"]:
                    assert min(row["gaps"].values())>=11 and check["leftMetal"]>=11
                    assert row["bounds"]["lineUp"]["required"]<=row["width"]-16
        if path=="reward-fit/film.mp4":
            seen = set()
            frames = 0
            for row in info["records"]:
                raw,fitted = row["views"]
                width = raw["width"]
                assert width==fitted["width"] and fitted["clearance"]>=5
                assert row["startFrame"]==frames
                frames+=row["frames"]
                assert (MEDIA/"reward-fit"/f'{row["cue"]}-{width}.png').is_file()
                if row["cue"]=="showInvite":
                    for view in row["views"]:
                        window = view["textWindow"]
                        assert window["alphaMin"]==255 and window["maxBackgroundRGB"]<128
                        assert window["inkGapPx"]>0 and window["advancePx"]<window["cellPx"]
                    assert (MEDIA/"reward-fit"/f"code-{width}.png").is_file()
                seen.add((row["cue"],width))
            assert len(seen)==3*6 and frames==n
        reels[path] = n
    files = [image for path in paths for image in path.glob("*.png")]
    for image in files:
        with Image.open(image) as png: png.load()
    report["overview"] = dict(reels=reels,images=len(files))
    summary = report["summary"]
    report["total"] = dict(movies=summary["movies"]+len(reels),frames=summary["frames"]+sum(reels.values()),
                           images=summary["images"]+len(files))
    for ext,field in (("mp4","movies"),("png","images")):
        found = sum(1 for f in MEDIA.rglob("*."+ext) if not f.name.startswith("."))
        assert found==report["total"][field],(field,found,report["total"][field])
    print("Including compilations",report["total"],flush=True)


def main(decode,complete):
    rows = []
    data = json.loads((OUT/"motion-catalog.json").read_text())
    takes = catalog()
    assert set(takes)==set(data["cues"])==set(SHOTS)
    assert set(SIGNATURES)<=set(takes)
    assert ["city"+k for k in list(CITIES)[:16]]==list(TABLE)[:16]
    assert list(CITIES)[16:]==["Cheyenne","Boston","Houston"]
    for name, take in takes.items():
        rig = take["rig"]
        model = "cityBuffalo" if rig=="city" else rig
        full = {**take,**data["cues"][name]}
        rows.append(inspect(MEDIA/name,full,model,decode=decode))
        if len(rows)%20==0: print(len(rows),"checked",flush=True)
    for stem in TITLES:
        folder = "stampModel" if stem=="stamp" else stem
        rows.append(inspect(MEDIA/folder,model=stem,decode=decode))
    rows.append(inspect(MEDIA/"coldGauge/readings",decode=decode))
    for model in TABLE:
        root = MEDIA/"cities"/model
        combined = inspect(root,model=model,decode=decode)
        shots = [inspect(root/name,{**takes[name],**data["cues"][name]},model,roster=True,
                         decode=decode) for name in ACTIONS]
        assert combined["frames"] == sum(s["frames"] for s in shots)
        rows.extend([combined,*shots])
        print(len(rows),model,"checked",flush=True)
    wave = json.loads((MEDIA/"lineUp/eight.json").read_text())
    assert wave["startTicks"] == [36*i for i in range(8)]
    stagger = check_movie(MEDIA/"lineUp/eight.mp4",wave["film"]) if decode else 0
    groups = len(takes)+len(TITLES)+1+len(TABLE)*(len(ACTIONS)+1)
    assert len(rows)==len(set(r["name"] for r in rows))==groups
    gauge = MEDIA/"coldGauge/readings"
    levels = json.loads((gauge/"review.json").read_text())["updated"]
    assert [s["fill"] for s in levels]==[0,.1,.25,.5,.73,1]
    for level in levels:
        folder = gauge/f'{round(level["fill"]*100):03d}'
        for size in SIZES["gauge"]:
            for scale in (1,2,3):
                with Image.open(folder/f"{size}pt@{scale}x.png") as image:
                    assert image.size == (size*scale,)*2
                    assert image.mode=="RGBA" and image.getchannel("A").getextrema()==(0,255)
        with Image.open(folder/"key.png") as image:
            assert image.mode=="RGBA" and image.getchannel("A").getbbox()
    for f in ("lineUp/eight.png","lineUp/eight-phone.png","inviteTicket/code-fit.png","inviteTicket/code-phone.png"):
        with Image.open(MEDIA/f) as image: image.load()
    summary = dict(movies=len(rows)+1,frames=sum(r["frames"] for r in rows)+stagger,
                   images=sum(r["images"] for r in rows)+len(levels)*(1+3*len(SIZES["gauge"]))+4,models=len(list(OUT.glob("*.cast"))),
                   motionFiles=len(takes),cityCombinations=len(TABLE)*len(ACTIONS))
    print(summary,flush=True)
    if decode:
        target = MEDIA/"verified.json"
        artifacts = {p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(OUT.iterdir())
                     if p.suffix in (".cast",".cue",".webp",".json")}
        report = dict(summary=summary,assets=artifacts,films=rows,eightSlots=wave)
        if complete: overview(report)
        target.write_text(json.dumps(report,indent=2,sort_keys=True)+"\n")


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    mode = p.add_mutually_exclusive_group()
    mode.add_argument("--stills-only",action="store_true")
    mode.add_argument("--complete",action="store_true",help="Include the finished review reels")
    args = p.parse_args()
    main(not args.stills_only,args.complete)
