"""Six local store art studies, two resolutions and an exact twenty-second silent cut."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess as sp

import numpy as np
from PIL import Image, ImageDraw
from review import BG, FPS, MEDIA, MINT, MUTED, OUT, PAPER, WORK, encode, text
from store_scenes import SCENES, shots, record
from winter import FINE, ease

DRAFTS = WORK/"store-drafts"
MOVIE = 1080,2340
SIZES = ((1290,2796),(1320,2868))
BLEND = 6
# Leave an isolated CAST_MEDIA run inside its own output tree.
STORE = Path(os.getenv("CAST_STORE",MEDIA.parent/"store" if os.getenv("CAST_MEDIA")
                       else MEDIA.parents[1]/"store"))


def file_info(path):
    return dict(file=path.name,bytes=path.stat().st_size,sha256=hashlib.sha256(path.read_bytes()).hexdigest())


def wipe(a,b,i):
    """Twelve frames of moving ice. Both scenes advance under the wipe."""
    w,h = a.size
    y,x = np.ogrid[:h,:w]
    f = ease(-1,2*BLEND,i)
    k = w*(1.592*f-.296)-x-(h/2-y)*.153
    pic = Image.composite(b,a,Image.fromarray(np.clip(5*k+128,0,255).astype("uint8")))
    for width,tone,peak in ((.092,"#19dec8",150),(.022,"#abfffa",251),(.006,"#ffffff",255)):
        m = np.clip(1-abs(k)/(width*w),0,1)**2
        pic.paste(tone,(0,0,w,h),Image.fromarray((m*peak).astype("uint8")))
    return pic


def timeline():
    last = []
    for j,scene in enumerate(SCENES):
        print("Cut",scene.slug,scene.length,flush=True)
        head = BLEND if j>0 else 0
        tail = BLEND if j<len(SCENES)-1 else 0
        outgoing = []
        cells = range(-head,scene.length+tail)
        for i,pic in zip(cells,shots(scene,cells,MOVIE,1.194),strict=True):
            if last and i<BLEND:
                yield wipe(last[i+BLEND],pic,i+BLEND)
            elif tail and i>=scene.length-BLEND:
                outgoing.append(pic)
            else:
                yield pic
        assert len(outgoing)==tail*2
        last = outgoing


def posters(dest):
    for scene in SCENES:
        for w,h in SIZES:
            path = dest/f"{scene.slug}-{w}x{h}.png"
            p, = shots(scene,[scene.moment],(w,h),1.47)
            p.save(path)
            print(path.name,path.stat().st_size,flush=True)


def filmed(movie,indices,size):
    """Decode from the actual H.264 stream and compare against the print renders."""
    w,h = size
    choose = "+".join(f"eq(n\\,{n})" for n in indices)
    cmd = ["ffmpeg","-v","error","-xerror","-threads","3","-i",str(movie),"-vf",
           f"select='{choose}',scale={w}:{h}:flags=lanczos","-fps_mode","passthrough",
           "-f","rawvideo","-pix_fmt","rgb24","pipe:1"]
    count = w*h*3
    with sp.Popen(cmd,stdout=sp.PIPE) as child:
        for i in indices:
            buf = child.stdout.read(count)
            assert len(buf)==count,(i,len(buf))
            yield Image.frombytes("RGB",size,buf)
        assert not child.stdout.read(1)
        assert child.wait()==0


def compare(dest,rows):
    a = Image.new("RGB",(3*468,2*1014),BG)
    b = Image.new("RGB",(3*736+88,2*873+189),BG)
    d = ImageDraw.Draw(b)
    text(d,(45,60),"FANTASY SNOWFALL    /    STORE DRAFTS",33,MINT,True)
    text(d,(43,136),"Poster and decoded video",66,PAPER,True)
    text(d,(b.width-50,119),"Left   1290 × 2796      /      Right   H.264 at 60 fps",34,MUTED,anchor="rm")
    frames = [r["start"]+r["posterFrame"] for r in rows]
    for i,(row,video) in enumerate(zip(rows,filmed(dest/"film.mp4",frames,(540,1170)),strict=True)):
        row["renders"] = []
        l,t = 46+736*(i%3),205+873*(i//3)
        for w,h in SIZES:
            path = dest/f"{row['name']}-{w}x{h}.png"
            with Image.open(path) as art:
                assert art.mode=="RGB" and art.size==(w,h)
                sample = art.resize(video.size,FINE)
                err = abs(np.asarray(sample,dtype="f")-np.asarray(video,dtype="f")).mean()
                row["renders"].append(dict(**file_info(path),width=w,height=h,meanVideoError=round(float(err),4)))
                print("Poster vs MP4",path.name,round(float(err),3),flush=True)
                if w==1290:
                    a.paste(art.resize((468,1014),FINE),((i%3)*468,(i//3)*1014))
                    b.paste(art.resize((353,765),FINE),(l,t))
                    if i==0: art.resize(MOVIE,FINE).save(dest/"cover.png")
        b.paste(video.resize((353,765),FINE),(l+359,t))
        text(d,(l,t+804),row["title"],34,PAPER,True)
        text(d,(l+709,t+804),f"{frames[i]/FPS:.2f} s",31,MINT,anchor="rm")
    a.save(dest/"contact-sheet.png")
    b.save(dest/"comparison.png")
    strip = Image.new("RGB",(6*268,6*578),BG)
    points = [r["start"]+round((r["frames"]-1)*f) for r in rows for f in (.04,.19,.34,.515,.707,.93)]
    for i,cell in enumerate(filmed(dest/"film.mp4",points,(264,572))):
        strip.paste(cell,(268*(i%6)+2,578*(i//6)+3))
    strip.save(dest/"motion.png")


def index(dest):
    rows = []
    clock = 0
    for scene in SCENES:
        rows.append(dict(start=clock,end=clock+scene.length,**record(scene)))
        clock += scene.length
    assert clock==FPS*20
    movie = dest/"film.mp4"
    streams = json.loads(sp.check_output(["ffprobe","-v","error","-count_frames","-show_entries",
           "stream=codec_name,codec_type,width,height,nb_frames,nb_read_frames,r_frame_rate,duration",
           "-of","json",movie]))["streams"]
    track, = streams
    assert track["codec_name"]=="h264" and track["r_frame_rate"]=="60/1"
    assert int(track["nb_frames"])==int(track["nb_read_frames"])==clock
    assert float(track["duration"])==20 and (track["width"],track["height"])==MOVIE
    compare(dest,rows)
    render_set = {p[k] for r in rows for p in r["parts"] for k in ("model","prop") if k in p}
    take_set = {k for r in rows for p in r["parts"] for k in p["tracks"]}
    files = [OUT/(s+".cast") for s in sorted(render_set)]+[OUT/("motion-"+s+".cue") for s in sorted(take_set)]
    files.append(OUT/"motion-catalog.json")
    report = dict(film=track,preview=file_info(movie),chapters=rows,
                  inputs=[file_info(p) for p in files],bundleBytes=0,addedTriangles=0)
    (dest/"review.json").write_text(json.dumps(report,indent=2,sort_keys=True)+"\n")
    print(len(render_set),"models",len(take_set),"tracks",flush=True)
    return report


def notes(dest,report):
    rows = report["chapters"]
    size = sum(a["bytes"] for row in rows for a in row["renders"])
    preview = report["preview"]["bytes"]
    title = "Fantasy Snowfall · Store art drafts"
    text = [f"# {title}","",
            "Local review only. These are staged renders of the game models for creative review. "
            "They include illustrated sets and typesetting. No store submission or upload.",
            "", "[Browse all sizes](index.html) · [20 s silent cut](film.mp4) · [All posters](contact-sheet.png) · "
            "[Poster and decoded frame](comparison.png) · [36 video samples](motion.png) · [Shot records](review.json)",
            "", "Each poster is rendered at the exact time of the corresponding frame in the cut. "
            "The letter sample on the ticket reads INVITE. It contains no league code.",
            "", "| Start | Shot | Film frame | 1290 × 2796 | 1320 × 2868 | Triangles |", "|---:|---|---:|---:|---:|---:|"]
    cards = []
    for i,row in enumerate(rows):
        pngs = row["renders"]
        m = [f"[{p['bytes']:,} B]({p['file']})" for p in pngs]
        t = row["start"]/FPS
        text.append(f'| {t:g} s | {row["title"]} | {row["start"]+row["posterFrame"]} | {m[0]} | {m[1]} | '
                    f'{row["triangles"]:,} |')
        thumb = row["name"]+"-proof.png"
        with Image.open(dest/pngs[0]["file"]) as photo:
            photo.resize((430,932),FINE).save(dest/thumb)
        cards.append(f"""<article id="{row['name']}">
  <a href="{pngs[0]['file']}"><img src="{thumb}" alt="{row['title']}" width="430" height="932" loading="lazy"></a>
  <h2><small>0{i+1}</small> {row['title']}</h2>
  <nav aria-label="Poster {i+1} sizes">
    <a href="{pngs[0]['file']}">1290 × 2796</a>
    <a href="{pngs[1]['file']}">1320 × 2868</a>
  </nav>
