"""The city kit. All dimensions refer to the physical island plan.

Details common to several designs live here. The northern and southern
city layouts have their own modules.
"""
from math import cos, pi, sin

import numpy as np

from diorama import (
    BLUE, CLAY, CLOUD, CREAM, FROST, GOLD, ICE, Kit, LEAF, LIGHT, PEAK,
    RAIN, SNOW, STEEL, STREET, WATER, WOOD, offset, pose,
)
from mesh import unit
from surface import lattice, normal_grid


class Town(Kit):
    def disc(self,tint,lip,kind,rock=None,rough=False,ledge=False):
        h,r = self.y,self.r
        rock = rock or self.tint('rock')
        def stone(p,a,v):
            q = np.sin(17*a+.56)+.47*np.cos(23*a-.64)
            p[...,1] += q*np.sin(pi*v)*1.35
            p[...,(0,2)] *= 1+(.012*np.sin(11*a+.15)+.007*q)[...,None]*np.sin(pi*v[...,None])
        radius = r
        if ledge:
            r *= .923
        self.lathe(0,0,[(0,0),(10,.43*r),(20,.66*r),(.4*h,.81*r),
                        (.54*h,.914*r),(.71*h,.985*r),(.89*h,r),(h-4,.98*r)],
                   rock,ICE if rough else CLAY,56,wave=stone)
        self.lathe(0,0,[(.72*h,r*.974),(.84*h,r*1.002),(h-4,r),(h-.6,r*.963),
                        (h-.45,r*.909)],lip,ICE if rough else kind,64,wave=stone)
        if ledge:
            r = radius*.985
            self.lathe(0,0,[(h*.824,r*.914),(h*.879,r*.953),(h*.934,r*.983),
                            (h-.58,r*.991)],lip,ICE if rough else kind,64,wave=stone)
        top = self.lathe(0,0,[(h-3,r*.991),(h,r*.96),(h+.04,r*.797),(h,r*.57),(h,r*.32),
                        (h,0)],tint,kind,64)
        if kind in (WATER,STREET):
            top['TEXCOORD_0'][:] = top['POSITION'][:,(0,2)]/(2*r)+.5

    def bank(self,ridge,tint,depth=5,kind=CLAY):
        # Cross-sections from a curved waterfront to the rear edge of
        # the plinth. Shore and retaining wall follow the very same path.
        r = self.r*.953
        x = np.linspace(-.99*r,.99*r,37)
        reach = np.sqrt(r*r-x*x)
        nose = np.clip(ridge(x),-reach+.4,reach)
        u,v,t = lattice(len(x)-1,5)
        z = np.stack([nose-1,nose,nose-1,nose*.74-.26*reach,
                      -reach+.4,-reach+.1])
        h = np.array([-1,depth-1,depth,depth,depth-1,-1])
        p = np.stack([x+0*u,self.y+h[:,None]+u*0,z],-1)
        n = np.cross(np.gradient(p,axis=1),np.gradient(p,axis=0))
        self.patch(p,t,np.stack([u,1-v],-1),unit(n),tint,kind)
        self.rod(p[2],1.09,CREAM if kind!=SNOW else FROST,kind,5)
        return p[2]

    def gems(self,inks,count=35,size=9,kind=CLAY,angles=(0,2*pi),height=.78,reach=.953):
        rng = self.rng
        for i,a in enumerate(np.linspace(*angles,count,endpoint=False)):
            rr = self.r*(reach+rng.uniform(-.026,.01))
            w,h,d = size*rng.uniform([.88,.69,.74],[1.78,1.16,1.18])
            y = self.y*height+rng.uniform(-.44,.39)*size
            self.ball((rr*sin(a),y,rr*cos(a)),(w,h,d),inks[i%len(inks)],kind,7,4)

    def ledges(self,inks,count=35,low=.51,high=.99,kind=CLAY,snow=False):
        # Faceted interlocking blocks with a wet bevel. Both inner rings
        # disappear into the footing. Front faces meet at shared angles.
        rng = self.rng
        steps = np.linspace(0,2*pi,count+1)
        steps[1:-1] += rng.uniform(-.24,.24,count-1)*2*pi/count
        for i,(a,b) in enumerate(zip(steps,steps[1:])):
            center = (a+b)/2
            width = (b-a)*.692
            base = self.y*(low+rng.uniform(-.076,.074))
            height = self.y*(high+rng.uniform(-.023,.021))-base
            if self.name=='seattle':
                height *= 1-.19*max(0,cos(center-.5))**3
            u,v,t = lattice(9,6)
            ring = u*2*pi
            contour = np.array([.33,.85,1,1,1,.84,.33])[:,None]
            radial = rng.uniform(.108,.128)
            spine = np.array([.675,.816,.888,.902,.909,.9,.84])[:,None]
            r = self.r*(spine+radial*contour*np.cos(ring)+.009*np.sin(center*17+v*7))
            a = center+width*contour*np.sin(ring)+.014*np.cos(v*4+i)
            y = base+height*(np.array([0,.09,.21,.57,.86,.952,.96])[:,None]+.053*np.cos(3*ring+i+v))
            pts = np.stack((r*np.sin(a),y,r*np.cos(a)),-1)
            self.patch(pts,t,np.stack([u,v],-1),normal_grid(pts),inks[i%len(inks)],kind)
            if snow and (i%4!=1) and height+base>self.y*.932:
                self.ball((self.r*.979*sin(center),base+height-1,self.r*.979*cos(center)),
                          (min(8.1,self.r*width*.68),4.06,min(8.1,self.r*width*.74)),
                          FROST,SNOW,8,4)

    def skyline(self,scheme='snow',style='city'):
        rng = self.rng
        edge,roof = {
            'snow': (STEEL,FROST),'evening': ('dc855d','f28f58'),
            'candy':('ffde9e','fff2da'),'blue':('5d8ada','a2cdff'),
            'sand': ('ec9865','ffdaa1'),
        }[scheme]
        for i,key in enumerate(self.forms('tower')):
            x,y,z,w,d = self.roof(key)
            theta = rng.uniform(-18,17)
            top = y-min(5.3,(y-self.y)*.2) if i%3==0 else y
            cols = max(2,round(w*(.586 if scheme=='evening' else .4)))
            floors = max(2,round((top-self.y)/6))
            if scheme=='evening' and i in (13,8,12):
                top -= [16,7,29][(13,8,12).index(i)]
                y = top
            self.house(x,z,self.y-.44,top,1.81*w,1.79*d,self.tint(key),
                       cols,floors,theta,style)
            if top<y:
                self.block((x,(top+y)*.5,z),(w*1.24,y-top,d*1.24),self.tint(key),
                           angle=theta,bevel=1.55)
            self.block((x,y+.4,z),(w*(1.95 if top==y else 1.41),1.6,
                                   d*(1.95 if top==y else 1.33)),roof,
                       SNOW if scheme=='snow' else CLAY,theta,bevel=1.54)
            if i%3!=1:
                for s in (-1,1):
                    a,b,c = offset([x,.5*(top+self.y),z],[s*w*.857,0,d*.844],theta)
                    self.block((a,b,c),(.83,top-self.y,1.04),edge,angle=theta)
            if i%2 or top!=y:
                for f in ([1,.73] if i%2 and floors>=7 else [1]):
                    self.block((x,self.y+(top-self.y)*f-.12,z),(1.88*w,.92,1.88*d),
                               roof if f==1 else edge,angle=theta)
            if i%4==0:
                self.ball((x,y+1.85,z),1.12,'ff6636',LIGHT,6,4)

    def cloud(self,dark):
        c,(w,h,d) = self.bounds['storm']
        j = self.m.joint('storm',c.copy())
        colors = ('2c4c82','365586','486999') if dark else ('70b0f1','93c6f4','cde3ff')
        for i,(x,y,z,a,b) in enumerate([
            (0,-.35,-.18,.74,.41),(-.75,-.42,.06,.24,.37),(.71,-.36,.08,.29,.36),
            (-.46,-.157,.07,.35,.646),(.45,.05,-.1,.336,.58),
            (.074,.19,-.04,.461,.821),(-.15,-.19,.49,.397,.73),
            (.38,-.383,.49,.342,.616),(-.52,-.44,.48,.284,.53)]):
            self.ball(c+[x*w,y*h,z*d],(w*a,h*b,d*min(1.27,a*2.37)),
                      colors[(0,1,0,2,1,2,1,0,1)[i]],CLOUD,18,11,j)

    def weather(self,count,x,radius,bottom,top,depth,frost=False):
        # All six vertices of one drop carry the same clock phase.
        # Store offsets from its middle for a tapered birth and death.
        rng = self.rng
        for _ in range(count):
            dx = rng.uniform(-1,1)
            c = [x+dx*radius, rng.uniform(bottom,top)-abs(dx)**3*15,
                 rng.uniform(*depth)]
            r = rng.uniform(.47,1.12) if frost else rng.uniform(.46,.87)
            size = [r,r,r] if frost else [r*.58,r*4.87,r*.58]
            piece = self.ball(c,size,'edfcff' if frost else '56bdff',RAIN,4,2,
                              angle=0 if frost else -12)
            piece['COLOR_0'][:,3] = rng.integers(0,255)
            piece['COLOR_0'][:,:3] = np.rint(128+(3200/self.unit)*(piece['POSITION']-c))
            piece['_SURFACE'][:,0] = 96 if frost else 51

    def peak(self,key):
        (x,mid,z),(w,h,d) = self.bounds[key]
        u,v,t = lattice(44,9)
        a = 2*pi*u
        # Sculpt crests and shaded gullies in concentric contour rings.
        folds = .12*np.cos(7*a)+.077*np.cos(13*a+.73)+.11*np.sin(19*a-v*1.25)
        r = (1-v)**.75*(1+folds+.057*np.sin(21*a+8*v))
        y = self.y+(mid+h-self.y)*(v+np.sin(pi*v)*(.58*folds+.049*np.cos(3*a)))
        p = np.stack([x+(np.sin(a)*r+.13*np.sin(pi*v))*w,y,z+np.cos(a)*r*d],-1)
        # The skirt terminates at the rocky shore, even on the
        # back of the island where the source leaves depth unresolved.
        radius = np.linalg.norm(p[...,(0,2)],axis=-1)
        p[...,(0,2)] *= np.minimum(1,(self.r*.927+7*v)/np.maximum(.1,radius))[...,None]
        normals = normal_grid(p)
        normals[-1] = [0,1,0]
        # Bias exposed ridges blue. A second level of rock and snow is
        # baked at higher frequency than the mesh.
        vtx = self.patch(p,t,np.stack([u,1-v],-1),normals,'6688b7',PEAK)
        vtx['_SURFACE'][:,3] = (202+168*folds).clip(102,255).ravel()

    def pine(self,x,z,h,w,snow=True):
        y = self.y+3
        self.post(x,z,y-5,y+.43*h,w*.175,WOOD,n=5)
        def skirts(p,a,v):
            radial = 1+.124*np.cos(a*5.0+i)*np.sin(pi*v)
            p[...,0] = x+(p[...,0]-x)*radial
            p[...,2] = z+(p[...,2]-z)*radial
            p[...,1] += w*(.074*np.sin(4*a+i)+.053*np.cos(6*a-i))*np.sin(pi*v)
        for i in range(4):
            b = y+h*(.082+.177*i)
            r = w*(1-i*.161)
            last = b+.394*h
            self.lathe(x,z,[(b,0),(b+.68,r),(b+.131*h,r*.78),(last,0)],
                       ('13434c','10564f','136f56','2b815e')[i],LEAF,11,wave=skirts)
            if snow:
                self.lathe(x,z,[(b+.129*h,.68*r),(b+.135*h,.856*r),
                                (b+.185*h,.742*r),(last+1.13,0)],'cee5ff',SNOW,12,wave=skirts)
                for a in np.arange(5)*2*pi/5+i:
                    self.ball((x+.685*r*sin(a),b+.153*h,z+.685*r*cos(a)),
                              (r*.302,h*.053,r*.304),'d5edff',SNOW,6,3)

    def trees(self,snow=True):
        for key in self.forms('fir'):
            x,y,z,w,_ = self.roof(key)
            self.pine(x,z,y-self.y,w*1.28,snow)

    def lamp(self,x,z,h=21,size=1,tint=BLUE):
        b = self.y
        self.lathe(x,z,[(b,1.9*size),(b+.31*h,1.23*size),(b+.39*h,.71*size),
                        (b+h-3,.65*size),(b+h-2,1.89*size)],tint,n=6)
        self.ball((x,b+h,z),(2.05*size,2.9*size,2.05*size),'ffb240',LIGHT,7,4)
        self.lathe(x,z,[(b+h+1.88*size,2.83*size),(b+h+4.21*size,.14)],tint,n=6)

    def ferris(self):
        c,(w,h,_) = self.bounds['wheel']
        x,y,z = c
        j = self.m.joint('wheel',c.copy())
        for s in (-1,1):
            self.rod([(x+s*w*.687,self.y,z),(x,y,z+1.5*s)],.912,CREAM,n=5)
        self.ball(c,(2.6,2.6,3.6),'ffbb61',LIGHT,8,5)
        self.arc(c,w,CREAM,.83,steps=28,j=j)
        self.arc(c,w*.875,'ff9d4b',.37,LIGHT,steps=25,n=4,j=j)
        for i in range(16):
            a = i*2*pi/16
            edge = c+[w*cos(a),w*sin(a),0]
            self.rod([c,edge],.302,CREAM if i%2 else GOLD,CLAY,4,j)
            self.ball(edge,1.153,'ffc057' if i%3 else 'fff4df',LIGHT,6,4,j)


