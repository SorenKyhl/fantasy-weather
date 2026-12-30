"""Round, closed busts with fitted inserts and articulated enamel features.

The drawing helpers work in the same 310 point proof space as the guides.
The actual surface intersections, pivots and output coordinates are glTF.
"""
import numpy as np
from mesh import Mesh, unit
from surface import paint, oval, strand, lattice, normal_grid
from volume import Sculpt
from forms import panel


def vinyl(rgb, rough=.31, coat=.68, tag=36):
    return paint(*rgb,rough,coat,tag)


WHITE = vinyl([254,248,248],.38,.53)
FROST = vinyl([236,241,255],.36,.56)
NAVY = vinyl([36,41,76],.32,.72)
INK = vinyl([33,26,37],.52,.17,37)
EYE = vinyl([31,20,23],.18,.81,38)
PINK = vinyl([254,132,138],.42,.34,39)
GOLD = vinyl([255,186,13],.24,.89,40)
TEAL = vinyl([5,156,177],.31,.65)
TONGUE = vinyl([250,79,101],.36,.48)
TEETH = vinyl([255,242,215],.31,.39)
HEAD = 'portrait'


def curve(keys,n):
    """Uniform Catmull-Rom curve with clamped ends."""
    p = np.array(keys,dtype=float)
    p = np.concatenate([p[0:1],p,p[-1:]])
    t = np.linspace(0,len(p)-3,n)[:,None]
    index = np.minimum(np.floor(t[:,0]).astype(int),len(p)-4)
    f = t-index[:,None]
    a,b,c,d = [p[index+k] for k in range(4)]
    return b+.5*f*((c-a)+f*((2*a-5*b+4*c-d)+f*(3*(b-c)+d-a)))


def mesh_grid(m,joint,color,p,u,v,normal=None):
    sides,rows = p.shape[1]-1,p.shape[0]-1
    _,_,tri = lattice(sides,rows)
    n = normal_grid(p) if normal is None else normal
    # At pinched poles all meridians share the same normal.
    for j in [0,-1]:
        if np.ptp(p[j],axis=0).max()<1e-6:
            n[j] = unit(n[1 if j==0 else -2].mean(axis=0))
    return m.patch(p,tri,joint,color,np.stack([u,1-v],axis=-1),n)


class Face(Sculpt):
    def face(self,xy):
        start = np.concatenate((xy,np.zeros_like(xy[...,:1])),-1)
        return self.intersect(start,np.array([0.,0.,1.]),0,1.35)


