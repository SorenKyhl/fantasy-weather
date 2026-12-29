"""Recreate the route comparison mesh without a network or a model download."""
from pathlib import Path
import sys

import numpy as np
from mesh import Mesh
from surface import lattice, oval, paint, quadratic, strand, normal_grid

CLOUD = paint(246, 244, 255, .31, .54, 1)
BAND = paint(0, 203, 186, .69, .15, 2)
INK = paint(24, 27, 51, .28, .72, 3)
BLUE = paint(31, 97, 154, .22, .6, 4)
PINK = paint(255, 130, 140)
LIP = paint(96, 17, 27, .62, .15)
WHITE = paint(255, 255, 255, .23, .35, 5)


def headband(m):
    u, v, faces = lattice(56, 12)
    a, b = (u-.5)*2*np.pi, (v-.5)*2*np.pi
    pad = .05 * np.sign(np.cos(b))*np.abs(np.cos(b))**.65
    y = 1.55+.108*np.sign(np.sin(b))*np.abs(np.sin(b))**.7-.03*np.cos(a)+.042*np.sin(a)
    xyz = np.stack([(.655+pad)*np.sin(a), y, (.54+pad)*np.cos(a)], -1)
    normals = normal_grid(xyz)
    normals[0] = normals[-1] = (normals[0]+normals[-1])*.5
    m.patch(xyz, faces, 'band', BAND, np.stack([u, 1-v], -1), normals)


def rig(m):
    m.joint("base", (0, 0, 0))
    m.joint("body", (0, 1.08, 0), "base")
    m.joint("band", (0, 1.54, 0), "body")
    for d, s in [(-1, 'L'), (1, 'R')]:
        m.joint("thigh"+s, (.235*d, .49, 0), "base")
        m.joint("foot"+s, (.32*d, .173, 0), "thigh"+s)
        m.joint("arm"+s, (.585*d, .835, .06), "body")
        m.joint("wrist"+s, (.847*d, .57, .24), "arm"+s)
        m.joint("hand"+s, (.853*d, .45, .36), "wrist"+s)


def sculpt():
    m = Mesh()
    rig(m)
    oval(m, 'body', CLOUD, (0, 1.105, 0), (.73, .702, .58), 36, 24)
    oval(m, 'body', CLOUD, (.07, 1.569, -.02), (.418, .427, .432), 24, 16)
    oval(m, 'body', CLOUD, (-.3, 1.48, -.05), (.28, .28, .33), 20, 12)
    for d, s in [(-1, 'L'), (1, 'R')]:
        oval(m, 'body', CLOUD, (.62*d, 1.047, -.03), (.269, .243, .32), 20, 12)
        oval(m, 'body', CLOUD, (.493*d, .846, .239), (.249, .225, .236), 20, 12)
        oval(m, 'body', CLOUD, (.23*d, .657, .079), (.396, .335, .42), 24, 16)
        oval(m, 'body', PINK, (.412*d, 1.01, .49), (.104, .067, .047))
        oval(m, 'body', INK, (.26*d, 1.203, .503), (.145, .158, .089), 22, 14)
        oval(m, 'body', WHITE, (.26*d, 1.187, .513), (.136, .143, .09), 22, 14)
        oval(m, 'body', BLUE, (.237*d, 1.196, .578), (.098, .112, .051), 20, 12)
        oval(m, 'body', INK, (.237*d, 1.213, .605), (.077, .089, .033))
        oval(m, 'body', WHITE, (.237*d-.024, 1.258, .632), (.03, .03, .016), 12, 8)
        brow = quadratic([.159*d, 1.38, .491], [.229*d, 1.471, .472],
                         [.369*d, 1.398, .398], 12)
        strand(m, 'body', INK, brow, .002+.026*np.sin(np.linspace(0, np.pi, 12))**.46, 8)
        oval(m, 'thigh'+s, CLOUD, (.285*d, .285, 0), (.139, .246, .14), rotate=.24*d)
        oval(m, 'foot'+s, CLOUD, (.335*d, .1, .087), (.236, .151, .263), 22, 12, heel=True)
        strand(m, 'arm'+s, CLOUD, quadratic([.55*d,.872,.02],[.852*d,.777,.119],
               [.847*d,.57,.24], 10), np.linspace(.095, .107, 10))
        oval(m, 'wrist'+s, CLOUD, (.847*d,.57,.24), (.108,.11,.11))
        oval(m, 'wrist'+s, CLOUD, (.851*d,.51,.30), (.105,.146,.12), tilt=-.63)
        oval(m, 'hand'+s, CLOUD, (.853*d, .431, .367), (.146, .129, .121))
        for j in (-1, 0, 1):
            oval(m, 'hand'+s, CLOUD, (.853*d+.09*j, .294, .386),
                 (.053, .13-.03*abs(j), .06), 12, 8, rotate=j*.31)
        oval(m, 'hand'+s, CLOUD, (.73*d,.381,.397),(.057,.117,.062),12,8,rotate=-.83*d)
    oval(m, 'body', LIP, (0, 1.036, .574), (.127, .085, .038), 20, 12)
    oval(m, 'body', paint(250, 85, 98), (0, .998, .593), (.085,.046,.025))
    headband(m)
    return m


if __name__ == '__main__':
    sculpt().save(Path(sys.argv[-1]))
