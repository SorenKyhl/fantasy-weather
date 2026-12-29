#!/usr/bin/env python3
"""Record one silent, matched local weather tour on a booted simulator."""

import argparse
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import tempfile
import time
from uuid import UUID

ROOT = Path(__file__).resolve().parents[1]


def wait(log, token, timeout=22):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if log.exists():
            payload = log.read_text(errors="replace")
            if token in payload:
                return time.monotonic()
            if "Earth startup:" in payload or "Earth frame failed" in payload:
                break
        time.sleep(0.012)
    raise RuntimeError(f"Missing {token!r} in {log}")


def record(sim, version, output):
    config = (ROOT / "ios/Flutter/Identity.xcconfig").read_text()
    app = re.search(r"^APP_BUNDLE_ID\s*=\s*(\S+)", config, re.M)[1]
    (ROOT / ".cache").mkdir(exist_ok=True)
    run = Path(tempfile.mkdtemp(prefix="weather-film.", dir=ROOT / ".cache"))
    print(run, flush=True)
    log = run / "out"
    env = {k: v for k, v in os.environ.items() if not k.startswith("SIMCTL_CHILD_GLOBE_")}
    env.update({
        "SIMCTL_CHILD_NSUnbufferedIO": "YES",
        "SIMCTL_CHILD_GLOBE_MODE": "capture",
        "SIMCTL_CHILD_GLOBE_LOCAL_STUDY": "film",
        "SIMCTL_CHILD_GLOBE_LOCAL_VARIANT": version,
        "SIMCTL_CHILD_GLOBE_UTC": "2026-05-24T00:46:00Z",
    })
    subprocess.run([
        "xcrun", "simctl", "launch", "--terminate-running-process",
        f"--stdout={log}", f"--stderr={run / 'err'}", sim, app,
    ], env=env, check=True)
    wait(log, "Earth ready")
    movie = run / "tour.mov"
    recorder_log = run / "recorder.log"
    with recorder_log.open("wb") as stream:
        recorder = subprocess.Popen([
            "xcrun", "simctl", "io", sim, "recordVideo", "--codec=h264",
            "--mask=ignored", str(movie)
        ], stdout=stream, stderr=subprocess.STDOUT)
        (run / "recorder.pid").write_text(str(recorder.pid))
        try:
            began = wait(recorder_log, "Recording started", 8)
            orbit = wait(log, "Weather film orbit", 8)
            wait(log, "Weather film exit", 14)
            time.sleep(2.18)
        finally:
            if recorder.poll() is None:
                recorder.send_signal(signal.SIGINT)
            recorder.wait(timeout=25)
    for phase in ("orbit", "rain", "snow", "lightning", "exit"):
        wait(log, "Weather film " + phase, 0.15)
    offset = max(0, orbit - began - 0.12)
    output.mkdir(parents=True, exist_ok=True)
    film = output / (version + ".mp4")
    subprocess.run([
        "ffmpeg", "-loglevel", "error", "-nostdin", "-ss", f"{offset:.3f}",
        "-i", str(movie), "-t", "11.65", "-an", "-map_metadata", "-1",
        "-vf", "fps=60,scale=804:1748:flags=lanczos", "-c:v", "libx264",
        "-threads", "6", "-crf", "16", "-pix_fmt", "yuv420p",
        "-movflags", "+faststart", "-y", str(run / "review.mp4")
    ], check=True)
    probe = json.loads(subprocess.check_output([
        "ffprobe", "-v", "error", "-of", "json", "-show_streams", str(run / "review.mp4")
    ]))
    (track,) = probe["streams"]
    if track["codec_type"] != "video" or not (11.3 <= float(track["duration"]) <= 12):
        raise RuntimeError(f"Incomplete film in {run}")
    film.write_bytes((run / "review.mp4").read_bytes())
    print(film, track["duration"], track["nb_frames"], "frames")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("simulator", type=UUID)
    cli.add_argument("variant", choices=["A", "B", "C"])
    cli.add_argument("output", type=Path)
    args = cli.parse_args()
    record(str(args.simulator).upper(), args.variant, args.output)
