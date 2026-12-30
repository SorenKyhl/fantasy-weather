"""Indexed, beveled parts shared by the small props. Y up, +Z front."""
import numpy as np

from mesh import unit
from surface import lattice, normal_grid, oval, strand


def lathe(m,joint,color,origin,profile,sides=36,closed=False):
    """A meridian from bottom pole to top pole, or a continuous tube."""
    points = np.asarray(profile,float)
    if closed:
        points = np.vstack([points,points[0]])
    u,v,faces = lattice(sides,len(points)-1)
    angle = (u-.5)*2*np.pi
    radius,level = points.T[:,:,None]
    p = np.stack([radius*np.sin(angle),level+0*u,radius*np.cos(angle)],-1)
    edge = unit(np.diff(points,axis=0))
    tangent = np.vstack([edge[0],edge[:-1]+edge[1:],edge[-1]])
    if closed:
        tangent[0] = tangent[-1] = edge[0]+edge[-1]
    dr,dy = tangent.T[:,:,None]
    n = unit(np.stack([dy*np.sin(angle),-dr+0*u,dy*np.cos(angle)],-1))
    for k in [0,-1]:
        if radius[k,0] == 0: n[k] = (0,-1 if k==0 else 1,0)
    return m.patch(p+origin,faces,joint,color,np.stack([u,1-v],-1),n)


def tube(m,joint,color,pos,r,h,bevel=.02,sides=32):
    q = min(bevel,r*.88,h*.96)
    profile = [(0,-h)]
    for part in (-1,1):
        for a in np.linspace(-np.pi/2,0,5) if part==-1 else np.linspace(0,np.pi/2,5):
            profile.append((r-q+q*np.cos(a),part*(h-q)+q*np.sin(a)))
    return lathe(m,joint,color,pos,[*profile,(0,h)],sides)


def ring(m,joint,color,pos,r,h,w,sides=36):
    contour = []
    for theta in np.arange(16)*(2*np.pi/16):
        c,s = np.cos(theta),np.sin(theta)
        contour.append((r+np.sign(c)*abs(c)**.64*w,np.sign(s)*abs(s)**.65*h))
    return lathe(m,joint,color,pos,contour,sides,True)


def rounded_outline(w,h,corner,n=5):
    r = min(w,h,corner)*.999
    out = []
    for step,(sx,sy) in enumerate(((1,1),(-1,1),(-1,-1),(1,-1))):
        origin = np.array([sx*(w-r),sy*(h-r)])
        t = (.5*np.pi)*(step+np.linspace(0,1,n+1))
        out.extend(origin+r*np.stack([np.cos(t),np.sin(t)],axis=-1))
    return np.array(out)


def inset(points):
    """Unit edge normals and constant-distance miter directions."""
    edge = unit(np.roll(points,-1,axis=0)-points)
    perp = edge[:,[1,0]]*[1,-1]
    norm = unit(perp+np.roll(perp,1,axis=0))
    return norm,norm/np.maximum(.27,(norm*perp).sum(axis=-1,keepdims=True))


def triangles(xy):
    # Ear clipping for the few nonconvex, beveled profiles. Reject a
    # collapsed face or an inset which self-intersects.
    result = []
    ids = list(range(len(xy)))
    def cross(a,b):
        return a[...,0]*b[...,1]-a[...,1]*b[...,0]
    while len(ids)>3:
        t = np.array(ids)
        for k, i in enumerate(t):
            left, right = t[k-1],t[(k+1)%len(t)]
            a,b,c = xy[left],xy[i],xy[right]
            if cross(b-a,c-a)<=1e-10: continue
            p = xy[t[(t!=left)&(t!=i)&(t!=right)]]
            if np.any((cross(b-a,p-a)>=-1e-10)&(cross(c-b,p-b)>=-1e-10)&
                      (cross(a-c,p-c)>=-1e-10)): continue
            result.append((left,i,right))
            ids.pop(k)
            break
        else: raise ValueError('Crossed profile at bevel')
    return np.asarray(result+[ids],np.int32)


