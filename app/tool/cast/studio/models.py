"""Photograph and turn each actual CST1 beside its shipped transparent still."""
import argparse
import json
from PIL import Image, ImageDraw

from review import (OUT, MEDIA, BG, MUTED, MINT, LINE, SIZE, Shot,
                    PORTRAITS, baseline, bounds, encode, render, header, point_sizes, text)
from catalogue import PIECES, catalogue

TITLES = {
    "stamp": "League stamp", "crown": "Winner’s crown", "snowPuff": "Fresh powder",
    **{name.lower()+"Avatar":name for name in PORTRAITS},
    "coldGauge":"Cold gauge", "titleGauge":"Title lettering",
    "snowDump":"Snow dump", "rainBurst":"Rain burst", "heatShimmer":"Heat shimmer", "coldSnap":"Cold snap",
    "weekTrophy":"Week won", "seasonTrophy":"Season champion",
    "snowBadge":"Biggest snow", "upsetBadge":"Biggest upset",
    "lineupBadge":"Perfect lineup", "inviteTicket":"Invite ticket",
}
AVATARS = [name.lower()+"Avatar" for name in PORTRAITS]


def review_model(model):
    info = catalogue()["pieces"].get(model,dict(center=.5,foot=.91,scale=.371,pitch=0))
    if model == "dropAvatar":
        info["scale"] = .303
    updated = model not in PIECES
    shot = Shot(TITLES[model],"idle",**info)
    path = MEDIA/("stampModel" if model == "stamp" else model)
    path.mkdir(parents=True,exist_ok=True)
    spin = {"SPIN":1,"START":0,"STUDY":0}
    poses = list(render(model,shot,range(8),1240,alpha=True,summary=path/"mesh.json",extra=spin))
    meta = json.loads((path/"mesh.json").read_text())
    sheet = Image.new("RGB",(1360,1040),BG)
    draw = header(sheet, shot.title, model, f'{meta["triangles"]:,} triangles')
    for i,im in enumerate(poses):
        bounds(im, (model,i*45))
        x,y = 22+(i%4)*330,165+(i//4)*421
        art = im.resize((325,325),Image.Resampling.LANCZOS)
        sheet.paste(art,(x,y),art)
        text(draw,(x+162,y+364),f"{i*45}°",30,MINT if i==0 else MUTED,True,"mm")
    sheet.save(path/"contact-sheet.png",optimize=True)
    poses[0].save(path/"key.png",optimize=True)
    group = "avatar" if model in AVATARS else "gauge" if model.endswith("Gauge") else "prize"
    for pt in point_sizes(group, model):
        for m in (1,2,3):
            dest = path/f"{pt}pt@{m}x.png"
            poses[0].resize((pt*m,)*2,Image.Resampling.LANCZOS).save(dest,optimize=True)
            with Image.open(dest) as cut:
                assert cut.mode == "RGBA" and cut.getchannel("A").getextrema() == (0,255)
    cast = OUT/(model+".cast")
    thumb = OUT/(model+".webp")
    static = Image.open(thumb).convert("RGBA").resize((540,540),Image.Resampling.LANCZOS)
    meta.update(camera=info,bytes=cast.stat().st_size,stillBytes=thumb.stat().st_size)
    if updated:
        original = baseline(model)/(model+".cast")
        meta.update(originalBytes=original.stat().st_size,netBytes=meta["bytes"]-original.stat().st_size)
    count = 120
    def frames():
        frame = Image.new("RGB",SIZE,BG)
        draw = header(frame,shot.title,model,"360°   /   2 s")
        draw.line((585,186,585,786),LINE,2)
        text(draw,(292,211),"Original" if updated else "Fallback",36,MUTED,True,"mm")
        text(draw,(877,211),"Updated" if updated else "3D model",36,MINT,True,"mm")
        text(draw,(50,900),f'{meta["triangles"]:,} triangles',32,MUTED)
        cost = f'{meta["netBytes"]:+,}' if updated else f'{meta["bytes"]+meta["stillBytes"]:,}'
        text(draw,(1120,900),cost+" bytes",32,MINT,True,"rm")
        old = (render(model,shot,range(count),720,alpha=True,extra=spin,folder=baseline(model))
               if updated else [static]*count)
        new = render(model,shot,range(count),720,alpha=True,extra=spin)
        for i,(prior,im) in enumerate(zip(old,new,strict=True)):
            bounds(im,(model,i))
            canvas = frame.copy()
            before = prior.resize((540,540),Image.Resampling.LANCZOS)
            canvas.paste(before,(22,228),before)
            art = im.resize((540,540),Image.Resampling.LANCZOS)
            canvas.paste(art,(607,228),art)
            if i == 11:
                canvas.save(path/"pair.png",optimize=True)
                canvas.resize((390,320),Image.Resampling.LANCZOS).save(path/"phone.png")
            yield canvas
    meta["film"] = encode(path/"film.mp4",frames())
    (path/"review.json").write_text(json.dumps(meta,indent=2,sort_keys=True)+"\n")
    print(model,meta["triangles"],meta["bytes"],meta["stillBytes"],flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("actors",nargs="*")
    args = parser.parse_args()
    for name in (AVATARS if args.actors == ["avatars"] else args.actors or PIECES):
        review_model(name)
