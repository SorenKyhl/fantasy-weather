"""A radial retopology cage around a smoothly joined volume. In glTF axes."""
import numpy as np

from mesh import unit, length
from surface import lattice


def union(a, b, k):
    h = np.clip(.5+.5*(b-a)/k,0,1)
    return b+(a-b)*h-k*h*(1-h)


class Sculpt:
    def __init__(self, forms):
        self.parts = []
        for (origin, radius), smooth in forms:
            self.parts.append((np.array(origin), np.array(radius), smooth))

    def sdf(self, p):
        # Ellipsoid pseudo-distance with an exact zero set, scaled by the
        # local gradient to keep the blending collar approximately constant.
        d = None
        for center, size, radius in self.parts:
            v = (p-center)/size
            r = length(v)
            q = (r-1)*r / np.maximum(1e-6,length(v/size))
            d = q if d is None else union(d,q,radius)
        return d

    def normal(self, p):
        return unit(np.concatenate([self.sdf(p+e)-self.sdf(p-e)
                                    for e in np.eye(3)*.0003], axis=-1))

    def intersect(self, start, direction, lo=0, hi=1.3):
        for _ in range(17):
            mid = (lo+hi)*.5
            inside = self.sdf(start+direction*mid)<0
            lo, hi = np.where(inside,mid,lo), np.where(inside,hi,mid)
        return start+direction*((lo+hi)*.5)

    def face(self, xy):
        zero = np.zeros_like(xy[..., :1])
        return self.intersect(np.concatenate((xy, zero), -1),
                              np.array([0.,0.,1.]), 0, .92)

    def sculpt(self, m, joint, paint, origin, sides=64, rows=38,
               targets=None, deform=None):
        u, v, triangles = lattice(sides,rows)
        a, b = (u-.5)*np.pi*2, (v-.5)*np.pi
        ray = np.stack([np.sin(a)*np.cos(b),np.sin(b),np.cos(a)*np.cos(b)],-1)
        points = self.intersect(origin,ray)
        if deform:
            points = deform(points)
        normals = self.normal(points)
        valid = np.ones((rows,sides,2), bool)
        valid[0,:,0] = valid[-1,:,1] = False
        return m.patch(points, triangles[valid.ravel()],joint,paint,
                       np.stack([u,1-v],-1),normals,targets)
