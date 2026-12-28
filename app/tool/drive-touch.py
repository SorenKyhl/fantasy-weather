#!/usr/bin/env python3
"""Optional iPhone 18 Pro gesture trace for measure-simulator.sh.

Use the interpreter containing fb-idb and an explicit local companion
Unix socket. Never auto-discover a simulator on a shared machine.
"""

import asyncio
import json
import logging
import os
from pathlib import Path
import time
from uuid import UUID

from idb.common.types import AccessibilityInfoOptions, DomainSocketAddress
from idb.grpc.client import Client


async def main():
    socket = Path(os.environ["IDB_SOCKET"]).resolve(strict=True)
    if not socket.is_socket():
        raise ValueError("IDB_SOCKET must name a local socket")
    address = DomainSocketAddress(str(socket))
    logger = logging.getLogger("gestures")
    async with Client.build(address, logger, exchange_metadata=False) as client:
        target = await client.describe()
        if UUID(target.udid) != UUID(os.environ["IDB_TARGET"]):
            raise ValueError("Companion belongs to a different simulator")
        size = target.screen_dimensions
        if not size or (size.width_points, size.height_points) != (402, 874):
            raise ValueError("The gesture test requires a 402 × 874 point portrait view")
        start = time.monotonic()

        async def at(second, gesture, *args):
            await asyncio.sleep(max(0, second + start - time.monotonic()))
            print(f"{time.monotonic() - start:5.2f}  {gesture.__name__}  {args}", flush=True)
            await gesture(*args)

        if os.getenv("GLOBE_GESTURES") == "quality":
            # Start with SIMCTL_CHILD_GLOBE_ENABLE=cityBars. Select the
            # reduced landscape and then full quality using the real panel.
            async def toggle(step):
                await client.tap(359, 92)
                await asyncio.sleep(.62)
                await client.tap(318, 536)
                await asyncio.sleep(.60)
                old, new = [("Automatic","Efficient"),("Efficient","Full")][step]
                for value in [old, new]:
                    info = await client.accessibility_info(None, AccessibilityInfoOptions())
                    rows = {i['AXLabel']:i for i in json.loads(info.json)
                            if i.get("AXLabel") in (old,new)}
                    if 'Selected' not in rows[value]['traits']:
                        raise RuntimeError(f"Expected {value} rendering quality")
                    if value == old:
                        box = rows[new]["frame"]
                        await client.tap(round(box["x"]+box["width"]*.5),
                                         round(box["y"]+box["height"]*.5))
                        await asyncio.sleep(.80)
                await client.tap(368, 486)

            await at(.12, toggle, 0)
            await at(3.55, client.tap, 229, 261)  # Buffalo with a 2× sky
            await at(4.90, client.tap, 303, 92)
            await at(7.10, client.tap, 248, 331)  # New Orleans
            await at(8.05, client.tap, 359, 794)
            await at(9.80, toggle, 1)
            await at(13.15, client.tap, 229, 261)  # Buffalo with a native sky
            return

        if os.getenv("GLOBE_GESTURES") == "limits":
            # Exercise both limits and a mid-flight catch through UIKit.
            await at(.25, client.pinch, 201, 437, .34, 1.30, 146)
            await at(3.10, client.pinch, 201, 437, 2.77, 1.18, 56)
            for second in (4.95, 6.80, 8.65):
                await at(second, client.pinch, 201, 437, 3.9, 1.15, 40)
            await at(11.60, client.swipe, (292, 445), (95, 445), .73, 2)
            await at(12.70, client.multi_tap, 174, 432, 2)
            await at(13.40, client.swipe, (170, 413), (270, 464), .56, 2)
            await at(14.90, client.tap, 359, 794)
            return

        # 402 x 874 logical points. Select Buffalo and fly to it. Exercise
        # deeper zoom, coast in both directions, pinch out, fly,
        # reset to North America and fling across the Atlantic.
        await at(0.6, client.tap, 183, 359)
        await at(1.5, client.tap, 75, 795)
        await at(3.4, client.pinch, 201, 439, 1.98, 0.86, 74)
        await at(4.9, client.swipe, (92, 411), (312, 432), 1.0, 2)
        await at(6.5, client.swipe, (285, 430), (82, 377), 0.82, 2)
        await at(8.4, client.pinch, 200, 405, 0.28, 1.12, 138)
        await at(10.2, client.multi_tap, 168, 425, 2)
        await at(11.9, client.tap, 359, 794)
        await at(13.2, client.swipe, (282, 427), (119, 444), 0.78, 2)


if __name__ == "__main__":
    asyncio.run(main())