def relief(m,joint,color,center,outline,d,lip,spin=0,pose=None,concave=False,steps=3):
    """Extrude the face in both directions. Use a quarter-circle roll on
    the two open loops. The triangular caps share their boundary normals.
    """
    q = np.asarray(outline)
    e0,e1 = q,np.roll(q,-1,axis=0)
    if (e0[:,0]*e1[:,1]-e0[:,1]*e1[:,0]).sum()<0:
        q = q[::-1].copy()
    n,miter = inset(q)
    lip = min(lip,d*.98)
    p,norm,uv = [],[],[]
    span = np.ptp(q,axis=0)
    for side in (-1,1):
        arc = np.linspace(-np.pi/2,0,steps+1) if side<0 else np.linspace(0,np.pi/2,steps+1)
        for a in arc:
            xy = q-miter*(lip*(1-np.cos(a)))
            z = (d-lip)*side+lip*np.sin(a)
            p.extend(np.column_stack([xy,np.full(len(n),z)]))
            relative = (xy-q.min(axis=0))/span-.5
            curve = np.array([.45,.264]) if color[3] in (25,33,29) else np.array([.18,.18])
            crown = relative*curve*np.sin(a)**2
            norm.extend(np.column_stack([np.cos(a)*n+crown,np.full(len(n),np.sin(a))]))
            uv.extend([.5+.25*side,.562]+relative*[.47,.844])
    num = len(q)
    i = np.arange(num)
    j = (i+1)%num
    wall = np.stack([i,j,i+num,j,j+num,i+num],-1)
    # Split both boundaries of the straight sidewall. Interpolating
    # between cap UVs would paint a second set of ticks on the side.
    bevel = np.delete(np.arange(2*steps+1),steps)
    faces = (wall[None,:,:]+num*bevel[:,None,None]).reshape(-1,3)
    offset = len(p)-num
    start = len(p)
    lengths = np.r_[0.,np.cumsum(np.linalg.norm(np.roll(q,-1,axis=0)-q,axis=1))]
    for row in range(2):
        at = num*(steps+row)
        ids = at+np.arange(num+1)%num
        p.extend([p[k] for k in ids])
        norm.extend([norm[k] for k in ids])
        uv.extend(np.stack([.012+.976*lengths/lengths[-1],np.full(num+1,.012+.084*row)],-1))
    a = start+np.arange(num)
    b = a+num+1
    belt = np.stack([a,a+1,b,a+1,b+1,b],-1).reshape(-1,3)
    faces = np.vstack([faces,belt])
    if concave:
        cap = triangles(q-miter*lip)
    else:
        cap = np.array([[0,k,k+1] for k in range(1,num-1)])
    faces = np.vstack([faces,cap[:,::-1],cap+offset])
    s,c = np.sin(spin), np.cos(spin)
    R = np.array([[c,s,0],[-s,c,0],[0,0,1]])
    if pose is not None: R = R@pose
    return m.patch(np.array(p)@R+center,faces,joint,color,np.array(uv),np.array(norm)@R)


def panel(m,joint,color,p,r,rounding,lip,spin=0,pose=None,n=5,steps=3):
    w,h,d = r
    return relief(m,joint,color,p,rounded_outline(w,h,rounding,n),
                  d,lip,spin,pose,steps=steps)


def smooth_poly(points,rounding,steps=5):
    """Short quadratic corners on an authored outline."""
    points = np.array(points)
    result = []
    for k,p in enumerate(points):
        a,b = points[k-1]-p,points[(k+1)%len(points)]-p
        u = a*min(.425,rounding/np.linalg.norm(a))
        v = b*min(.425,rounding/np.linalg.norm(b))
        t = np.linspace(0,1,steps+1)[:,None]
        result.extend(p+u*(1-t)**2+v*t*t)
    return np.asarray(result)


def capsule(m,joint,color,start,end,r,sides=8,rings=3):
    a,b = np.array(start),np.array(end)
    axis = unit(b-a)
    u = unit(np.cross(axis,np.array([0.,0.,1.] if abs(axis[2])<.95 else [1.,0.,0.])))
    v = np.cross(axis,u)
    s,t,tri = lattice(sides,rings*2+1)
    x = np.cos(2*np.pi*s)[...,None]*u+np.sin(2*np.pi*s)[...,None]*v
    f = (np.arange(rings+1)*np.pi*.5/rings)
    y = np.r_[f-.5*np.pi,f][:,None,None]
    normal = np.cos(y)*x+np.sin(y)*axis
    p = np.where(t[...,None]<.5,a,b)+normal*r
    return m.patch(p,tri,joint,color,np.stack([s,1-t],-1),normal)


def fillet(points,radius,steps=7):
    """Circular fillets. Preserve room for a second bevel on acute tips."""
    p = np.array(points)
    a,b = unit(np.roll(p,1,axis=0)-p),unit(np.roll(p,-1,axis=0)-p)
    half = np.arccos(np.clip((a*b).sum(axis=-1),-1,1))*.5
    edge = np.linalg.norm(np.roll(p,-1,axis=0)-p,axis=-1)
    r = np.minimum(radius,.49*np.minimum(edge,np.roll(edge,1))*np.tan(half))
    bisector = unit(a+b)
    perp = unit(b-a)
    theta = np.linspace(-1,1,steps+1)[None,:]*(np.pi/2-half)[:,None]
    center = p+bisector*(r/np.sin(half))[:,None]
    arc = perp[:,None,:]*np.sin(theta)[...,None]-bisector[:,None,:]*np.cos(theta)[...,None]
    return (center[:,None,:]+r[:,None,None]*arc).reshape(-1,2)
