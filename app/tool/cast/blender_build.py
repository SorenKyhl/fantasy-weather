# SPDX-License-Identifier: GPL-3.0-or-later
"""Offline Blender script. Keep the editable master out of the app."""
from pathlib import Path
import json
import sys
import math

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).parent))
import bake
import cloud


def blender_xyz(points):
    # glTF Y up and front +Z -> Blender Z up and front -Y
    x,y,z = np.moveaxis(points,-1,0)
    return np.stack([x,-z,y],axis=-1)


def retopology(m):
    # Rebuild the quad strips as a connected, indexed control cage. Merge
    # coincident pole and seam vertices on a single surface but never weld
    # across a moving eyelid, one of the fingers or a separate joint.
    point_map = []
    representatives = []
    offset = 0
    for p in m.verts:
        _, first, index = np.unique(np.rint(p['POSITION']*1e6).astype('i4'),axis=0,
                                    return_index=True,return_inverse=True)
        point_map.extend(index.ravel()+len(representatives))
        representatives.extend(first+offset)
        offset += len(p)
    points = np.array(representatives)
    remap = np.array(point_map)
    base = np.concatenate(m.verts)
    corners = np.concatenate(m.tris)
    triangles = remap[corners]
    valid = (np.diff(np.sort(triangles,axis=-1),axis=-1) != 0).all(axis=-1)
    # Drop degenerate triangles at welded poles in both copies.
    if not valid.all():
        corners = corners[valid]
        triangles = triangles[valid]
        m.tris = [corners]
    mesh = bpy.data.meshes.new('Retopology')
    xyz = blender_xyz(base['POSITION'][points])
    mesh.from_pydata(xyz.tolist(),[],triangles.tolist())
    if mesh.validate(verbose=True) or len(mesh.polygons)!=len(triangles):
        raise ValueError("Bad cage topology")
    mesh.update()
    mesh.polygons.foreach_set('use_smooth',np.ones(len(triangles),dtype=bool))
    normal = blender_xyz(base['NORMAL'][points])
    mesh.normals_split_custom_set_from_vertices(normal.tolist())
    obj = bpy.data.objects.new('Cast',mesh)
    bpy.context.collection.objects.link(obj)
    # Carry each split UV corner onto its welded point in the master file.
    uv = base['TEXCOORD_0'][corners.ravel()].copy()
    uv[:,1] = 1-uv[:,1]
    layer = mesh.uv_layers.new(name='Paint')
    layer.data.foreach_set('uv',np.ascontiguousarray(uv).ravel())
    # Export the master positions back in glTF axes with split UV seams.
    v = np.empty(len(xyz)*3,np.float32)
    mesh.vertices.foreach_get("co",v)
    world = v.reshape(-1,3)[remap]
    base['POSITION'] = world[:,[0,2,1]]*[1,1,-1]
    print(f'{len(points)} welded points, {len(base)} UV vertices, {len(corners)} triangles')
    return obj,base,points,remap


