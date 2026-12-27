#!/usr/bin/env python3
"""Record a live, silent tour using one explicit iPhone 18 Pro simulator.

Use a Python environment with fb-idb. Set IDB_SOCKET to the already running
local companion for this simulator. Only the recorder started here is stopped.
"""

import asyncio
import json
import logging
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import tempfile
import time
from uuid import UUID

from idb.common.types import AccessibilityInfoOptions, DomainSocketAddress
from idb.grpc.client import Client

ROOT = Path(__file__).resolve().parents[1]


async def wait_for(path, message, timeout=22):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if path.exists() and message in path.read_text(errors="replace"):
            return
        await asyncio.sleep(0.05)
    raise TimeoutError(f"Missing {message!r} in {path}")


async def tour(client, bars=False):
    start = time.monotonic()

    async def at(t, action, *args):
        await asyncio.sleep(max(0, start+t-time.monotonic()))
        print(f"{time.monotonic()-start:5.2f}  {action.__name__}", flush=True)
        await action(*args)

    if bars:
        # Start with the ordinary opt-in path. Verify the switch is active
        # before leaving the sheet. The later taps target real column caps.
        await at(.70, client.tap, 359, 92)
        await at(1.48, client.tap, 201, 543)
        await asyncio.sleep(.68)
        for _ in range(3):
            info = await client.accessibility_info(None, AccessibilityInfoOptions())
            row = next(item for item in json.loads(info.json)
                       if str(item.get("AXLabel")).startswith("City bars"))
            if row["AXValue"] == "1":
                break
            frame = row["frame"]
            await client.tap(110, round(frame["y"] + frame["height"] / 2))
            await asyncio.sleep(.55)
        else:
            raise RuntimeError("City bars did not turn on")
        await at(3.45, client.tap, 368, 486)
        await at(4.85, client.tap, 229, 261)  # Buffalo
        await at(6.20, client.tap, 126, 730)  # snow, scoring week
        await at(8.00, client.tap, 350, 730)  # season to date
        await at(9.75, client.tap, 201, 730)  # temperature departure
        await at(11.45, client.tap, 284, 730)  # weekly departure
        await at(13.15, client.tap, 53, 730)  # rain
        await at(14.60, client.tap, 303, 92)  # skyline
        await at(17.00, client.tap, 248, 331)  # New Orleans
        await at(18.60, client.tap, 350, 730)  # season total
        await at(20.35, client.tap, 359, 794)
        await asyncio.sleep(2.25)
        return

    # Select Buffalo and fly into the Great Lakes. Pinch up to the horizon.
    await at(1.35, client.tap, 183, 359)
    await at(2.75, client.tap, 75, 795)
    await at(4.95, client.pinch, 201, 421, 1.94, 1.10, 72)
    await at(6.95, client.swipe, (112, 477), (280, 317), 1.25, 2)
    await at(9.10, client.pinch, 202, 425, 0.31, 1.15, 134)
    await at(11.20, client.tap, 359, 794)

    # Follow the terminator to Europe, then return to the fixed US view.
    await at(13.0, client.swipe, (317, 427), (88, 476), 0.91, 2)
    await at(15.20, client.multi_tap, 211, 434, 2)
    await at(17.80, client.tap, 359, 794)

    # Use the ordinary settings and clean view for the wind study.
    await at(19.65, client.tap, 359, 92)
    # Read the row after the sheet settles, and verify the actual value.
    await asyncio.sleep(1.90)
    for _ in range(3):
        info = await client.accessibility_info(None, AccessibilityInfoOptions())
        switch = next(item for item in json.loads(info.json)
                      if str(item.get("AXLabel")).startswith("Surface wind"))
        if switch["AXValue"] == "1":
            break
        frame = switch["frame"]
        await client.tap(140, round(frame["y"] + frame["height"] / 2))
        await asyncio.sleep(0.55)
    else:
        raise RuntimeError("Wind switch did not turn on")
    await at(23.50, client.tap, 320, 486)
    await at(24.70, client.swipe, (255, 428), (149, 440), 1.0, 2)
    await asyncio.sleep(2.25)


async def main(sim, bars=False):
    socket = Path(os.environ["IDB_SOCKET"]).resolve(strict=True)
    if not socket.is_socket():
        raise ValueError("IDB_SOCKET must name a local socket")
    config = (ROOT / "ios/Flutter/Identity.xcconfig").read_text()
    app = re.search(r"^APP_BUNDLE_ID\s*=\s*(\S+)", config, re.M)[1]
    (ROOT / ".cache").mkdir(exist_ok=True)
    folder = Path(tempfile.mkdtemp(prefix="tour.", dir=ROOT / ".cache"))
    print(folder, flush=True)
    address = DomainSocketAddress(str(socket))
    async with Client.build(address, logging.getLogger("tour"), exchange_metadata=False) as client:
        target = await client.describe()
        if UUID(target.udid) != UUID(sim):
            raise ValueError("Companion belongs to a different device")
        screen = target.screen_dimensions
        if not screen or (screen.width_points, screen.height_points) != (402, 874):
            raise ValueError("This touch tour requires a 402 × 874 point portrait view")
        log = folder / "app.log"
        subprocess.run([
            "xcrun", "simctl", "launch", "--terminate-running-process",
            f"--stdout={log}", f"--stderr={folder/'app.err'}", sim, app,
        ], env={**os.environ, "SIMCTL_CHILD_NSUnbufferedIO": "YES"}, check=True)
        await wait_for(log, "Earth ready")
        # Allow cached or recent maps to replace the dated launch samples.
        # A first launch offline must still be recordable.
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline:
            events = log.read_text(errors="replace")
            if all(f"Updated {key}" in events for key in ("clouds", "goes", "radar", "lightning")):
                break
            await asyncio.sleep(0.1)
        await asyncio.sleep(0.65)
        recorder_log = folder / "recorder.log"
        with recorder_log.open("wb") as stream:
            recorder = subprocess.Popen([
                "xcrun", "simctl", "io", sim, "recordVideo", "--codec=h264",
                "--mask=ignored", str(folder/"tour.mov"),
            ], stdout=stream, stderr=subprocess.STDOUT)
            (folder/"recorder.pid").write_text(str(recorder.pid))
            try:
                await wait_for(recorder_log, "Recording started", 12)
                await tour(client, bars)
            finally:
                if recorder.poll() is None:
                    recorder.send_signal(signal.SIGINT)
                recorder.wait(timeout=30)
        if not (folder/"tour.mov").is_file():
            raise FileNotFoundError(recorder_log)
        if bars:
            messages = log.read_text(errors="replace")
            for city in ("Buffalo", "New Orleans"):
                if f"Selected {city}" not in messages:
                    raise RuntimeError(f"Column not selected for {city}")
        print(folder/"tour.mov")


if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[2:] not in ([], ["bars"]):
        sys.exit("Usage: record-simulator.py SIMULATOR_UDID [bars]")
    asyncio.run(main(str(UUID(sys.argv[1])).upper(), bars=len(sys.argv) == 3))