def vessel(p,key,ferry=True):
    (x,y,z),(w,h,d) = p.bounds[key]
    j = p.m.joint('ferry',[x,y,z])
    start = len(p.m.verts)
    y = p.y+1
    p.lathe(x,z,[(y-2,0),(y-2,w*.86),(y+1,w*.97),(y+3,w),(y+4,w),(y+4,0)],
            'f5eacc' if ferry else 'ec6733',n=18,aspect=d/w,j=j)
    p.block((x,y+4,z),(w*1.86,1.83,d*2.09),'1c5b8b' if ferry else '12639a',
            j=j,bevel=2)
    p.house(x,z,y+4,y+10,w*1.49,d*1.51,'156196' if ferry else '92343e',
            8,1,style='shop' if ferry else 'city',j=j,bevel=1.17)
    p.block((x,y+10.5,z),(1.74*w,1.72,2*d),FROST if ferry else 'ffce3c',
            j=j,bevel=2)
    if ferry:
        p.house(x-2,z,y+11,y+15,w*.84,d*1.28,'f6fcff',5,1,j=j)
        p.post(x,z,y+14,y+24,.64,STEEL,j=j)
        p.ball((x,y+24,z),.96,'ff6642',LIGHT,6,4,j)
        for a in (-.61,.57):
            p.post(x+w*a,z,y+11,y+16,1.61,'ed5430',j=j)
    else:
        p.lathe(x,z,[(y+11,w*.9),(y+14,w*.78),(y+15,0)],'be2f1f',
                n=16,aspect=d/w*1.15,j=j)
    if not ferry:
        for q in np.linspace(-w*.77,w*.77,8):
            p.post(x+q,z+d,y+6,y+11,.54,WOOD,n=5,j=j)
        for part in p.m.verts[start:]:
            part['POSITION'][:,1] = y+1+(part['POSITION'][:,1]-y)*1.37
    pose(p.m,start,[x,y,z],8 if ferry else 17)


