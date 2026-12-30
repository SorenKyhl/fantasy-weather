"""UV charts and a single material bake, evaluated inside Blender.

Use a deterministic analytic unwrap for each polar, dome and sweep patch.
Bake the linear micro-height derivative and roughness separately from sRGB.
Bake low-frequency cavity visibility into the vertex stream to avoid seams.
"""
import numpy as np

from mesh import unit


def smooth(t):
    t = np.clip(t, 0, 1)
    return t*t*(3-2*t)


def mix(a,b,t):
    return a + (np.array(b)-a)*np.asarray(t)[...,None]


def bump(z, strength):
    dy, dx = np.gradient(z)
    return unit(np.stack([-strength*dx,-strength*dy,np.ones_like(dx)],-1))[..., :2]


def dimensions(m, i):
    name, tag = m.regions[i]
    if i in getattr(m, 'stamps',{}):
        return (448,792)
    if tag in (2,43):
        return (1008,194)
    if tag == 4:
        return (208,208)
    if tag == 5:
        return (128,84)
    if tag == 6:
        return (236,164)
    if len(m.verts[i]) >= 900:
        return (452,246)
    if tag == 12:
        return (20,20) if len(m.verts[i]) < 68 else (45,35)
    if len(m.verts[i]) < 92:
        return (14,14)
    return (62,62) if len(m.verts[i]) > 110 else (30,30)


def pack(m, size, charts=None):
    if charts is None:
        charts = [dimensions(m,i) for i in range(len(m.verts))]
    order = sorted(range(len(charts)),key=lambda j:charts[j][::-1],reverse=True)
    scale = min(size/1024,1.)
    # Scale the whole set equally so a change of model cannot eat a gutter.
    while scale > .065:
        slots = {}
        tracks = []
        for i in order:
            w,h = (max(4,int(d*scale))+8 for d in charts[i])
            for t in tracks:
                if h <= t[2] and t[0]+w <= size:
                    x,y = t[:2]
                    t[0] += w
                    break
            else:
                x = 0
                y = sum(t[2] for t in tracks)
                if y+h>size or w>size:
                    break
                tracks.append([w,y,h])
            slots[i] = (x,y,w,h)
        else:
            return slots
        scale *= .95
    raise ValueError("UV budget exhausted")


def yarn(x,y,rng):
    # Terry loops with varying radii, density and the occasional dark gap.
    a = x + .73*np.sin(.71*y)+.41*np.cos(.33*y+.4*x)
    b = y + .71*np.sin(.51*x+.1*y)+.36*np.cos(.68*y-.3*x)
    z = np.zeros_like(a)
    for width, weight in ((3.36,.81),(2.21,.76),(1.43,.43)):
        seed = rng.random((int(y.max()/width+5),int(x.max()/width+5),3))
        u,v = a/width+1,b/width+1
        i,j = np.floor(u).astype(int),np.floor(v).astype(int)
        for q in (-1,0,1):
            for p in (-1,0,1):
                r = seed[j+p,i+q]
                d = np.hypot(u-i-q-r[...,0],v-j-p-r[...,1])
                z += weight*np.exp(-34*(d-.28)**2)*(.45+.55*r[...,2])
    return z


