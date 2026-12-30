"""Chunky, single-subject city sculptures. Y up, camera at positive Z.

All dimensions are authored in model space. Rounded faces, turned profiles and
tapered pipes are closed solids. There are no planes carrying front artwork.
"""
from contextlib import contextmanager
from math import pi

import numpy as np

import forms
from mesh import Mesh, unit
from surface import lattice, normal_grid, oval, paint

GOLD, TEAL, ICE, BLUE, CORAL, WHITE, NAVY = "FFC53D 00CEB8 7FE3F5 5B9DFF FF8E6B FFFFFF 2A364A".split()
PALETTE = {GOLD, TEAL, ICE, BLUE, CORAL, WHITE, NAVY}


def axes(roll=0, yaw=0, pitch=0):
    """Row vectors. Rotate about local X, then Y, then screen Z in degrees."""
    a, b, c = np.deg2rad([pitch, yaw, roll])
    x, y, z = np.sin([a, b, c])
    i, j, k = np.cos([a, b, c])
    return (np.array([[1, 0, 0], [0, i, x], [0, -x, i]]) @
            np.array([[j, 0, -y], [0, 1, 0], [y, 0, j]]) @
            np.array([[k, z, 0], [-z, k, 0], [0, 0, 1]]))


def bezier(points, steps=9):
    """de Casteljau, including each endpoint."""
    t = np.linspace(0, 1, steps)[:, None, None]
    curve = np.asarray(points, float)[None]
    while curve.shape[1] > 1:
        curve = (1-t)*curve[:, :-1] + t*curve[:, 1:]
    return curve[:, 0]


def star(n=5, inner=.52, phase=90):
    angle = np.deg2rad(phase) + np.pi*np.arange(2*n)/n
    return np.stack([np.cos(angle), np.sin(angle)], axis=-1)*np.tile([1., inner], n)[:, None]


def tint(hexcode, finish="polish"):
    assert hexcode in PALETTE
    rough, coat, tag, cavity = {
        "polish": (.19, .9, 46, 1),
        "powder": (.65, .31, 47, 1),
        "recess": (.32, .31, 48, .19),
        "satin": (.37, .56, 46, 1),
        "eye": (.11, .96, 48, .038),
    }[finish]
    return paint(*bytes.fromhex(hexcode), rough, coat, tag, cavity)


