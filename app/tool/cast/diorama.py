"""Surface vocabulary for small printed, turned and cast parts.

Work in the coordinate system of the construction sheet until the last
step. All corners have real returns. Hidden faces matter on a turntable.
"""
from math import cos, sin, pi, radians

import numpy as np

from mesh import Mesh, unit
from surface import lattice, normal_grid, oval, paint, strand


# Mesh surface numbers are shared with Cast.metal. A finish does not
# create a material slot or an extra draw.
(CLAY, WINDOW, LIGHT, WATER, SNOW, LEAF, CHROME, SUN,
 RAIN, ICE, CLOUD, PEAK, LAGOON, STONE, STREET) = range(46,61)
FROST = 'e7f4ff'
CREAM = 'ffe3b6'
GOLD = 'ffb649'
GLASS = '1c4674'
BLUE = '25426a'
STEEL = '9bb6d9'
WOOD = '703d2f'


def enamel(tint,kind=CLAY):
    rough,coat = {
        CLAY:(.44,.21), WINDOW:(.66,.19), LIGHT:(.24,.31), WATER:(.17,.65),
        SNOW:(.42,.42), LEAF:(.42,.26), CHROME:(.16,.91), SUN:(.33,.09),
        RAIN:(.2,.4), ICE:(.24,.55), CLOUD:(.34,.34), PEAK:(.64,.24),
        LAGOON:(.195,.75), STONE:(.63,.14), STREET:(.22,.67),
    }[kind]
    return paint(*bytes.fromhex(tint),rough,coat,kind)


def rot(theta):
    a = radians(theta)
    return np.array(((cos(a),0,-sin(a)), (0,1,0), (sin(a),0,cos(a))))


def offset(center,d,angle):
    return center+np.array(d) @ rot(angle)


def pose(m,start,pivot,angle):
    mat = rot(angle)
    for part in m.verts[start:]:
        part['POSITION'][:] = (part['POSITION']-pivot) @ mat + pivot
        part['NORMAL'][:] = part['NORMAL'] @ mat


