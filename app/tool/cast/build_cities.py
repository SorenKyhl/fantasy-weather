"""Build the small city cast and its three transparent row sizes locally.

Run from app/ with tool/cast/build.sh cities, league or cityNewOrleans.
The Metal offscreen pass draws the actual compressed asset before sampling
the opaque silhouette. Only the small packages and WebP files ship.
"""
from __future__ import annotations

import argparse
import io
import os
from pathlib import Path
import subprocess as sp

from PIL import Image, ImageDraw, ImageFont

from city_catalog import TABLE, names, slug

ROOT = Path(__file__).resolve().parents[2]
WORK = ROOT / ".cache/cast/city-objects"
OUT = Path(os.getenv("CAST_OUTPUT", ROOT/"assets/cast"))
MEDIA = Path(os.getenv("CAST_MEDIA", Path.home()/"orchestrate/fantasy-weather/media/cast"))/"city-objects"
SIZES = (96, 44, 28)
PLATE = 1152
NAVY = "#0F1522"
# Match the city fallback rectangle in CastAnchor.swift. The list plates
# and the motion review must agree on how much room an object has.
CAMERA = {"CENTER": ".5", "FOOT": ".934", "SCALE": ".433", "PITCH": "5", "ANGLE": "0"}


def run(*cmd, **kwargs):
    sp.run(list(map(str, cmd)), cwd=ROOT, check=True, **kwargs)


def build(names):
    run("xcrun", "swiftc", "-O", "-late", "tool/pack-astc.swift", "tool/cast/Pack.swift",
        "-o", WORK/"pack")
    modules = ("GlobeMath", "CastAnimation", "CastMotion", "CastGrip", "CastInteraction",
               "CastChoreography", "CastPose", "CastMesh", "CastAsset", "CastRenderer")
    run("xcrun", "swiftc", "-O", "tool/cast/Studio.swift",
        *(f"ios/Runner/{m}.swift" for m in modules), "-o", WORK/"studio")
    run(os.getenv("BLENDER", "blender"), "-b", "--factory-startup", "--disable-autoexec", "-t", 4,
        "--python-exit-code", 1, "--python", ROOT/"tool/cast/blender_build.py", "--", "cities", WORK, *names)
    for name in names:
        run(WORK/"pack", WORK/name, OUT/(name+".cast"))
        render(name)


def path(name, pt):
    return OUT/(name + ("" if pt == 96 else "-"+str(pt)) + ".webp")


def render(name):
    dst = WORK/name/"plate.rgba"
    run(WORK/"studio", OUT/(name+".cast"), dst,
        env={**os.environ, **CAMERA, "SIZE": str(PLATE), "OPAQUE_CUTOUT": "1", "FRAMES": "1",
             "SPIN": "1", "START": "0", "CLIP": "wave", "ACTION": ""})
    plate = Image.frombytes("RGBA", (PLATE, PLATE), dst.read_bytes())
    # The small plates use a little more of the square. Only the 96 pt
    # plate is used as the thermally reduced, exact-anchor fallback.
    # A deep shape projects farther at the lower edge than its center
    # plane suggests. Keep two pixels of clear space even on the 84px icon.
    left, top, right, bottom = plate.getchannel('A').getbbox()
    gap = min(left, top, PLATE-right, PLATE-bottom)
    for pt, inset in zip(SIZES, (0, 10, 17)):
        inset = max(0, min(inset, gap-round(2*PLATE/(pt*3))))
        raster = plate.crop((inset, inset, PLATE-inset, PLATE-inset))
        raster = raster.resize((pt*3, pt*3), Image.Resampling.LANCZOS)
        alpha = raster.getchannel('A')
        x, y, w, h = alpha.point(lambda a: 255 if a > 16 else 0).getbbox()
        assert x >= 1 and y >= 1 and w < pt*3 and h < pt*3, (name, pt, "clipped")
        buffer = io.BytesIO()
        raster.save(buffer, "WEBP", quality=94, alpha_quality=100, method=6)
        with Image.open(buffer) as check:
            assert check.getchannel('A').tobytes() == alpha.tobytes(), name
        path(name, pt).write_bytes(buffer.getvalue())


def font(points, heavy=False):
    f = ImageFont.truetype(str(ROOT/"assets/fonts"/("Nunito.ttf" if heavy else "Inter.ttf")), points)
    for name in (b'Black', b'Bold') if heavy else (b'SemiBold', b'Medium'):
        if name in f.get_variation_names():
            f.set_variation_by_name(name)
            break
    return f


def sheet(items):
    # These are production WebPs at literal one-point-per-pixel display
    # sizes. Publish small PNGs alongside so the same silhouettes can be
    # reviewed on a phone without scaling the entire sheet to phone width.
    margin, gap, tile, row = 36, 22, 280, 147
    width = margin*2+tile*4+gap*3
    h = 128+((len(items)+3)//4)*row+25
    img = Image.new("RGB", (width, h), NAVY)
    draw = ImageDraw.Draw(img)
    title, medium, small = font(35, True), font(18, True), font(14)
    draw.text((margin, 23), "City objects", font=title, fill="white")
    draw.text((width-margin, 48), f"{len(items)} cities   /   Metal   /   1×", font=small,
              fill="#3BE6D2", anchor="rs")
    centers = (53, 161, 237)
    for col in range(4):
        x = margin+col*(tile+gap)
        for pos, pt in zip(centers, SIZES):
            draw.text((x+pos, 96), f"{pt} pt", font=small, fill="#A4B3C8", anchor="mm")
    for i, name in enumerate(items):
        city = TABLE[name][0]
        x, y = margin+(i%4)*(tile+gap), 121+(i//4)*row
        draw.line((x, y, x+tile-1, y), fill="#263244")
        draw.text((x+5, y+13), city, font=medium, fill="#F5F8FF")
        for pt, center in zip(SIZES, centers):
            src = Image.open(path(name, pt))
            assert src.size == (pt*3, pt*3) and src.mode == "RGBA"
            crop = src.resize((pt, pt), Image.Resampling.LANCZOS)
            img.paste(crop, (x+center-pt//2, y+88-pt//2), crop)
            dest = MEDIA/str(pt)
            dest.mkdir(exist_ok=True)
            crop.save(dest/(slug(city)+".png"), optimize=True)
    img.save(MEDIA/"proof.png", optimize=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("group", default=["cities"], nargs="*")
    parser.add_argument("--proof-only", action="store_true")
    args = parser.parse_args()
    os.chdir(ROOT)
    for folder in (WORK, MEDIA, OUT):
        folder.mkdir(parents=True, exist_ok=True)
    chosen = list(dict.fromkeys(name for key in args.group for name in names(key)))
    if not args.proof_only:
        build(chosen)
    ready = [key for key in TABLE if (OUT/(key+".cast")).is_file() and
             all(path(key, size).is_file() for size in SIZES)]
    if ready:
        sheet(ready)
    print(f"{len(ready)} cities and {3*len(ready)} transparent WebPs")


if __name__ == "__main__":
    main()
