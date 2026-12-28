#!/usr/bin/env python3
"""Measure a clear Pacific sunrise on the 402 × 874 pt simulator at 3×.

Use one booted simulator with the target build installed. Requires Pillow
and NumPy. Reuse the same observations and turn off unrelated layers to
measure the atmospheric transition without cloud or city texture.
"""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
from uuid import UUID

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
VIEWS = [
    ('3,-113,1.05', 400, 760),
    ('-4,-113,2.70', 200, 945),
    ('-4,-113,6.35', 50, 1136),
]


def capture(sim, pose, efficient=False):
    env = dict(os.environ, SIMCTL_CHILD_GLOBE_ENABLE="",
               SIMCTL_CHILD_GLOBE_QUALITY="efficient" if efficient else "full",
               SIMCTL_CHILD_GLOBE_DISABLE="radar,lightning,clouds,night,stars,water")
    result = subprocess.check_output(
        ['tool/capture-simulator.sh', sim, '6', pose, '2026-09-22T13:26:00Z', '0.30'],
        cwd=ROOT, env=env, text=True)
    return Path(result.splitlines()[-1])


def measure(frame, pose, start, end):
    with Image.open(frame) as image:
        if image.size != (1206, 2622):
            raise ValueError("Expected 1206 × 2622 portrait captures")
        rgb = np.asarray(image.convert('RGB'), dtype=np.int16)
    # From dark water to sunlit water. A colored stripe will rise then
    # fall. Average vertically so the curve can resolve sub-code changes.
    band = rgb[1283:1337, start:end].mean(axis=0)
    luma = band @ [.2126, .7152, .0722]

    def fall(values):
        return round(float((np.maximum.accumulate(values)-values).max()), 3)

    data = dict(pose=pose, lumaRise=round(float(luma[-1]-luma[0]), 3),
                maxLumaStep=round(float(abs(np.diff(luma)).max()), 3),
                maxLumaFall=fall(luma), maxRedFall=fall(band[:, 0]))
    if pose == VIEWS[0][0]:
        arc = rgb[np.r_[677:798, 1826:1945], 460:682]
        data['maxLimbRedMinusGreen'] = int((arc[:, :, 0]-arc[:, :, 1]).max())
    return data


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('simulator', type=UUID)
    parser.add_argument('--efficient', action='store_true', help='test 2× sky and distant terrain')
    args = parser.parse_args()
    sim = str(args.simulator).upper()
    results = [measure(capture(sim, view[0], args.efficient), *view) for view in VIEWS]
    print(json.dumps(results, indent=2))
    for r in results:
        if (r['lumaRise'] < 4 or r['maxLumaStep'] > 2 or r['maxLumaFall'] > 1
                or r['maxRedFall'] > 2 or r.get('maxLimbRedMinusGreen', 0) > 6):
            sys.exit('Check the Pacific transition and limb in ' + r['pose'])
