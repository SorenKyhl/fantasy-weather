#!/usr/bin/env python3
"""Optional iPhone 18 Pro gesture trace for measure-simulator.sh.

Use the interpreter containing fb-idb and an explicit local companion
Unix socket. Never auto-discover a simulator on a shared machine.
"""

import asyncio
import logging
import os
from pathlib import Path
import time
from uuid import UUID

from idb.common.types import DomainSocketAddress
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

        # 402 x 874 logical points. Select Buffalo and fly to it. Exercise
        # the upper zoom limit, coast in both directions, pinch out, fly,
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
