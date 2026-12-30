"""Bake miniature facades and wet surfaces. No projected source art.

The repeated parts of a miniature city (lamps, windows, trees) instance the
same charts, so even the busiest can share one 512 square atlas.
"""
import numpy as np
from bake import pack, bump, mix, smooth
from diorama import ICE, SNOW, WATER, LEAF, RAIN, PEAK, LAGOON, STONE, STREET


def facade(style,cols,rows,rgb,u,v,rng):
    i = np.clip(u*cols,0,cols-.001)
    j = np.clip(v*rows,0,rows-.001)
    ix,iy = i.astype(int),j.astype(int)
    x,y = abs(i-ix-.5),j-iy
    # An unlit pane reflects the evening sky. Lit panes are warmer
    # upstairs and on dark streets. Preserve broad opaque piers.
    t = rng.random((rows,cols))[iy,ix]
    k = rng.random((rows,cols))[iy,ix]
    heat = mix([255,149,38],[255,252,183],.45*k+.55*y)
    cold = mix([25,34,82],[90,186,250],t*.59+.41*v)
    jamb,half,base,chance = {
        'city': (.219,.203,.52,.36),
        'deco': (.258,.331,.49,.64),
        'shop': (.316,.302,.51,.86),
        'arch': (.289,.342,.50,.84),
        'stone': (.183,.248,.50,.44),
        'glass': (.431,.394,.5,.24),
        'rail': (.228,.228,.44,.89),
    }[style]
    lit = k < chance
    glass = np.where(lit[...,None],heat,cold)
    rgb = rgb*(.9+.116*(1-v)+.039*t)[...,None]
    if style == 'arch':
        y = y-.17*np.square(x/jamb)
    inner = np.maximum(x-jamb,abs(y-base)-half)
    surround = 1-smooth((inner-.045)/.093)
    rgb *= (1-.54*surround)[...,None]
    bevel = smooth((inner-.054)/.08)*(1-smooth((inner-.134)/.075))
    rgb = mix(rgb,[253,204,144],bevel*.27)
    pane = 1-smooth((inner+.067)/.106)
    rgb = mix(rgb,glass,pane)
    # Low roughness + warm albedo is the light mask in the shader.
    rough = .69-pane*np.where(lit,.58,.32)
    return rgb, bump(.46*bevel-pane,1.02),rough