class Toy(Mesh):
    def __init__(self):
        super().__init__()
        self.part = self.joint("base", (0, 0, 0))
        self.pigments = []
        self.cap_vertices = []
        self.headroom = 0.  # Extra travel above the rest pose, in the 2-unit card.

    @contextmanager
    def move(self, name, pivot):
        parent = self.part
        self.part = self.joint(name, pivot, parent)
        self.motion_basis[name] = np.eye(3)
        yield
        self.part = parent

    @contextmanager
    def orient(self, center=(0, 0, 0), roll=0, yaw=0, pitch=0, shift=(0, 0, 0), scale=1):
        index, before = len(self.verts), set(self.bones)
        yield
        r = axes(roll, yaw, pitch)
        def transform(p):
            return (p-center)*scale @ r + center + np.array(shift)
        for v in self.verts[index:]:
            v["POSITION"] = transform(v["POSITION"])
            v["NORMAL"] = unit(v["NORMAL"]/scale @ r)
        for name in self.bones.keys()-before:
            j, pos, parent = self.bones[name]
            self.bones[name] = j, np.float32(transform(pos)), parent
            self.motion_basis[name] = self.motion_basis[name] @ r

    def material(self, color, finish):
        self.pigments.append(color)
        return tint(color, finish)

    def ball(self, color, pos, radii, roll=0, pitch=0, n=16, rows=None, finish="polish", flat=False):
        if np.isscalar(radii):
            radii = (radii,)*3
        return oval(self, self.part, self.material(color, finish), pos, radii, n, rows or max(n//2, 6),
                    np.deg2rad(roll), np.deg2rad(pitch), flat)

    def box(self, color, pos, half, corner=None, lip=None, roll=0, yaw=0, pitch=0, finish="polish", n=3):
        radius = min(*half[:2])*.44 if corner is None else corner
        bevel = min(radius*.84, half[2]*.6) if lip is None else lip
        return forms.panel(self, self.part, self.material(color, finish), pos, half, radius, bevel,
                           pose=axes(roll, yaw, pitch), n=n, steps=n)

    def cut(self, color, pos, outline, depth, bevel, corner=0, roll=0, yaw=0, pitch=0,
            finish="polish", smooth=3):
        contour = np.asarray(outline)
        if corner:
            contour = forms.fillet(contour, corner, smooth)
        start = self.offset
        v = forms.relief(self, self.part, self.material(color, finish), pos, contour, depth, bevel,
                         pose=axes(roll, yaw, pitch), concave=True, steps=3)
        # A contact at the edge of a long cap triangle must not shade the
        # opposite corner of a stamped face.
        for row in (0, 7):
            first = start+row*len(contour)
            self.cap_vertices.extend(range(first, first+len(contour)))
        return v

    def spin(self, color, pos, profile, roll=0, pitch=0, yaw=0, n=20,
             finish="polish", loop=False, scale=1):
        v = forms.lathe(self, self.part, self.material(color, finish), (0, 0, 0), profile, n, loop)
        r = axes(roll, yaw, pitch)
        v["POSITION"] = (v["POSITION"]*scale) @ r + pos
        v["NORMAL"] = unit((v["NORMAL"]/scale) @ r)
        return v

    def drum(self, color, pos, radius, half, edge=None, n=16, **opts):
        """Rounded cylinder. Axis Y, or point it toward the camera with pitch=90."""
        bevel = min(.86*radius, .91*half, edge if edge is not None else .34*radius)
        arc = np.linspace(-np.pi/2, 0, 4)
        bottom = [(radius-bevel+bevel*np.cos(t), -half+bevel+bevel*np.sin(t)) for t in arc]
        return self.spin(color, pos, [(0, -half), *bottom,
                         *((r, -y) for r, y in bottom[::-1]), (0, half)], n=n, **opts)

    def hoop(self, color, pos, major, thickness, pitch=90, n=24, **opts):
        t = np.arange(10)*np.pi/5
        profile = np.stack([major+thickness*np.cos(t), thickness*np.sin(t)], -1)
        return self.spin(color, pos, profile, pitch=pitch, n=n, loop=True, **opts)

    def bar(self, color, start, end, radius, n=10, finish="polish"):
        return forms.capsule(self, self.part, self.material(color, finish), start, end, radius, sides=n)

    def pipe(self, color, path, radius, n=12, finish="polish", round_ends=True,
             flatten=1, follow=(0, 0, 1), closed=False):
        """Sweep a variable elliptical profile along an open or closed spine."""
        path = np.asarray(path, float)
        width = np.broadcast_to(radius, len(path))
        if closed:
            path = np.vstack([path, path[0]])
            width = np.r_[width, width[0]]
        delta = np.gradient(path, axis=0)
        if closed:
            delta[0] = delta[-1] = path[1]-path[-2]
        tangent = unit(delta)
        if round_ends and not closed:
            a = np.linspace(np.pi/2, 0, 4)[:-1, None]
            path = np.vstack([path[0]-np.sin(a)*width[0]*tangent[0], path,
                              path[-1]+np.sin(a[::-1])*width[-1]*tangent[-1]])
            width = np.r_[np.cos(a.ravel())*width[0], width, np.cos(a[::-1].ravel())*width[-1]]
            tangent = np.pad(tangent, ((3, 3), (0, 0)), mode='edge')
        right = unit(np.cross(tangent, follow))
        assert np.all(np.linalg.norm(right, axis=-1) > .9)
        front = unit(np.cross(right, tangent))
        u, v, tri = lattice(n, len(path)-1)
        a = (2*pi*u)[..., None]
        xyz = path[:, None] + width[:, None, None]*(
            np.sin(a)*right[:, None] + np.cos(a)*front[:, None]*flatten)
        normals = normal_grid(xyz)
        if closed:
            normals[0] = normals[-1] = unit(normals[0]+normals[-1])
        else:
            if width[0] < .0001:
                normals[0] = -tangent[0]
            if width[-1] < .0001:
                normals[-1] = tangent[-1]
        return self.patch(xyz, tri, self.part, self.material(color, finish),
                          np.stack([u, 1-v], -1), normals)

    def settle(self):
        # Projected size, with room on all sides for play and the idle arc.
        # Center wide objects on the same pivot as their square stills.
        xyz = np.concatenate(self.verts)["POSITION"]
        lo, hi = xyz.min(0), xyz.max(0)
        size = (2-self.headroom) / max(hi-lo)
        origin = (lo+hi)/2
        center = np.array([0, 1-self.headroom/2, 0])
        assert len(self.pigments) == len(self.verts) and len(set(self.pigments)) <= 3
        for v in self.verts:
            p = (v["POSITION"]-origin)*size+center
            v["POSITION"] = np.rint(p*8192)/8192
            v["NORMAL"] = unit(np.rint(v["NORMAL"]*2048))
        for name, (index, pivot, parent) in self.bones.items():
            joint = (pivot-origin)*size+center if index else np.zeros(3)
            self.bones[name] = index, np.float32(joint), parent
        return self


def bake_palette(toy, size, folder):
    """Three shared fields of pigment. Creases come from the cavity bake."""
    atlas = np.full((size, size, 4), 255, np.uint8)
    detail = np.full_like(atlas, 255)
    detail[..., :3] = [128, 128, 48]
    slots = sorted(set(toy.pigments))
    for i, pigment in enumerate(toy.pigments):
        j = slots.index(pigment)
        x, y = j % 2, j // 2
        s = size//2
        atlas[y*s:(y+1)*s, x*s:(x+1)*s, :3] = list(bytes.fromhex(pigment))
        mesh = toy.verts[i]
        # Reference pigments are display sRGB. Bake one exposure-neutral
        # coefficient per solid, using the inverse of Earth.metal's ACES fit.
        color = np.minimum(.899, tint(pigment)[0])
        a, b = 2.51-2.43*color, .03-.59*color
        gain = (np.sqrt(b*b+4*a*.14*color)-b)/(2*a*1.35)
        mesh["COLOR_0"][:, :3] = np.rint(gain*160).astype(np.uint8)
        mesh['TEXCOORD_0'] = (np.array([x, y])+.5)*.5 + (mesh['TEXCOORD_0']-.5)*.125
    atlas.tofile(folder/'color.rgba')
    detail.tofile(folder/'surface.rgba')
    return atlas, detail