</article>""")
    text.extend(["","## Local cost","",
                 f"The 12 full PNGs use {size:,} B. The 1080 × 2340 silent H.264 uses {preview:,} B "
                 "at 60 fps for 1,200 frames. Both stay outside the bundle. Added app bytes and triangles are zero.",
                 "", "Triangle totals above count each model and its partner once per slot in the composition. "
                 "The film schedules independent actors and composites their Metal plates. "
                 "Those totals are art counts and cannot predict runtime frame rates.",
                 "", "## Cast and sources","",
                 "Each shot uses the existing CST1 assets and cue pairs from motion-catalog.json. "
                 "The scenery, globe grid, snow, spotlights, foil and transitions were made locally. "
                 "Type uses Nunito from assets/fonts under the SIL Open Font License 1.1. "
                 "Team sizes and the scoring premise follow the in-app scoring page. "
                 "All video frame numbers are zero-based.",""])
    for row in rows:
        text.append(f"### {row['title']}\n")
        for p in row["parts"]:
            l = f"- {p['model']} · {p['cue']} at {p['sample']:.3f} s · {p['triangles']:,} triangles"
            if p.get("prop"): l += f" and {p['prop']} · {p['propCue']} · {p['propTriangles']:,} triangles"
            if len(p["sequence"])>1: l += ". Preview order is " + " → ".join(p["sequence"])
            text.append(l)
        text.append("")
    (dest/"index.md").write_text("\n".join(text))
    template = Path(__file__).with_name("store.html").read_text()
    (dest/"index.html").write_text(template.replace("<!-- CARDS -->","\n".join(cards)))


def publish(dest,report):
    files = ["film.mp4","review.json","index.html","index.md","cover.png","comparison.png",
             "motion.png","contact-sheet.png"]
    for row in report["chapters"]:
        files.append(row["name"]+"-proof.png")
        files.extend([p["file"] for p in row["renders"]])
    assert len(files)==len(set(files))
    for target in (STORE,MEDIA/"store"):
        target.mkdir(parents=True,exist_ok=True)
        for name in files:
            a,b = dest/name,target/name
            if a.resolve()!=b.resolve():
                shutil.copy2(a,b)
                assert file_info(a)==file_info(b)
        print(target,len(files),"files",sum((target/f).stat().st_size for f in files),"bytes")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--review-only",action="store_true",help="Leave the render in the work directory")
    parser.add_argument("--index-only",action="store_true",help="Use the existing verified cut and posters")
    args = parser.parse_args()
    DRAFTS.mkdir(exist_ok=True,parents=True)
    if args.index_only:
        previous = json.loads((DRAFTS/"review.json").read_text())
        for item in previous["inputs"]:
            assert file_info(OUT/item["file"])==item, "Re-render after changing any source assets"
    else:
        posters(DRAFTS)
        encode(DRAFTS/"film.mp4",timeline(),MOVIE)
    report = index(DRAFTS)
    notes(DRAFTS,report)
    if not args.review_only:
        publish(DRAFTS,report)


if __name__=="__main__":
    main()