def sample(key,h,w,rng):
    tag,rgb,shine,printwork = key
    py,px = np.mgrid[:h,:w].astype(float)
    v,u = py/(h-1),px/(w-1)
    rgb = np.broadcast_to(rgb,(h,w,3)).copy()
    if printwork:
        return facade(*printwork,rgb,u,v,rng)
    if tag == LAGOON:
        # Curved caustics on the wave edge. A periodic domain across U
        # keeps the seam at the back of the island continuous.
        a = u*2*np.pi
        x = 36*a+.71*np.sin(v*17+a*9)+.672*np.sin(v*23+a*17)
        y = 19*v+.85*np.sin(a*10)+.67*np.cos(x+.19*v)
        field = np.sin(x)+np.cos(y)+.43*np.sin(29*a+13*v)+.26*np.sin(61*a-31*v)
        thread = np.exp(-4.83*abs(field))*.54
        rgb = mix([0,72,116],[7,197,192],.22+.5*(1-v)+.076*field)
        rgb = mix(rgb,[209,255,221],thread*.92)
        return rgb,bump(field,.111),shine+.039*field
    if tag == STREET:
        # Wet brick seen through intermittent reflections. The street
        # lights stretch on the pavement, interrupted by the bond.
        rows = v*31
        cols = u*19+.5*(np.floor(rows)%2)
        joint = np.maximum(abs(rows%1-.5),abs(cols%1-.5))
        mortar = smooth((joint-.357)*7.9)
        pool = np.sin(11*u+26*v)*np.cos(14*u-6*v)
        phase = px+.6*np.sin(py*.9)+.91*pool+.63*mortar
        strip = smooth((np.cos(phase*.302+.7*np.sin(px*.141))-.22)*1.19)
        sparkle = .33+.47*rng.random(u.shape)+.17*pool
        rgb = mix([29,34,61],[77,92,145],.41+.38*pool+.17*np.cos(.4*px))
        rgb = mix(rgb,[248,147,48],strip*sparkle)
        return rgb,bump(.54*mortar+sparkle,-.38),shine+.162*mortar
    if tag == STONE:
        rows = v*21
        cols = u*14+.5*(np.floor(rows)%2)
        groove = smooth((np.abs(rows%1-.5)-.371)*9)+smooth((np.abs(cols%1-.5)-.427)*14)
        block = rng.random((22,16))[rows.astype(int),cols.astype(int)]
        rgb *= (.935+.075*block-.224*groove+.054*rng.random(rows.shape))[...,None]
        return rgb,bump(groove,-.395),shine+groove*.165
    if tag == PEAK:
        # U runs along the ridgeline. Multiple finer ridges split off
        # the crest and collect drifts on the lee side.
        a = 2*np.pi*u
        ridge = np.cos(27*a+4.3*v+1.3*np.cos(17*a-4*v))
        drift = np.sin(14*a+5.1*v)+.48*np.sin(48*a-3.58*v)
        channel = v+.077*ridge+.073*drift+.056*rng.random(u.shape)
        height = .46*ridge+.41*drift
        exposed = smooth((channel-.155)*6.05)
        rgb = mix([221,237,255],[74,122,185],exposed)
        rgb *= (.861+.094*height+.087*rng.random(u.shape))[...,None]
        return rgb,bump(height,.83),u*0+.6
    if tag == WATER:
        # A shallow rippled casting with warm points reflected in it.
        stripes = (px+1.02*np.sin(.76*py+np.cos(.43*px))+.63*np.sin(1.21*py))
        crest = np.sin(stripes*.591+py*.26)*np.cos(1.36*py+.74*np.sin(px*.089))
        speck = rng.random((h,w))
        height = .55*crest+.23*np.cos(py*1.65+.1*px)+.315*speck
        foam = smooth((height-.39)*2.32)
        rgb = mix(rgb,[107,200,245],foam*.42)
        sparkle = smooth((height+.19)*1.79)
        warm = smooth((np.cos(stripes*.358+np.sin(.07*px)+.29*np.sin(.75*px))-.66)*2.32)
        violet = smooth((np.cos(stripes*.29+.85*np.cos(.15*px))-.2)*1.37)
        if rgb[0,0,1]<146:
            rgb = mix(rgb,[140,200,255],(.09+.49*sparkle)*violet)
            rgb = mix(rgb,[255,177,64],(.3+.7*sparkle)*warm)
        return rgb,bump(height,.41),shine+.08*foam
    if tag in (ICE,SNOW,LEAF):
        dust = rng.random((h,w))
        rgb *= (.943+.063*dust)[...,None]
        return rgb,bump(dust,.11),shine+.062*dust
    return rgb,np.zeros((h,w,2)),py*0+shine


def budget(key):
    tag,_,_,printwork = key
    if printwork:
        _,cols,rows = printwork
        return max(42,22*cols),max(40,21*rows)
    if tag == STREET:
        return 576,518
    if tag == STONE:
        return 344,312
    if tag == LAGOON:
        return 792,224
    if tag == PEAK:
        return 472,242
    if tag == WATER:
        return 472,438
    if tag in (SNOW,LEAF,ICE):
        return 44,34
    return 12,12


def bake_island(m,size,destination):
    charts = {}
    for i,(_,kind) in enumerate(m.regions):
        vertex = m.verts[i][0]
        linear = vertex['COLOR_0'][:3]/255.
        rgb = np.where(linear<.0031308,12.92*linear,1.055*linear**(1/2.4)-.055)
        # Weather vertices use their spare color bytes to carry motion.
        if kind == RAIN:
            rgb = np.array([225,244,255] if vertex['_SURFACE'][0]>72 else [47,143,255])/255.
        key = (kind,tuple(rgb*255),vertex['_SURFACE'][0]/255.,m.facades.get(i))
        charts.setdefault(key,[]).append(i)
    slots = pack(m,size,[budget(key) for key in charts])
    canvas = np.full((2,size,size,4),255,dtype=np.uint8)
    canvas[1,:,:,:3] = (127,127,128)
    rng = np.random.default_rng(362)
    for i,(key,parts) in enumerate(charts.items()):
        x,y,w,h = slots[i]
        rgb,norm,rough = sample(key,h-8,w-8,rng)
        detail = np.dstack((norm*.5+.5,rough))*255
        for src,out in zip((rgb,detail),canvas):
            tile = np.pad(src,((4,4),(4,4),(0,0)),mode='edge')
            out[y:y+h,x:x+w,:3] = np.rint(tile).clip(0,255).astype('u1')
        for part in parts:
            uv = m.verts[part]['TEXCOORD_0']
            uv[:] = (uv*[w-9,h-9]+[x+4.5,y+4.5])/size
    for plane,label in zip(canvas,('color','surface')):
        plane.tofile(destination/(label+'.rgba'))
    return tuple(canvas)