class Kit:
    def __init__(self,guide):
        self.m = Mesh()
        self.m.joint('base',[0,0,0])
        self.m.facades = {}
        self.notes = guide['notes']
        self.unit = self.notes['unit']
        self.bounds = {k:np.array(b)*self.unit for k,b in guide['forms'].items()}
        self.name = guide['art'][2:]
        self.rng = np.random.default_rng(2141)
        self.r = self.bounds['rim'][1,0]
        self.y = self.bounds['rim'][:,1].sum()

    def finish(self):
        for p in self.m.verts:
            p['POSITION'] /= self.unit
            # Amber bounced light from the western sky or the hot sun.
            if self.name in ('chicago','phoenix','sanantonio'):
                p['COLOR_0'][:,3] = 0
        for _,pivot,_ in self.m.bones.values():
            pivot /= self.unit
        return self.m

    def tint(self,key):
        return self.notes['tints'][key]

    def forms(self,prefix):
        return sorted((k for k in self.bounds if k.startswith(prefix)),
                      key=lambda k:int(k[len(prefix):]))

    def roof(self,key):
        (x,y,z),(w,h,d) = self.bounds[key]
        return x,y+h,z,w,d

    def ball(self,c,r,tint,kind=CLAY,n=9,rows=6,j='base',angle=0):
        return oval(self.m,j,enamel(tint,kind),c,np.broadcast_to(r,(3,)),n,rows,
                    rotate=radians(angle))

    def rod(self,path,r,tint,kind=CLAY,n=6,j='base'):
        direction = unit(np.gradient(np.array(path),axis=0))
        # Pick a least-parallel reference axis for horizontal members,
        # branches and wheel spokes as well as vertical masts.
        ref = np.eye(3)[np.argmin(abs(direction).max(axis=0))]
        return strand(self.m,j,enamel(tint,kind),path,r,n,ref)

    def post(self,x,z,low,high,r,tint,kind=CLAY,n=7,j='base'):
        return self.rod([(x,low,z),(x,high,z)],r,tint,kind,n,j)

    def patch(self,points,tri,uv,norm,tint,kind=CLAY,j='base',printwork=None):
        if printwork:
            self.m.facades[len(self.m.verts)] = printwork
            kind = WINDOW
        return self.m.patch(points,tri,j,enamel(tint,kind),uv,norm)

    def lathe(self,x,z,profile,tint,kind=CLAY,n=16,aspect=1,j='base',wave=None,
              printwork=None):
        """Low to high (y,radius) rings, with optional relief on the lip."""
        h,r = np.array(profile).T
        u,v,t = lattice(n,len(h)-1)
        a = 2*pi*(u-.5)
        p = np.stack([r[:,None]*np.sin(a)+x,h[:,None]+0*u,
                      aspect*r[:,None]*np.cos(a)+z],-1)
        if wave:
            wave(p,a,v)
        norm = normal_grid(p)
        for row,sign in ((0,-1),(-1,1)):
            if r[row] == 0:
                norm[row] = [0,sign,0]
        return self.patch(p,t,np.stack([u,1-v],-1),norm,tint,kind,j,printwork)

    def drum(self,x,z,lo,hi,r,tint,kind=CLAY,n=12,aspect=1,j='base',printwork=None):
        return self.lathe(x,z,[(lo,0),(lo,r),(hi,r),(hi,0)],tint,kind,n,aspect,j,
                          printwork=printwork)

    def block(self,c,dims,tint,kind=CLAY,angle=0,j='base',printwork=None,bevel=0):
        """A box with crisp roof, printed sides and optional cut corners.

        Share front and back prints. UV splits preserve piers and jambs even
        at the ends of long walls. Small rails keep just twelve triangles.
        """
        w,h,d = np.array(dims)*.5
        assert min(w,h,d)>0
        b = min(bevel,w*.7,d*.7)
        mat = rot(angle)
        a = [(w-b,d),(w,d-b),(w,-d+b),(w-b,-d),(-w+b,-d),(-w,-d+b),
             (-w,d-b),(-w+b,d)]
        if b == 0:
            a = a[::2]
        faces = []
        walls = []
        # Clockwise around the plan as seen looking down from +Y.
        for i,(x,z) in enumerate(a):
            xx,zz = a[i-1]
            p = [(xx,-h,zz),(x,-h,z),(xx,h,zz),(x,h,z)]
            n = unit(np.array([zz-z,0,x-xx]))
            if printwork and (not b or i%2==0):
                walls.append((p,n))
            else:
                faces.append((p,n))

        def quads(items,graphic):
            if not items:
                return
            pos,n = map(np.array,zip(*items))
            norm = n[:,None,:]+.088*pos/[w,h,d]
            tri = (np.arange(len(items))[:,None]*4+[0,1,2,2,1,3]).reshape(-1,3)
            uv = np.tile([[0,1],[1,1],[0,0],[1,0]],(len(items),1))
            self.patch(pos @ mat+c,tri,uv,unit(norm) @ mat,tint,kind,j,graphic)

        quads(walls,printwork)
        quads(faces,None)
        k = len(a)
        for sign in (1,-1):
            cap = np.array([(x,sign*h,z) for x,z in a])
            tri = np.stack([np.zeros(k-2),np.arange(1,k-1),np.arange(2,k)],-1)
            n = cap/[w,h,d]*[.073,1,.073]
            self.patch(cap @ mat+c,tri[:,::sign],cap[:,(0,2)]/[2*w,2*d]+.5,
                       unit(n) @ mat,tint,kind,j)

    def house(self,x,z,bottom,top,w,d,tint,cols,rows,angle=0,style='city',j='base',
              bevel=1.4):
        self.block((x,(bottom+top)/2,z),(w,top-bottom,d),tint,angle=angle,j=j,
                   printwork=(style,cols,rows),bevel=bevel)

    def extrude(self,points,z,d,tint,kind=CLAY,j='base'):
        """A convex face in XY with a solid return, e.g. a gable."""
        xy = np.array(points)
        x,y = xy.T
        if np.dot(x,np.roll(y,-1))-np.dot(y,np.roll(x,-1))<0:
            xy = xy[::-1]
        n = len(xy)
        uv = (xy-xy.min(axis=0))/np.maximum(1e-4,np.ptp(xy,axis=0))
        tri = np.array([(0,i,i+1) for i in range(1,n-1)])
        for side in (1,-1):
            self.patch(np.c_[xy,[z+side*d]*n],tri[:,::side],uv,[[0,0,side]]*n,
                       tint,kind,j)
        u,v,t = lattice(n,1)
        p = np.dstack((np.tile(np.vstack((xy,xy[0])),(2,1,1)),z+d*(2*v-1)))
        self.patch(p,t,np.stack([u,v],-1),normal_grid(p),tint,kind,j)

    def arc(self,c,r,tint,thick,kind=CLAY,span=(0,2*pi),steps=18,n=5,j='base'):
        phase = np.linspace(*span,steps+1)
        a,b = np.broadcast_to(r,(2,))
        self.rod(c+np.stack([a*np.cos(phase),b*np.sin(phase),phase*0],-1),
                 thick,tint,kind,n,j)
