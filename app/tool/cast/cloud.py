"""Fit a smooth cloud to the local construction drawings and rig it."""
import json
from pathlib import Path
import numpy as np

from mesh import Mesh, unit
from volume import Sculpt
from surface import lattice, normal_grid, oval, paint, quadratic, strand

# The integer surface tag selects a paint recipe within the single material.
WHITE = paint(246,244,255, .28,.48,1)
LIMB = paint(244,242,255, .233,.54,24)
TERRY = paint(4,194,190, .85,.045,2)
NAVY = paint(27,26,46,.37,.17,3)
SCLERA = paint(255,253,253,.20,.3,4)
BLUSH = paint(254,124,137,.23,.47,5)
GRIN = paint(94,10,18,.47,.12,6)
IRIS = paint(29,55,91,.18,.19,7)
SPOT = paint(254,254,255,.14,.22,8)
SOLE = paint(238,240,255,.3,.44,9)
CYAN = paint(63,193,234,.24,.46,10)
LIP = paint(243,78,92,.31,.28,11)
SIGN = ((-1,'L'), (1,'R'))


def apply_grid(m, xyz, ids, material, uv, tri, normals=None, shapes=None):
    if normals is None:
        normals = unit(np.cross(np.gradient(xyz,axis=1),np.gradient(xyz,axis=0)))
    return m.patch(xyz,tri,ids,material,uv,normals,shapes)


def dome(m, body, name, material, center, size, height,
         sides=24, rows=6, closed=None, floor=.007):
    """A shallow lens following the actual slope of the face."""
    u,v,tri = lattice(sides,rows)
    angle = u*2*np.pi
    r = np.cos(.5*np.pi*v)
    xy = np.stack([r*np.cos(angle),r*np.sin(angle)],-1)
    coords = np.array(center)+np.array(size)*xy
    p = body.face(coords)
    p[...,2] += floor+height*np.sin(.5*np.pi*v)
    # Normals at the analytic pole and seam must agree.
    n = normal_grid(p)
    n[-1] = unit(n[-2].mean(axis=0))
    mask = np.ones((rows,sides,2), dtype=bool)
    mask[-1,:,1] = False
    uv = .5+xy*[.5,-.5]
    shapes = None
    if closed:
        end = closed(coords)
        shapes = {'blink': end-p}
        if center[0] > 0:
            shapes['wink'] = end-p
    vertices = apply_grid(m,p,name,material,uv,tri[mask.ravel()],n,shapes)
    if closed:
        vertices['COLOR_0'][:,:2] = np.rint(uv.reshape(-1,2)*255)
    return vertices


def face(m, body, form):
    # A raised white lens, upper lid and brow remain separate surfaces.
    # The lens folds under the dark lid on its way to the closed arc.
    for d, side in SIGN:
        (x,y,_), (rx,ry,_) = form['eye'+side]
        def shut(xy):
            q = xy.copy()
            q[...,1] = y+.014-.071*((xy[...,0]-x)/rx)**2+.02*(xy[...,1]-y)
            f = body.face(q)
            f[...,2] -= .036
            return f
        dome(m,body,'eye'+side,SCLERA,(x,y),(rx,ry),.035,30,8,shut)
        a = np.linspace(-.52, np.pi+.52, 23)
        xy = np.stack([x+rx*np.cos(a), y+ry*np.sin(a)],-1)
        center = body.face(xy)
        center[:,2] += .017
        widths = .002+.015*np.sin(np.linspace(0,np.pi,len(a)))**.68
        strand(m,'body',NAVY,center,widths,8)
        # The upper eyelid becomes the complete crescent when shut.
        v = m.verts[-1]['POSITION'].reshape(len(a),9,3)
        endx = x+rx*.85*np.linspace(1,-1,len(a))
        endy = y+.012-.064*((endx-x)/rx)**2
        close = body.face(np.stack([endx,endy],-1))
        close[:,2] += .017
        t = unit(np.gradient(close,axis=0))
        radial = unit(np.cross(t,[0.,0.,1.]))
        az = np.linspace(0,np.pi*2,9)[None,:,None]
        end = close[:,None,:]+widths[:,None,None]*1.56*(
            np.cos(az)*unit(np.cross(radial,t))[:,None]+np.sin(az)*radial[:,None])
        delta = np.float32(end-v).reshape(-1,3)
        m.morphs['blink'].append((m.offset-len(delta),delta))
        if side=='R':
            m.morphs['wink'].append((m.offset-len(delta),delta))
        (x,y,_), (rx,ry,_) = form['brow'+side]
        a = np.linspace(-1,1,15)
        arch = np.stack([x+a*rx,y+.024-.041*a*a+.008*d*a],-1)
        p = body.face(arch)
        p[:,2]+=.024
        strand(m,'brow'+side,NAVY,p,.004+.029*(1-a*a)**.41,8)
        (x,y,_), (rx,ry,_) = form['blush'+side]
        dome(m,body,'cheek'+side,BLUSH,(x,y),(.994*rx,1.022*ry),.037,18,5)
    (_, y, _), (rx,_,_) = form['mouth']
    u,v,tri = lattice(32,10)
    # Two independent morphs. The corners lift while the jaw drops.
    def lip(smile, opening):
        t = np.sin((u-.5)*np.pi*.998)
        r = np.maximum(.0001, 1-t*t)**.48
        x = (.058+smile*(rx-.058))*t
        arc = .043+.037*t*t-.03*t**20-.081*r
        vertical = y+smile*arc+(.01+.152*opening)*r*(v-.5)
        xy = np.stack([x,vertical],-1)
        p = body.face(xy)
        p[...,2] += .022+.012*r*(1-(2*v-1)**2)
        return p
    neutral = lip(0,0)
    happy = lip(1,0)
    posed = lip(1,1)
    jaw = lip(0,1)-neutral
    jaw[...,2] = np.maximum(posed[...,2]-happy[...,2],-.006)
    norm = unit(np.cross(np.gradient(posed,axis=1),np.gradient(posed,axis=0)))
    lip_uv = np.stack([.5+posed[...,0]/(2*rx),.34-(posed[...,1]-y)/.189],-1)
    apply_grid(m,neutral,'body',GRIN,np.clip(lip_uv,0,1),tri,norm,
               {'smile':happy-neutral, 'open':jaw})