def visibility(m, obj, v, points, remap):
    # Cosine-weighted, low-frequency cavity bake. Exclude accessories that
    # may be hidden or moving, so there is no permanent elbow or rain mark.
    active = {index for name,(index,_,_) in m.bones.items()
              if name in ('body','band','base','face','head','portrait')}
    mesh = obj.data
    faces = np.array([p.vertices[:] for p in mesh.polygons])
    mask = np.isin(v['JOINTS_0'][points,0],sorted(active))
    if hasattr(m, "pigments"):
        # City's moving details stay in contact with the parent solid.
        mask[:] = True
    mask &= v['_SURFACE'][points,2] != 27  # clear tube, no shadow baked into its contents
    mask &= v['_SURFACE'][points,2] != 39  # blush is flushed into the vinyl
    if not mask.any():
        return
    vert = np.array([p.co[:] for p in mesh.vertices])
    keep = (mask[faces]).all(axis=1)
    if not keep.any():
        return
    tree = BVHTree.FromPolygons(vert.tolist(),faces[keep].tolist(),all_triangles=True)
    n = blender_xyz(v['NORMAL'][points])
    az = np.arange(36)*2.39996323
    # Preserve the approved close-range mascot bake (20 inner samples).
    # For rigid objects, include the remaining grazing directions too.
    count = 20 if 'band' in m.bones else len(az)
    r = np.sqrt((np.arange(count)+.5)/len(az))
    visibility = np.ones(len(points))
    tangent = np.cross(n,np.where(np.abs(n[:,:1])>.8,[0,1,0],[1,0,0]))
    tangent /= np.maximum(1e-6,np.linalg.norm(tangent,axis=-1,keepdims=True))
    bitangent = np.cross(n,tangent)
    for angle, radius in zip(az, r):
        direction = tangent*(radius*np.cos(angle))+bitangent*(radius*np.sin(angle))
        direction += n*np.sqrt(1-radius*radius)
        start = vert+n*.003
        for idx in np.nonzero(mask)[0]:
            hit = tree.ray_cast(Vector(start[idx]),Vector(direction[idx]),.23)[3]
            if hit is not None:
                visibility[idx] -= .81*(1-hit/.23)/len(az)
    if 'portrait' in m.bones:
        # Wide overhead light for permanent contacts under the brow, neck
        # and scarf. Keep eye blinks out of the occluder set. The sun,
        # highlights and colored rim are still evaluated at display time.
        rigid = np.array([index for name,(index,_,_) in m.bones.items()
                          if name in ('base','portrait','crest','umbrella')])
        fixed = np.isin(v['JOINTS_0'][points,0],rigid)
        fixed &= v['_SURFACE'][points,2] != 39
        context = BVHTree.FromPolygons(vert.tolist(),faces[fixed[faces].all(axis=1)].tolist(),
                                       all_triangles=True)
        start = vert+n*.007
        for i in range(22):
            theta = 2.39996323*i
            radius = np.sqrt((i+.5)/22)
            d = Vector((radius*np.cos(theta)-.21,-.69+radius*np.sin(theta),1)).normalized()
            falloff = np.maximum(0,np.minimum(1,(np.dot(n,d)+.25)*2.2))
            for idx in np.nonzero(fixed & (falloff>.01))[0]:
                dist = context.ray_cast(Vector(start[idx]),d,.475)[3]
                if dist is not None:
                    visibility[idx] -= .37*falloff[idx]*(1-dist/.475)/22
    # Filter across connected edges, with no bleed into adjacent shells.
    a,b = np.array([e.vertices[:] for e in mesh.edges]).T
    a,b = np.r_[a,b],np.r_[b,a]
    for _ in range(2):
        visibility = .5*visibility+.5*np.bincount(a,visibility[b])/np.maximum(1,np.bincount(a))
    if getattr(m, "cap_vertices", None):
        ids = remap[m.cap_vertices]
        visibility[ids] = np.maximum(.964, visibility[ids])
    cavity = np.clip(visibility[remap],.43,1)
    v['_SURFACE'][:,3] = np.rint(cavity*v['_SURFACE'][:,3])
    ao = mesh.attributes.new('Cavity','FLOAT','POINT')
    ao.data.foreach_set('value',np.float32(visibility))