def bush(p,x,y,z,r,leaves,snow=False):
    for i in range(7):
        a = i*1.047
        center = np.array((x,y,z))+r*np.array([.62*cos(a),-.09,.57*sin(a)] if i<6 else [0,.37,0])
        p.ball(center,(r*.693,r*.74,r*.661),leaves[i%len(leaves)],LEAF,7,4)
        if snow and i%2==0:
            p.ball(center+[0,.52*r,0],(.61*r,.31*r,.61*r),FROST,SNOW,7,4)


def waterway(p,keys,width,tint,edge,kind=CLAY,wall=3):
    """One curved channel with a continuous, elevated curb on either side."""
    # Catmull-Rom centre line, with repeated end points.
    line = np.array([keys[0],*keys,keys[-1]])
    t = np.linspace(0,1,7,endpoint=False)[:,None]
    path = []
    for a,b,c,d in zip(line,line[1:],line[2:],line[3:]):
        path.append(b+.5*t*(c-a+t*(2*a-5*b+4*c-d+t*(-a+3*b-3*c+d))))
    x,z = np.vstack([*path,line[-1]]).T
    tangent = unit(np.gradient(np.stack((x,z),-1),axis=0))
    cross = tangent[:,::-1]*[-1,1]
    u,v,tri = lattice(len(x)-1,5)
    h = p.y+1.49
    pos = np.stack([x+cross[:,0]*(1-2*v)*width,u*0+h,z+cross[:,1]*(1-2*v)*width],-1)
    extent = np.linalg.norm(pos[...,(0,2)],axis=-1)
    pos[...,(0,2)] *= np.minimum(1,p.r*.958/np.maximum(.1,extent))[...,None]
    uv = pos[...,(0,2)]/(2*p.r)+.5
    p.patch(pos,tri,uv,np.broadcast_to([0,1,0],pos.shape),tint,WATER)
    for side in (0,-1):
        pts = pos[side]
        # Shorten the curb where the water meets the edge of the plinth.
        pts = pts[np.linalg.norm(pts[:,(0,2)],axis=-1)<p.r*.955]
        if len(pts)>=3:
            p.rod(pts+[0,wall*.17,0],wall,edge,kind,8)
    return pos


def cupola(p,x,z,base,y,r,tint,roof):
    mid = base+(y-base)*.49
    p.lathe(x,z,[(base-1,r),(mid,r)],tint,n=18,printwork=('arch',13,1))
    p.drum(x,z,mid-1,mid+1,r+1.52,CREAM,n=18)
    for a in np.linspace(0,2*pi,14,endpoint=False):
        p.post(x+r*sin(a),z+r*cos(a),base,mid,.92,CREAM,n=5)
    dome = [(mid,r),(mid+(y-mid)*.23,.94*r),(mid+(y-mid)*.51,r*.67),
            (mid+(y-mid)*.65,r*.23),(mid+(y-mid)*.7,0)]
    p.lathe(x,z,dome,roof,ICE,20)
    for a in np.linspace(0,2*pi,8,endpoint=False):
        p.rod([(x+q*sin(a),h,z+q*cos(a)) for h,q in dome],.49,CREAM,n=4)
    p.post(x,z,dome[-1][0]-1,y,(1.34,.49),GOLD,n=6)
    p.ball((x,y,z),1.24,CREAM,LIGHT,6,4)