def sample(tag, joint, base, rough, x, y, rng):
    u = x/max(1,x.max())
    v = y/max(1,y.max())
    # Work in sRGB paint coordinates. The packed albedo is sampled as sRGB.
    rgb = np.broadcast_to(base,u.shape+(3,)).astype(float)
    rg = np.zeros_like(rgb[...,:2])
    gloss = np.full_like(x,rough)
    if tag in (2,43):
        z = yarn(x,y,rng)
        fiber = smooth(.055+.46*z+.10*rng.standard_normal(z.shape))
        # Pale loops catch the key light. The lower edge turns under
        # and darkens into the forehead, even in the coarsest mip.
        rgb = mix([8,92,101],[130,250,232],fiber)
        rgb *= (.774+.226*smooth((.673-v)/.224))[...,None]
        rg = bump(z,.72)
        gloss = .86-.22*fiber
        if tag == 43:
            rgb = mix([5,81,104],[37,215,224],fiber)
            rg *= .52
    elif tag == 4:
        # Iris with a cobalt ring and the deep ink pupil. The softbox
        # reflection is computed separately on the convex lens at runtime.
        d = 1 if joint.endswith('R') else -1
        a,b = (u-.5+d*.139)/.349,(v-.554)/.418
        r = np.hypot(a,b)
        rim = np.hypot(u-.5,v-.5)
        rgb = mix([255,253,255],[161,159,187],.65*smooth((rim-.28)/.25))
        iris = mix([19,18,29],[56,91,138],smooth(.2+.78*b))
        iris *= (1-.35*smooth((r-.86)/.13))[...,None]
        inner = mix([19,16,21],[36,31,36],smooth(.12+.71*b))
        iris = mix(iris,inner,1-smooth((np.hypot(a,b+.15)-.69)/.032))
        rgb = mix(rgb,iris,1-smooth((r-.965)/.034))
        twinkle = np.hypot(u-.5+d*.179,v-.288)
        rgb = mix(rgb,[255,255,255],1-smooth((twinkle-.112)/.011))
        gloss = .018+.154*smooth((twinkle-.111)/.012)
        rg = bump(.28*np.cos(2*r),.9)
    elif tag == 5:
        rgb = mix([255,193,192],[255,125,136],smooth(v))
        gloss[:] = .216
    elif tag == 6:
        rgb = mix([62,3,8],[144,23,37],smooth(v))
        tongue = np.hypot((u-.5)/.418,(v-.94)/.622)
        pink = mix([251,67,78],[255,132,135],smooth(1-tongue))
        rgb = mix(rgb,pink,1-smooth((tongue-.95)/.045))
        gloss = .52-.16*smooth(1-tongue)
        rg = bump(.65*smooth(1-tongue),2.7)
    elif tag == 12:
        z = rng.random(u.shape)
        rgb *= (.90+.10*z)[...,None]
        rg = bump(z,.62)
        gloss = .48+.31*z
    elif tag in (28,29,31):
        # Stylised ice inclusions and faint refracted caustics. Rounded
        # contours stay geometric, even on very small projected charts.
        a = 16*u+2*np.sin(11*v)
        b = 14*v+1.3*np.cos(12*u+.7)
        field = .5+.5*np.sin(a+np.cos(b+.4)) * np.cos(b+np.sin(a*.5))
        line = np.exp(-60*(field-.36)**2)
        depth = .078 if tag == 29 else .022
        rgb *= (1-depth+depth*field)[...,None]
        if tag == 29:
            rgb = mix(rgb,[220,253,255],.32*line+.34*rng.random(u.shape)**6)
        rg = bump(field+.14*line,depth*2)
        gloss = rough+depth*field
    return rgb, np.dstack([rg*.5+.5,gloss])*255


def unwrap_and_bake(m, size, destination):
    if hasattr(m, "facades"):
        from city_paint import bake_island
        return bake_island(m,size,destination)
    slots = pack(m,size)
    rng = np.random.default_rng(28073)
    albedo = np.full((size,size,4),255,dtype=np.uint8)
    detail = np.full_like(albedo,255)
    detail[:,:,:3] = (127,127,123)
    for i, (joint,tag) in enumerate(m.regions):
        part = m.verts[i]
        x,y,w,h = slots[i]
        # Leave four texels of dilated paint along every edge.
        py,px = np.mgrid[:h-8,:w-8].astype(float)
        s = part['COLOR_0'][0,:3]/255.
        base = np.where(s<=.0031308,12.92*s,1.055*s**(1/2.4)-.055)*255
        rough = part['_SURFACE'][0,0]/255
        rgb,rg = sample(tag,joint,base,rough,px,py,rng)
        for shape,center,extent,strength in getattr(m,'stamps',{}).get(i,[]):
            # A raised dash or a recessed barrel shades the enamel around
            # its edge. Use a distinct front UV island. The back is clean.
            pos = part['POSITION'][:,:2]
            uv = np.stack([(px/(w-9)-.75)/.47,(py/(h-9)-.562)/.844],axis=-1)
            q = np.abs(pos.min(axis=0)+(uv+.5)*np.ptp(pos,axis=0)-center+[.006,.012])
            radius = min(extent) if shape=='pill' else .025
            a = q-extent+radius
            dist = np.min(np.stack([np.max(a,axis=-1),np.zeros_like(px)]),axis=0)
            dist += np.linalg.norm(np.maximum(a,0),axis=-1)-radius
            mask = 1-smooth((dist+.005)/.033)
            mask *= (py/(h-9)>.122)&(px/(w-9)>.5)
            rgb *= 1-(mask*strength)[...,None]*[.74,.83,.77]
            rg[...,:2] += bump(mask,-.64)*31.
        for src,tex in [(rgb,albedo),(rg,detail)]:
            tile = np.pad(src,((4,4),(4,4),(0,0)),mode='edge')
            tex[y:y+h,x:x+w,:3] = np.uint8(np.clip(np.rint(tile),0,255))
        if tag == 4:
            # Chart span supports pupil motion without pulling on the lid.
            part['COLOR_0'][:,2:4] = np.rint(np.array([w-9,h-9])*255/size)
        uv = part['TEXCOORD_0']
        if tag in (38,39,42):
            # Portrait lens coordinates survive UV chart packing.
            part['COLOR_0'][:,:2] = np.rint(255*uv)
        uv[:] = (uv*[w-9,h-9]+[x+4.5,y+4.5])/size
    albedo.tofile(destination/'color.rgba')
    detail.tofile(destination/'surface.rgba')
    return albedo, detail
