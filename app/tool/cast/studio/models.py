"""Photograph and turn each actual CST1 beside its shipped transparent still."""
import argparse
import json
from PIL import Image, ImageDraw

from review import (OUT, MEDIA, BG, MUTED, MINT, LINE, SIZE, FPS, SIZES, Shot,
                    bounds, encode, render, header, text)
from catalogue import PIECES, catalogue

TITLES = {
    "stamp": "League stamp", "crown": "Winner’s crown", "snowPuff": "Fresh powder",
}


def review_model(model):
    info = catalogue()["pieces"][model]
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
    for pt in SIZES["prize"]:
        for m in (1,3):
            dest = path/f"{pt}pt@{m}x.png"
            poses[0].resize((pt*m,)*2,Image.Resampling.LANCZOS).save(dest,optimize=True)
            with Image.open(dest) as cut:
                assert cut.mode == "RGBA" and cut.getchannel("A").getextrema() == (0,255)
    cast = OUT/(model+".cast")
    thumb = OUT/(model+".webp")
    static = Image.open(thumb).convert("RGBA").resize((540,540),Image.Resampling.LANCZOS)
    meta.update(camera=info,bytes=cast.stat().st_size,stillBytes=thumb.stat().st_size)
    count = 120
    def frames():
        frame = Image.new("RGB",SIZE,BG)
        draw = header(frame,shot.title,model,"360°   /   2 s")
        draw.line((585,186,585,786),LINE,2)
        text(draw,(292,211),"Fallback",36,MUTED,True,"mm")
        text(draw,(877,211),"3D model",36,MINT,True,"mm")
        frame.paste(static,(22,228),static)
        text(draw,(50,900),f'{meta["triangles"]:,} triangles',32,MUTED)
        text(draw,(1120,900),f'{meta["bytes"]+meta["stillBytes"]:,} bytes',32,MINT,True,"rm")
        for i,im in enumerate(render(model,shot,range(count),720,alpha=True,extra=spin)):
            bounds(im,(model,i))
            canvas = frame.copy()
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
    for name in args.actors or PIECES:
        review_model(name)
