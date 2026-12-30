"""Single-draw glTF 2.0 writer used by the Blender cast builder.

glTF +Y is up, +Z faces the camera. Joint names, bind translations, geometry
and morph deltas all live in the GLB. No model-specific offsets in the app.
"""
import json
from pathlib import Path
import struct

import numpy as np


LAYOUT = [
    ("POSITION", "<f4", 3), ("NORMAL", "<f4", 3), ("TEXCOORD_0", "<f4", 2),
    ("JOINTS_0", "u1", 4), ("WEIGHTS_0", "u1", 4), ("COLOR_0", "u1", 4),
    ("_SURFACE", "u1", 4),
]
VERTEX = np.dtype(LAYOUT)


def length(x):
    return np.sqrt(np.sum(x*x, axis=-1, keepdims=True))


def unit(x):
    return x / np.maximum(length(x), 1e-10)


class Mesh:
    def __init__(self):
        self.bones = {}
        self.motion_basis = {}
        self.offset = 0
        self.verts = []
        self.tris = []
        self.morphs = {}
        self.regions = []

    def joint(self, name, center, parent=None):
        assert name not in self.bones
        if parent is None and self.bones:
            parent = 'base'
        assert parent in self.bones or parent is None
        self.bones[name] = (len(self.bones), np.float32(center), parent)
        return name

    def patch(self, points, faces, joint, paint, uv, normals=None, targets=None):
        """Append one surface. Input weights can vary across its vertices."""
        xyz = np.float32(points).reshape(-1, 3)
        tri = np.int32(faces).reshape(-1, 3)
        n = len(xyz)
        assert tri.min() >= 0 and tri.max() < n
        if normals is None:
            a, b, c = xyz[tri].transpose(1, 0, 2)
            cross = np.cross(b-a, c-a)
            normals = np.zeros_like(xyz)
            for row in tri.T:
                np.add.at(normals, row, cross)
        rgb, rough, coat, kind, occlusion = paint
        v = np.zeros(n, dtype=VERTEX)
        v['POSITION'] = xyz
        v['NORMAL'] = unit(np.float32(normals).reshape(-1, 3))
        v['TEXCOORD_0'] = np.array(uv).reshape(-1, 2)
        if isinstance(joint, str):
            joint = {joint: 1}
        assert 0 < len(joint) <= 4
        for j, (name, weights) in enumerate(joint.items()):
            v['JOINTS_0'][:, j] = self.bones[name][0]
            v['WEIGHTS_0'][:, j] = np.rint(np.ravel(weights)*255).clip(0, 255)
        # Preserve an exact partition of unity when quantizing.
        sums = v['WEIGHTS_0'].sum(axis=1, dtype=np.int32)
        major = v['WEIGHTS_0'].argmax(axis=1)
        assert abs(sums-255).max() <= 2
        v['WEIGHTS_0'][np.arange(n), major] = v['WEIGHTS_0'][np.arange(n), major] + (255-sums)
        v['COLOR_0'][:, :3] = np.rint(np.clip(rgb, 0, 1)*255).astype('u1').reshape(-1, 3)
        v['COLOR_0'][:, 3] = 255
        v['_SURFACE'][:, :3] = (round(rough*255), round(coat*255), kind)
        v['_SURFACE'][:, 3] = np.rint(np.clip(occlusion, 0, 1)*255).ravel()
        for name, delta in (targets or {}).items():
            self.morphs.setdefault(name, []).append((self.offset, np.float32(delta).reshape(n, 3)))
        self.regions.append((str(next(iter(joint))), kind))
        self.verts.append(v)
        self.tris.append(tri + self.offset)
        self.offset += n
        return v

    def save(self, path):
        vertices = np.concatenate(self.verts)
        indices = np.concatenate(self.tris, axis=0)
        assert self.offset < 65536 and len(indices) <= 30000
        assert np.all(np.isfinite(vertices['POSITION']))
        assert np.allclose(length(vertices['NORMAL']), 1.0, atol=1e-4)
        assert np.all(vertices['WEIGHTS_0'].sum(axis=1) == 255)
        blob = bytearray()
        views, accessors = [], []

        def block(data, **kwargs):
            idx = len(views)
            views.append(dict(buffer=0, byteOffset=len(blob), byteLength=len(data), **kwargs))
            blob.extend(data)
            blob.extend(b'\0'*(-len(blob) % 4))
            return idx

        def attr(view, component, count, dim, **kwargs):
            idx = len(accessors)
            accessors.append(dict(bufferView=view, componentType=component,
                                  count=count, type=dim, **kwargs))
            return idx

        def bounds(a):
            return dict(min=a.min(axis=0).tolist(), max=a.max(axis=0).tolist())

        base = block(vertices.tobytes(), byteStride=VERTEX.itemsize, target=34962)
        attrs = {}
        for name, kind, width in LAYOUT:
            meta = dict(byteOffset=VERTEX.fields[name][1])
            if name == 'POSITION':
                meta.update(bounds(vertices[name]))
            if name in ('WEIGHTS_0', 'COLOR_0'):
                meta['normalized'] = True
            attrs[name] = attr(base, 5126 if kind == '<f4' else 5121, len(vertices),
                               f'VEC{width}', **meta)
        elements = attr(block(indices.astype('<u2').tobytes(), target=34963),
                        5123, indices.size, 'SCALAR')
        primitive = dict(attributes=attrs, indices=elements, material=0)
        model = dict(name=path.stem, primitives=[primitive])
        # A transparent wall occupies one trailing range in the same
        # primitive. It is drawn after the moving water and the graduations.
        glass = vertices['_SURFACE'][indices,2] == 27
        if np.any(glass):
            count = int(np.count_nonzero(glass)//3)
            assert glass[-count:].all() and not glass[:-count].any()
            model.update(extras={'targetNames': [], 'glassTriangles': count})
        if self.morphs:
            primitive['targets'] = []
            model.update(extras={'targetNames': list(self.morphs)}, weights=[0.0]*len(self.morphs))
            for pieces in self.morphs.values():
                delta = np.zeros((len(vertices), 3), '<f4')
                for offset, d in pieces:
                    delta[offset:offset+len(d)] = d
                target = attr(block(delta.tobytes(), target=34962), 5126, len(vertices),
                              'VEC3', **bounds(delta))
                primitive['targets'].append(dict(POSITION=target))
        nodes, roots = [], []
        bind = np.tile(np.eye(4, dtype='<f4'), (len(self.bones), 1, 1))
        for name, (i, pivot, parent) in self.bones.items():
            offset = pivot
            if parent is not None:
                p, pos, _ = self.bones[parent]
                offset = pivot - pos
                nodes[p].setdefault('children', []).append(i)
            else:
                roots.append(i)
            nodes.append(dict(name=name, translation=offset.tolist()))
            # Geometry is already in bind space. Record the author's
            # axes for local motion without rotating the bind pose.
            if name in self.motion_basis:
                basis = self.motion_basis[name]
                assert np.allclose(basis.T @ basis, np.eye(3), atol=1.e-6)
                if not np.allclose(basis, np.eye(3)):
                    nodes[-1]['extras'] = dict(motionBasis=np.round(basis, 7).ravel().tolist())
            bind[i, 3, :3] = -pivot  # column-major
        matrices = attr(block(bind.tobytes()), 5126, len(nodes), 'MAT4')
        skin = dict(joints=list(range(len(nodes))), inverseBindMatrices=matrices)
        if len(roots) == 1:
            skin['skeleton'] = roots[0]
        nodes.append(dict(mesh=0, skin=0))
        doc = dict(asset=dict(version='2.0', generator='Cast'), scene=0,
                   scenes=[dict(nodes=roots+[len(nodes)-1])], nodes=nodes, skins=[skin],
                   materials=[dict(name="Vinyl", pbrMetallicRoughness=dict(
                       metallicFactor=0, roughnessFactor=.34))],
                   meshes=[model], buffers=[dict(byteLength=len(blob))],
                   bufferViews=views, accessors=accessors)
        header = json.dumps(doc, separators=(',', ':'), allow_nan=False).encode()
        header += b' ' * (-len(header) % 4)
        out = struct.pack('<4sIII4s', b'glTF', 2, 28+len(header)+len(blob), len(header), b'JSON')
        out += header + struct.pack('<I4s', len(blob), b'BIN\0') + blob
        Path(path).write_bytes(out)
        print(f'{path.name} · {self.offset} vertices · {len(indices)} triangles · '
              f'{len(self.bones)} joints · {len(self.morphs)} expressions · {len(out)} bytes')
