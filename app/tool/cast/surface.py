"""Parametric surfaces for a welded, UV-mapped toy. Input space is glTF."""
import numpy as np

from mesh import unit


def paint(r, g, b, rough=.28, coat=.6, kind=0, ao=1):
    rgb = np.array([r, g, b])/255
    return (np.where(rgb < .04045, rgb/12.92, ((rgb+.055)/1.055)**2.4),
            rough, coat, kind, ao)


def lattice(sides, rows, closed=False):
    """One winding for all longitudinal surfaces. Duplicate the UV seam."""
    v, u = np.mgrid[:rows+1, :sides+1]
    base = (v*(sides+1) + u)[:-1, :-1]
    a = base.flatten()[:, None]
    triangles = (a + [0, 1, sides+1, sides+1, 1, sides+2]).reshape(-1, 3)
    return u/sides, v/rows, triangles


def normal_grid(points):
    dp = np.gradient(points, axis=0)
    du = np.gradient(points, axis=1)
    du[:, 0] = du[:, -1] = points[:, 1] - points[:, -2]
    return unit(np.cross(du, dp))


def oval(m, joint, material, center, radii, sides=16, rows=10,
         rotate=0, tilt=0, heel=False):
    u, v, triangles = lattice(sides, rows)
    a, b = (u-.5)*2*np.pi, (v-.5)*np.pi
    d = np.stack([np.sin(a)*np.cos(b), np.sin(b), np.cos(a)*np.cos(b)], -1)
    xyz = d*radii
    if heel:
        xyz[..., 1] = np.maximum(-radii[1]*.58 + xyz[..., 1]*.08, xyz[..., 1])
    c, s = np.cos(rotate), np.sin(rotate)
    ct, st = np.cos(tilt), np.sin(tilt)
    mat = np.array([[c, s, 0], [-s*ct, c*ct, st], [s*st, -c*st, ct]])
    normals = unit(d / radii)
    if heel:
        normals[d[..., 1] < -.65] = unit(normals[d[..., 1] < -.65]*[1, 6, 1])
    good = np.ones((rows, sides, 2), bool)
    good[0, :, 0] = good[-1, :, 1] = False
    return m.patch(xyz @ mat + center, triangles[good.ravel()], joint, material,
                   np.stack([u, 1-v], -1), normals @ mat)


def strand(m, joint, material, points, widths, sides=12, follow=(0, 0, 1)):
    """A tapered sweep. The first radial direction faces the viewer."""
    points = np.array(points)
    tangent = unit(np.gradient(points, axis=0))
    right = unit(np.cross(tangent, follow))
    front = unit(np.cross(right, tangent))
    u, v, triangles = lattice(sides, len(points)-1)
    a = (2*np.pi*u)[..., None]
    d = np.sin(a)*right[:, None] + np.cos(a)*front[:, None]
    xyz = points[:, None] + d*np.broadcast_to(widths, (len(points),))[:, None, None]
    return m.patch(xyz, triangles, joint, material,
                   np.stack([u, 1-v], -1), normal_grid(xyz))


def quadratic(a, b, c, count):
    t = np.linspace(0, 1, count)[:, None]
    return (1-t)**2*a + 2*t*(1-t)*b + t**2*c