def rig(m, obj, v, points):
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    obj.shape_key_add(name='Neutral')
    for name, parts in m.morphs.items():
        shape = obj.shape_key_add(name=name)
        p = v['POSITION'].copy()
        for start,delta in parts:
            p[start:start+len(delta)] += delta
        shape.data.foreach_set('co',blender_xyz(p[points]).astype('f4').ravel())
    arm = bpy.data.armatures.new("Rig")
    rig = bpy.data.objects.new("Rig",arm)
    bpy.context.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (_,center,parent) in m.bones.items():
        bone = arm.edit_bones.new(name)
        bone.head = Vector(blender_xyz(center))
        bone.tail = bone.head+Vector((0,0,.086))
        if parent is not None:
            bone.parent = arm.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    for name,(index,_,_) in m.bones.items():
        group = obj.vertex_groups.new(name=name)
        weight = np.sum(np.where(v['JOINTS_0'][points]==index,v['WEIGHTS_0'][points],0),axis=1)
        for w in np.unique(weight[weight>0]):
            group.add(np.where(weight==w)[0].tolist(),int(w)/255,'REPLACE')
    obj.modifiers.new('Skeleton','ARMATURE').object = rig
    obj.parent = rig
    rig.hide_render = True
    rig.hide_set(True)


def material(obj, images, dst):
    mat = bpy.data.materials.new('Vinyl')
    mat.use_nodes = True
    tree = mat.node_tree
    bsdf = tree.nodes.get("Principled BSDF")
    bsdf.inputs['Coat Weight'].default_value = .38
    bsdf.inputs['Coat Roughness'].default_value = .17
    albedo,detail = images
    def raster(name,pixels,x,y,space):
        h,w,_ = pixels.shape
        pic = bpy.data.images.new(name,width=w,height=h,alpha=False)
        pic.colorspace_settings.name = space
        pic.pixels.foreach_set(np.ascontiguousarray(pixels[::-1],np.float32).ravel()/255)
        pic.pack()
        tex = tree.nodes.new('ShaderNodeTexImage')
        tex.location = (x,y)
        tex.image = pic
        return tex.outputs[0]
    color = raster('Albedo',albedo,-740,290,'sRGB')
    tree.links.new(color,bsdf.inputs['Base Color'])
    normals = detail.copy()
    rg = (normals[:,:,:2].astype(float)-127.5)/127.5
    normals[...,2] = np.uint8(127.5*(1+np.sqrt(np.maximum(0,1-np.sum(rg**2,axis=-1)))))
    n = raster('Normal',normals,-1070,-380,'Non-Color')
    node = tree.nodes.new('ShaderNodeNormalMap')
    node.location = (-720,-380)
    tree.links.new(n,node.inputs['Color'])
    tree.links.new(node.outputs['Normal'],bsdf.inputs['Normal'])
    gloss = detail.copy()
    gloss[:,:,:3] = detail[:,:,2:3]
    rough = raster('Roughness',gloss,-740,-38,'Non-Color')
    tree.links.new(rough,bsdf.inputs['Roughness'])
    obj.data.materials.append(mat)


def build(name, source, target):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    target.mkdir(parents=True,exist_ok=True)
    guide = json.loads(source.read_text()) if source else {}
    if name == 'mascot':
        m = cloud.model(guide)
        size = 1024
    elif source is None and not name.startswith("city"):
        import pieces
        m = pieces.model(name)
        size = 512
    elif name.startswith("city"):
        import city_catalog
        m = city_catalog.model(name)
        size = 128
    else:
        if name.endswith("Avatar"):
            import avatars as builder
        else:
            import meters as builder
        m = builder.model(guide)
        size = 512
    if hasattr(m, "pigments"):
        from city_toy import bake_palette
        images = bake_palette(m,size,target)
    else:
        images = bake.unwrap_and_bake(m,size,target)
    obj,base,points,remap = retopology(m)
    visibility(m,obj,base,points,remap)
    rig(m,obj,base,points)
    material(obj,images,target)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(target/(name+'.blend')),compress=True)
    m.verts = [base]
    m.save(target/'model.glb')
    (target/'size').write_text(str(size)+'\n')


if __name__ == "__main__":
    args = sys.argv[sys.argv.index('--')+1:]
    if args[0] in ("cities","pieces"):
        for name in args[2:]:
            build(name, None, Path(args[1])/name)
    else:
        build(args[0],Path(args[1]),Path(args[2]))
