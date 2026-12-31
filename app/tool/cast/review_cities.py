"""Check all six-second city idles in the production renderer.

Run after tool/cast/build.sh cities. No network access. Output is local
review media only. Requires the same Python environment, Metal and ffmpeg.
"""

from contextlib import ExitStack, contextmanager
import os
import shutil
from pathlib import Path
import subprocess as sp
from tempfile import TemporaryDirectory

import numpy as np
from PIL import Image, ImageDraw

from build_cities import CAMERA, MEDIA, NAVY, OUT, ROOT, SIZES, WORK, font, path, run
from city_catalog import TABLE, alphabetic

FPS = 60
FRAMES = FPS*6
SIDE = 480
W, H = 1080, 1200


def size_strip(items, dest):
    # One CSS point to three source pixels. Paste the actual shipped WebPs.
    label, name = font(39), font(52, True)
    img = Image.new("RGB", (280*3, (40+143*len(items))*3), NAVY)
    draw = ImageDraw.Draw(img)
    centers = (54, 163, 238)
    for x, pt in zip(centers, SIZES):
        draw.text((x*3, 19*3), f"{pt} pt", anchor="mm", font=label, fill="#A4B3C8")
    for i, actor in enumerate(items):
        y = 39+i*143
        draw.line((0, y*3, 840, y*3), width=3, fill="#263244")
        draw.text((15, (y+21)*3), TABLE[actor][0], font=name, anchor="lm", fill="white")
        for x, pt in zip(centers, SIZES):
            with Image.open(path(actor, pt)) as icon:
                img.paste(icon, (3*(x-pt//2), 3*(y+85-pt//2)), icon)
    img.save(dest, optimize=True)


def phone_rows(items):
    directory = MEDIA/"rows"
    directory.mkdir(exist_ok=True, parents=True)
    for first in range(0, len(items), 4):
        size_strip(items[first:first+4], directory/f"{first//4+1:02d}.png")
    size_strip(["cityCheyenne", "cityBillings", "cityLouisville"], MEDIA/"western.png")


@contextmanager
def movie(name, width, height, quality=17):
    # Publish only a complete, seekable file.
    dest = WORK/(name+".mp4")
    cmd = ["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24",
           "-s", f"{width}x{height}", "-r", str(FPS), "-i", "pipe:0", "-an", "-c:v", "libx264",
           "-threads", "4", "-preset", "veryfast", "-crf", str(quality), "-pix_fmt", "yuv420p",
           "-movflags", "+faststart", str(dest)]
    with sp.Popen(cmd, stdin=sp.PIPE) as video:
        yield video.stdin
    if video.returncode:
        raise sp.CalledProcessError(video.returncode, cmd)
    shutil.copyfile(dest, MEDIA/dest.name)


def solo(raw, name):
    # Use the same frames as the 72-city review.
    with raw.open("rb") as source, movie(name, SIDE, SIDE, quality=15) as video:
        for i in range(FRAMES):
            art = Image.frombytes("RGBA", (SIDE, SIDE), source.read(SIDE*SIDE*4))
            frame = Image.new("RGB", art.size, NAVY)
            frame.paste(art, mask=art)
            if i == 0:
                frame.save(MEDIA/(name+".png"), optimize=True)
            video.write(frame.tobytes())


def sample(model, dst):
    # Include the loop endpoint in the audit only. The next page starts
    # after 360 frames, so the first pose is never shown twice.
    run(WORK/"studio", OUT/(model+".cast"), dst, env={
        **os.environ, **CAMERA, "SIZE": str(SIDE), "FRAMES": str(FRAMES+1), "FPS": str(FPS),
        "SPIN": "0", "START": "0", "STUDY": "0", "CLIP": "wave",
        "OPAQUE_CUTOUT": "1", "ACTION": "", "CYCLE": "0", "GLIMMER": "0"})
    frames = np.memmap(dst, dtype=np.uint8, mode="r", shape=(FRAMES+1, SIDE, SIDE, 4))
    assert np.array_equal(frames[0], frames[-1]), (model, "open loop")
    assert not np.array_equal(frames[0], frames[FPS]), (model, "no motion")
    a = frames[..., 3]
    assert not (a[:, :2].any() or a[:, -2:].any() or a[:, :, :2].any() or a[:, :, -2:].any()), (
        model, "cropped in motion")
    assert a.any(axis=(1, 2)).all(), (model, "blank frame")


def labels(items):
    backdrop = Image.new("RGB", (W, H), NAVY)
    draw = ImageDraw.Draw(backdrop)
    text = font(39, True)
    for i, actor in enumerate(items):
        x, y = 180+360*(i%3), 347+400*(i//3)
        city = TABLE[actor][0]
        assert draw.textlength(city, font=text) < 350
        draw.text((x, y), city, anchor="mm", font=text, fill="#F5F8FF")
    return backdrop


def reel(items):
    # Bound the working set to one page. The raw files never enter the app.
    with movie("idles", W, H) as video:
        for first in range(0, len(items), 9):
            group = items[first:first+9]
            backdrop = labels(group)
            with TemporaryDirectory(dir=WORK) as tmp, ExitStack() as stack:
                sources = []
                for actor in group:
                    raw = Path(tmp)/(actor+".raw")
                    sample(actor, raw)
                    if actor == "cityCheyenne":
                        solo(raw, "cheyenne")
                    sources.append(stack.enter_context(raw.open("rb")))
                print("Checked", first+len(sources), "idles", flush=True)
                for index in range(FRAMES):
                    frame = backdrop.copy()
                    for i, src in enumerate(sources):
                        art = Image.frombytes("RGBA", (SIDE, SIDE), src.read(SIDE*SIDE*4))
                        icon = art.resize((312, 312), Image.Resampling.LANCZOS)
                        frame.paste(icon, (24+360*(i%3), 11+400*(i//3)), icon)
                    if index == first == 0:
                        frame.save(MEDIA/"idles.png", optimize=True)
                    video.write(frame.tobytes())


if __name__ == "__main__":
    os.chdir(ROOT)
    assert (WORK/"studio").is_file(), "First run tool/cast/build.sh cities"
    phone_rows(alphabetic())
    reel(list(TABLE))