def band(m,form):
    (_,y,_), (rx,ry,rz) = form['band']
    u,v,tri = lattice(60,14)
    a = (u-.5)*np.pi*2
    b = (v-.5)*np.pi*2
    def round_edge(t):
        return np.sign(t)*np.abs(t)**.65
    pad = .078*(round_edge(np.cos(b))-1)
    height = y-.078+.078*np.cos(a)+.043*np.sin(a)+ry*round_edge(np.sin(b))
    rear = .136*np.maximum(0,-np.cos(a))**.55
    p = np.stack([(rx+pad)*np.sin(a),height,(rz+pad+rear)*np.cos(a)],-1)
    n = normal_grid(p)
    n[0] = n[-1] = unit(n[0]+n[-1])
    m.patch(p,tri,'band',TERRY,np.stack([u,1-v],-1),n)


def rig(m, form):
    m.joint('base', (0,0,0))
    m.joint('body', (0,1.08,0), 'base')
    m.joint('band', form['band'][0], 'body')
    for d,s in SIGN:
        m.joint('eye'+s, form['eye'+s][0],'body')
        m.joint('brow'+s,form['brow'+s][0],'body')
        m.joint('cheek'+s,form['blush'+s][0],'body')
        m.joint('thigh'+s, (d*.23,.491,.023), 'base')
        m.joint('foot'+s, (d*.334,.146,.04), 'thigh'+s)
        for j in range(7):
            m.joint('arm'+s+str(j), (d*.54,.866-j*(.452/6),.094), 'body')
        m.joint('hand'+s,(d*.54,.414,.094),'body')
        m.joint('fingers'+s,(d*.54,.493,.094),'hand'+s)
        m.joint('index'+s,(d*.54-d*.087,.494,.094),'hand'+s)
        m.joint('thumb'+s,(d*.54-d*.114,.425,.117),'hand'+s)


def limbs(m, form):
    for d,side in SIGN:
        pos,rad = form['leg'+side]
        oval(m,'thigh'+side,LIMB,pos,rad,16,10,rotate=d*.31)
        pos,rad = form['shoe'+side]
        pos = np.array(pos)+[0,-.009,0]
        oval(m,'foot'+side,SOLE,pos,np.array(rad)*[1.03,1.062,1],22,13,rotate=d*.06,heel=True)
        # Sweep one continuous sleeve through seven animated cross sections.
        u,v,tri = lattice(14,12)
        a = 2*np.pi*u
        r = .112+.018*np.sin(v*np.pi)
        p = np.stack([d*.54+r*np.sin(a),.866-v*.452,.094-r*np.cos(a)],-1)
        n = np.stack([np.sin(a),.015*np.cos(np.pi*v),-np.cos(a)],-1)
        vert = m.patch(p,tri,'body',LIMB,np.stack([u,1-v],-1),unit(n))
        t = v.ravel()*6
        k = np.minimum(np.floor(t).astype(int),5)
        i = m.bones['arm'+side+'0'][0]
        vert['JOINTS_0'][:,:2] = np.stack([i+k,i+k+1],-1)
        w = np.round((t-k)*255)
        vert['WEIGHTS_0'][:,:2] = np.stack([255-w,w],-1)
        center = np.array([d*.54,.414,.094])
        oval(m,'hand'+side,WHITE,center,(.158,.142,.137),18,12)
        for j in (-1,0,1):
            bone = ('index' if j==-1 else 'fingers')+side
            oval(m,bone,WHITE,center+[j*d*.093,.148-.019*abs(j),.026],
                 (.067,.145-.015*abs(j),.072),12,8,rotate=-d*(.44*j+.177))
        oval(m,'thumb'+side,WHITE,center+[-d*.137,.057,.04],
             (.062,.11,.069),12,8,rotate=d*.81)


def model(guide):
    form = guide['forms']
    m = Mesh()
    rig(m,form)
    body = Sculpt([(form[key],k) for key,k in (
        ('body',0), ('bridge',.136), ('back',.17),('tuft',.048),('bud',.037),
        ('lobeL',.025),('lobeR',.029),('chinL',.088),('chinR',.071),
        ('appleL',.052),('appleR',.058))])
    body.sculpt(m,'body',WHITE,np.array([0,1.093,0]),72,43)
    face(m,body,form)
    band(m,form)
    limbs(m,form)
    import props
    props.attach(m,body)
    return m


if __name__ == '__main__':
    import sys
    test = model(json.loads(Path(sys.argv[1]).read_text()))
    test.save(Path(sys.argv[2]))
