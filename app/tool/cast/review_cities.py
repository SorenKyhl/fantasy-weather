"""Check all six-second city idles in the production renderer.

Run after tool/cast/build.sh cities. No network access. Output is local
review media only. Requires the same Python environment, Metal and ffmpeg.
"""

from contextlib import ExitStack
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


def phone_rows(items):
    # Each strip maps one CSS point to three source pixels on iPhone.
    # The list art here is the shipped WebP, without any resampling.
    directory = MEDIA/"rows"
    directory.mkdir(exist_ok=True, parents=True)
    label, name = font(39), font(52, True)
    for first in range(0, len(items), 4):
        img = Image.new("RGB", (280*3, 612*3), NAVY)
        draw = ImageDraw.Draw(img)
        centers = (54, 163, 238)
        for x, pt in zip(centers, SIZES):
            draw.text((x*3, 19*3), f"{pt} pt", anchor="mm", font=label, fill="#A4B3C8")
        for i, actor in enumerate(items[first:first+4]):
            y = 39+i*143
            draw.line((0, y*3, 840, y*3), width=3, fill="#263244")
            draw.text((15, (y+21)*3), TABLE[actor][0], font=name, anchor="lm", fill="white")
            for x, pt in zip(centers, SIZES):
                with Image.open(path(actor, pt)) as icon:
                    img.paste(icon, (3*(x-pt//2), 3*(y+85-pt//2)), icon)
        img.save(directory/f"{first//4+1:02d}.png", optimize=True)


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
    cmd = ["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24",
           "-s", f"{W}x{H}", "-r", str(FPS), "-i", "pipe:0", "-an", "-c:v", "libx264",
           "-threads", "4", "-preset", "veryfast", "-crf", "17", "-pix_fmt", "yuv420p",
           "-movflags", "+faststart", str(WORK/"idles.mp4")]
    with sp.Popen(cmd, stdin=sp.PIPE) as video:
        for first in range(0, len(items), 9):
            group = items[first:first+9]
            backdrop = labels(group)
            with TemporaryDirectory(dir=WORK) as tmp, ExitStack() as stack:
                sources = []
                for actor in group:
                    raw = Path(tmp)/(actor+".raw")
                    sample(actor, raw)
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
                    video.stdin.write(frame.tobytes())
    if video.returncode:
        raise sp.CalledProcessError(video.returncode, cmd)
    # Copy only a completed movie, including its seek table.
    shutil.copyfile(WORK/"idles.mp4", MEDIA/"idles.mp4")


if __name__ == "__main__":
    os.chdir(ROOT)
    assert (WORK/"studio").is_file(), "First run tool/cast/build.sh cities"
    phone_rows(alphabetic())
    reel(list(TABLE))
