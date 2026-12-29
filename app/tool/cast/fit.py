"""Find the guide landmarks in the supplied transparent art.

This is a local, constrained reconstruction. One image cannot measure the
back of a head. The side guides are authored, not synthetic photographs.
"""
from pathlib import Path
import json

import numpy as np
from PIL import Image
from scipy import ndimage


def read(path):
    with Image.open(path) as image:
        return np.asarray(image.convert("RGBA")).astype(np.float32)


def regions(mask, minimum):
    labels, count = ndimage.label(mask, structure=np.ones((3, 3)))
    area = np.bincount(labels.ravel())
    boxes = []
    for index, (y, x) in enumerate(ndimage.find_objects(labels), 1):
        if area[index] >= minimum:
            boxes.append([int(area[index]), x.start, y.start, x.stop, y.stop])
    return sorted(boxes, reverse=True)


def mascot(folder):
    image = read(Path(folder) / 'm_wave.png')
    r, g, b, alpha = image.transpose(2, 0, 1)
    mask = alpha > 127
    _, left, top, right, bottom = regions(mask, 40000)[0]
    scale = (bottom-top)/2
    ink = regions((r < 60) & (g < 63) & (alpha > 175), 920)
    eyes, brows = [np.array(sorted(items, key=lambda i: i[1]))[:, 1:]
                   for items in (ink[:2], ink[2:4])]
    eyes = (eyes[:, :2]+eyes[:, 2:])/2
    brows = (brows[:, :2]+brows[:, 2:])/2
    _, a, b0, c, d = regions((g-r > 72) & (alpha > 165), 8000)[0]
    _, x0, y0, x1, y1 = regions((r > g+40) & (b < 153) & (g < 95) &
                                (alpha > 175), 980)[0]
    dx, dy = (eyes[1]-eyes[0]) / scale
    roll = np.arctan2(-dy, dx)
    # A small left/right difference in apparent eye width places the
    # centre line toward the raised hand. Cheeks sit farther apart.
    origin = np.array([(a+c)/2 + .043*scale, bottom-1.08*scale])
    centre = np.mean(eyes, axis=0)
    yaw = np.arcsin(np.clip(((centre-origin) @ [np.cos(roll), -np.sin(roll)])
                           / (scale*.595), -.43, .43))

    def unroll(points):
        return ((points-origin) @ [[np.cos(roll), -np.sin(roll)],
                                   [-np.sin(roll), -np.cos(roll)]] / scale)
    radius = np.hypot(dx, dy)/np.cos(yaw)*.5
    eye_y = 1.08 + unroll(centre)[1] - .038
    brow_y = 1.08 + unroll(np.mean(brows, axis=0))[1] - .027
    # Upper and lower seams along the local normal to the terry band.
    y, x = np.nonzero((g-r > 72) & (alpha > 165) & (np.indices(mask.shape)[1]<c))
    local = unroll(np.stack([x,y], -1))
    lo, hi = np.percentile(local[np.abs(local[:,0]-.11)<.1,1], [1,99])
    return dict(scale=scale, origin=origin.tolist(), roll=roll, yaw=yaw,
                eyes=eyes.tolist(), brows=brows.tolist(), eyeX=radius,
                eyeY=eye_y, browY=brow_y, browSpan=np.ptp(unroll(brows)[:,0])*.5,
                lipWidth=(x1-x0)/scale, lipY=1.045+unroll([(x0+x1)/2,(y0+y1)/2])[1],
                bandY=1.045+.5*(lo+hi), bandH=hi-lo,
                bandRadius=.5*(c-a)/scale, headX=.5*(a+c),
                silhouette=[left, top, right, bottom])


if __name__ == '__main__':
    import sys
    print(json.dumps(mascot(sys.argv[1]), indent=2))