class Portrait:
    def __init__(self,guide):
        self.m = Mesh()
        self.art = guide['art']
        self.f = {key:np.array(value) for key,value in guide['forms'].items()}
        self.notes = guide['notes']
        self.u = self.notes['unit']
        self.foot = self.notes['foot']
        self.m.joint('base',[0,0,0])
        origin = self.f['head'][0].copy()
        origin[1] -= self.f['head'][1,1]*.60
        self.m.joint(HEAD,origin)

    def p(self,x,y,z):
        return np.stack(np.broadcast_arrays(np.asarray(x)-155,self.foot-np.asarray(y),z),-1)/self.u

    def box(self,key):
        (x,y,z),(w,h,d) = self.f[key]*self.u
        return np.array([155+x,self.foot-y,z,w,h,d])

    def ball(self,tint,x,y,z,w,h,d,j=HEAD,n=22,r=13,spin=0,tilt=0):
        return oval(self.m,j,tint,self.p(x,y,z),np.array([w,h,d])/self.u,n,r,spin,tilt)

    def part(self,key,tint,**kw):
        return self.ball(tint,*self.box(key),**kw)

    def block(self,tint,x,y,z,w,h,d,corner,lip,spin=0,j='base',pose=None,n=5):
        panel(self.m,j,tint,self.p(x,y,z),np.array([w,h,d])/self.u,
              corner/self.u,lip/self.u,spin,pose,n=n)

    def volume(self,tint,items,n=62,r=37,j=HEAD,center=None):
        parts = [(self.f[k],blend/self.u) for k,blend in items]
        self.face = Face(parts)
        if center is None: center=parts[0][0][0]
        self.face.sculpt(self.m,j,tint,center,n,r)

    def skin(self,x,y,extra=0):
        # Undo projection at the depth of the inserted part. The profile
        # and the far side continue to be determined by the actual solid.
        d = self.p(x,y,0)[...,:2]
        scale = np.asarray(extra)[...,None]/self.u
        a = [0,1.08]
        p = self.face.face(d)
        f = a+(d-a)*(1-(p[...,2:]+scale)/14)
        p = self.face.face(f)
        p[...,2:] += scale
        return p

    def lens(self,color,x,y,w,h,rise=5,floor=1.1,spin=0,j=HEAD,n=26,r=7):
        # A convex insert that follows the actual curved, sometimes fluted,
        # head. Polar coordinates give each eye a stable UV highlight.
        u,v,tri = lattice(n,r+2)
        a = u*2*np.pi
        b = np.maximum(0,(v*(r+2)-2)/r)*np.pi*.5
        s,t = np.cos(a)*np.cos(b),np.sin(a)*np.cos(b)
        xx = w*s*np.cos(spin)-h*t*np.sin(spin)
        yy = -h*t*np.cos(spin)-w*s*np.sin(spin)
        xyz = self.skin(x+xx,y+yy,floor+rise*np.sin(b))
        # Return the rim into the face even on its foreshortened side.
        # Thin raised decals can otherwise appear detached in profile.
        xyz[1,:,2] -= .64/self.u
        xyz[0,:,2] -= (floor+3)/self.u
        xyz[0,:,:2] = .91*xyz[0,:,:2]+.09*xyz[-1,:,:2]
        normals = normal_grid(xyz)
        normals[-1] = unit(normals[-2].mean(axis=0))
        uv = np.stack([.5+.5*s,.5-.5*t],-1)
        return self.m.patch(xyz,tri,j,color,uv,normals)

    def lid(self,i):
        j = 'blink'+str(i)
        if j not in self.m.bones:
            x,y,_,_,_,_ = self.box('eye'+str(i))
            self.m.joint(j,self.skin(x,y,4),HEAD)
        return j

    def eyes(self,mat=EYE,bottom=1.3,rise=7):
        for i in range(2):
            x,y,_,w,h,_ = self.box('eye'+str(i))
            self.lens(mat,x,y,w,h,rise,bottom,j=self.lid(i))

    def stroke(self,tint,keys,lift=2,j=HEAD,n=18,k=10):
        x,y,width = curve(keys,n).T
        path = self.skin(x,y,lift)
        strand(self.m,j,tint,path,np.maximum(.01,width)/self.u,k)
        for i in (0,-1):
            if width[i]>.5:
                oval(self.m,j,tint,path[i],np.repeat(width[i]/self.u,3),k,6)

    def inset(self,tint,keys,lift=1,bow=2,j=HEAD,n=30,k=9):
        # Rounded sockets and lip inserts. Lower and upper boundaries move
        # independently so a smile can turn up more on one side.
        u,v,tri = lattice(n,k)
        x,top,bottom = curve(keys,n+1).T
        y = bottom+(top-bottom)*v
        z = lift+bow*np.sin(np.pi*v)*np.sin(np.pi*u)
        p = self.skin(x,y,z)
        # Finish the two lips around the opening with a rounded return.
        inset = np.array([0,0,(lift+2)/self.u])
        p = np.concatenate((p[:1]-inset,p,p[-1:]-inset))
        u,v,tri = lattice(n,k+2)
        normal = unit(np.cross(np.gradient(p,axis=1),np.gradient(p,axis=0)))
        normal[:,0] = normal[:,1]
        normal[:,-1] = normal[:,-2]
        self.m.patch(p,tri,j,tint,np.stack([u,1-v],-1),normal)

    def sweep(self,tint,keys,j=HEAD,n=20,k=12,up=(0,0,1)):
        x,y,z,w = curve(keys,n).T
        path = self.p(x,y,z)
        tangent = unit(np.gradient(path,axis=0))
        right = unit(np.cross(tangent,up))
        front = unit(np.cross(right,tangent))
        u,v,_ = lattice(k,n-1)
        b = (2*np.pi*u)[...,None]
        d = np.sin(b)*right[:,None,:]+np.cos(b)*front[:,None,:]
        points = path[:,None,:]+d*np.maximum(0,w)[:,None,None]/self.u
        mesh_grid(self.m,j,tint,points,u,v)

    def meridian(self,tint,profile,j='base',sides=44,flute=0,amount=.07):
        # Closed loft from the base to the crown. Sections are
        # x, y, z, half width, half depth in proof coordinates.
        u,v,_ = lattice(sides,len(profile)-1)
        x,y,z,w,d = np.array(profile).T[:,:,None]
        t = 2*np.pi*(u-.5)
        scale = 1+(amount*np.cos(flute*t) if flute else 0)
        p = self.p(x+w*np.sin(t)*scale,y,z+d*np.cos(t)*scale)
        return mesh_grid(self.m,j,tint,p,u,v)

    def bust(self,tint,top=226,w=None,x=None,depth=.79,flute=0,sides=44):
        cx,_,_,width,_,_ = self.box('bust')
        if x is None: x = cx
        if w is None: w = width
        profile = [(x,310,0,0,0)]
        for r,y in ((.93,310),(.98,309),(1,306)):
            profile.append((x,y,0,w*r,w*r*depth))
        for t in np.linspace(.02,np.pi/2,11):
            profile.append((x,302-(302-top)*np.sin(t),0,w*np.cos(t),w*depth*np.cos(t)))
        self.meridian(tint,profile,sides=sides,flute=flute)

    def collar(self,tint,y,w,d,h,slant=0,rib=1,j='base',sides=48,rows=12):
        u,v,_ = lattice(sides,rows)
        t,b = (u-.5)*2*np.pi,v*2*np.pi
        def shape(q):
            return np.sign(q)*np.abs(q)**rib
        r = 1-h*(1-shape(np.cos(b)))/w
        p = self.p(155+w*np.sin(t)*r,y+slant*np.cos(t)-h*shape(np.sin(b)),d*np.cos(t)*r)
        normal = normal_grid(p)
        normal[0]=normal[-1]=unit(normal[0]+normal[-1])
        mesh_grid(self.m,j,tint,p,u,v,normal)
