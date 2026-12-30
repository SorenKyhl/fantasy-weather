"""Paper medallions of Miami, Phoenix, San Antonio and New Orleans."""
from math import cos, pi, sin, sqrt

import numpy as np

from diorama import (
    BLUE, CLAY, CREAM, FROST, GLASS, GOLD, ICE, LAGOON, LEAF, LIGHT, STEEL,
    STONE, STREET, SUN, WOOD, pose,
)
from mesh import unit
from surface import lattice
from town import bush, cupola, vessel, waterway


def palm(p,c,w,bend,animate=False,leaves=10):
    x,y,z = c
    joint = p.m.joint('palm',np.array(c)) if animate else 'base'
    trunk = np.linspace(0,1,11)
    xx = x+bend*(1-trunk)-abs(bend)*.64*np.sin(pi*trunk)
    yy = p.y+(y-p.y)*trunk
    path = np.stack([xx,yy,trunk*0+z],-1)
    r = .132*w*(1.23-trunk*.56)
    p.rod(path,r,'804129',n=8)
    for i in range(1,10,2):
        p.rod([path[i]+[0,-1.51,0],path[i]+[0,.39,0]],[r[i]*1.11,r[i]*1.04],'bf7034',n=7)
    for i in range(leaves):
        a = i*2*pi/leaves
        size = w*(1-.189*(i%2)+.114*cos(a*3))
        u,v,t = lattice(4,6)
        # Curved folded leaves. A central rib catches the key light.
        along = v*size
        reach = (u-.5)*.63*size*(.04+np.sin(pi*v)**.51)
        drop = .43+.56*(i%2)
        h = size*(v*(1.96+.18*cos(a*3))-v*v*(1.68+drop))-.546*abs(reach)
        pts = np.stack([x+along*cos(a)+reach*sin(a),y+h,z+along*sin(a)-reach*cos(a)],-1)
        n = unit(np.cross(np.gradient(pts,axis=0),np.gradient(pts,axis=1)))
        p.patch(pts,t[:,::-1],np.stack([u,v],-1),n,
                ('316726','115941','57972d','144d3d','79a030')[i%5],LEAF,joint)
        if i%3==0:
            p.rod(pts[:,2],np.linspace(.68,.11,7),'bed735',LEAF,4,joint)
    for i in (-1,0,1):
        p.ball((x+2.3*i,y-2,z+1),(2.42,3.1,2.17),'99622c',LEAF,6,4,joint)


def awning(p,x,y,z,r,ink):
    p.post(x,z,p.y+1,y,1,CREAM)
    for i in range(10):
        a = i*pi*.2
        u,v,t = lattice(2,4)
        b = a+.2*pi*u
        radial = r*np.cos(v*pi*.5)
        height = r*.53*np.sin(v*pi*.5)-.87*np.sin(u*pi)
        pts = np.stack([x+radial*np.sin(b),height+y-r*.47,z+radial*np.cos(b)],-1)
        n = unit(np.stack([np.sin(b),.59+v*2,np.cos(b)],-1))
        p.patch(pts,t,np.stack([u,v],-1),n,ink if i%2==0 else CREAM)


def beach(p):
    h,r = p.y,p.r
    p.lathe(0,0,[(0,0),(10,.5*r),(17,.666*r),(25,.75*r),(.36*h,.795*r)],
            '346687',ICE,n=64)
    def breakers(pts,a,v):
        q = np.sin(16*a+3*v)+.41*np.cos(32*a-3*v)+.8*np.sin(7*a-7*v)
        pts[...,1] += 1.39*q*np.sin(pi*v)
        pts[...,(0,2)] *= 1+.009*q[...,None]
    p.lathe(0,0,[(.24*h,r*.707),(.417*h,r*.934),(.64*h,r*.993),(.763*h,r),
                 (.867*h,r*.992),(.98*h,r*.946),(h,r*.899)],'00ccc8',LAGOON,80,wave=breakers)
    p.lathe(0,0,[(.898*h,r*.949),(.991*h,r*.904),(h,r*.823),
                 (h+1,r*.46),(h+1,0)],'eec58b',CLAY,64)
    # Cusp of blown foam follows the very same cast edge.
    for i in range(74):
        a = i*2*pi/74
        rr = r*(.932+.015*sin(9*a))
        p.ball((rr*sin(a),h*.949+1.52*sin(14*a),rr*cos(a)),
               (7,3.21,7),'9ff8ff',ICE,7,4)
    rng = p.rng
    for a in (.61,-.54,1.49,-1.52,2.1):
        for _ in range(6):
            rr = r*rng.uniform(.812,.885)
            q = a+rng.uniform(-.077,.077)
            p.ball((rr*sin(q),h-.68,rr*cos(q)),rng.uniform(4,7.8,3),'9f8675',CLAY,7,4)


def deco(p,key):
    x,y,z,w,d = p.roof(key)
    trim,ink,shade = {
        'ocean':('049fb3','6fcfdd','92e3d5'),
        'pink': ('f23f38','ff87a4','e05062'),
        'mint': ('286fbc','61cedd','9398ff'),
    }[key]
    h = p.y+4
    p.house(x,z,h,y-11,w*1.64,2*d,ink,6,4,style='city')
    for s in (-1,1):
        xx,zz = x+w*.715*s,z+d*.53
        p.lathe(xx,zz,[(h,w*.464),(y-13,w*.464)],ink,n=16,printwork=('city',13,4))
        p.drum(xx,zz,y-13,y-5,w*.46,shade,n=15)
        for yy in np.linspace(h+4,y-13,5):
            p.drum(xx,zz,yy-1.83,yy+1.31,w*.52,ink,n=14)
            p.drum(xx,zz,yy,yy+1,w*.54,CREAM,n=14)
    for i in range(3):
        p.block((x,y-12+i*5,z),(w*(1.66-i*.23),6,d*1.92),shade if i else ink,bevel=3)
        p.block((x,y-9+i*5,z),(w*(1.75-i*.23),1.18,d*2),CREAM,bevel=3)
    for q in np.linspace(h+4,y-13,5):
        p.block((x,q,z+d),(w*1.68,2.83,3),ink)
        p.block((x,q+1,z+d),(w*1.73,1.37,3.51),CREAM)
    if key=='ocean':
        for i in range(-2,3):
            cap = y+4-5*abs(i)
            p.block((x+i*3.39,(h+cap)*.5,z+d+3),(3.45,cap-h,6),CREAM if i%2 else ink,bevel=1.3)
        p.ball((x,y-16,z+d+6),(4.85,4.85,1.75),trim,ICE,11,7)
        p.ball((x,y-16,z+d+7),(3.13,3.13,1.7),GOLD,LIGHT,11,7)
    elif key=='mint':
        for q in np.arange(h+15,y-19,16):
            p.ball((x-5,q,z+d+3),(4.6,4.6,1.09),CREAM,ICE,10,5)
            p.ball((x-5,q,z+d+4),(3.27,3.27,1.13),GLASS,ICE,10,5)
    elif key=='pink':
        for i in range(3):
            p.block((x-w*.515+5*i,(y+h-5*i)*.5,z+d+2),(2.1,y-h-5*i,5),trim,bevel=.7)
    p.house(x,z+d+6,h,h+22,w*1.11,10,trim,4,1,style='shop')
    if key=='ocean':
        p.block((x,h+10,z+d+11.25),(11,15,1.71),'cd8535')
        p.block((x,h+10,z+d+12.14),(9,14,1.43),'ffac4e',LIGHT)
        for floor in range(4):
            p.block((x,h+3.2+floor,z+d+16-floor),(16,1.12,10-floor),CREAM)
    p.block((x,h+21,z+d+9),(w*1.85,5,21),trim,bevel=1.37)
    for s in (-1,1):
        p.post(x+s*w*.61,z+d+16,h,h+21,1.62,trim,n=7)
        p.ball((x+s*w*.697,h+11,z+d+14),2.33,'ffbb4a',LIGHT,7,4)


def miami(p):
    beach(p)
    p.drum(0,-12,p.y-1,p.y+5,p.r*.798,'a8907f',n=44,aspect=.76)
    p.drum(0,-12,p.y+5,p.y+7,p.r*.81,'d48d5d',n=44,aspect=.76)
    p.skyline('candy','city')
    for k in ('mint','pink','ocean'):
        deco(p,k)
    p.cloud(False)
    p.weather(217,0,105,p.y+34,p.y+148,(-36,-6))
    for i,key in enumerate(p.forms('fronds')):
        c,r = p.bounds[key]
        palm(p,c,r[0],[10,14,-11,-12,-9][i],i==1,14)
    (x,y,z),(w,_,_) = p.bounds['parasol']
    z -= 4
    awning(p,x,y+1,z,w,'ff583a')
    for xx,zz in [(-114,18),(-104,41),(-48,42),(-27,55),(16,53),(82,43),(110,13)]:
        bush(p,xx,p.y+10,zz,5.6,['256936','7f9a28','377039'])
    for sign in (-1,1):
        for i in range(6):
            angle = sign*(.678+p.rng.uniform(-.113,.135))
            p.ball((123*cos(angle-pi/2),p.y-32+p.rng.uniform(-9,3),123*cos(angle)),
                   p.rng.uniform(6,12,3),'32768a',ICE,8,5)
    # Narrow highlight where street meets the wet sand.
    p.drum(0,-12,p.y+5.91,p.y+7.63,p.r*.806,'83849a',ICE,n=46,aspect=.756)
    for dx in [-9,7]:
        a = x+dx+11
        p.block((a,p.y+5,z+7),(11,2.3,17),'1354af',bevel=1.5)
        p.block((a,p.y+9,z-2),(11,8,2),'1673ce',bevel=.67)
        for s in (-1,1):
            p.rod([(a+s*5,p.y+12,z-9),(a+s*5,p.y+4,z+5),(a+s*5,p.y+1,z+17)],
                  .85,CREAM,n=5)
    for xx in [53,81]:
        awning(p,xx,p.y+26,51,10,'fd5735')
    x,roof,z,w,d = p.roof('hut')
    x,z = x-5,z-9
    p.house(x,z,p.y+15,roof-4,w*2,d*2,'13bfdc',4,1,style='shop')
    p.block((x,p.y+14,z),(w*2+5,3,2*d+4),FROST)
    p.block((x,roof-3,z),(2*w+5,3,2*d+3),'3bd4fa',bevel=2)
    for a in [-1,1]:
        for b in [-1,1]:
            p.post(x+w*.83*a,z+b*d*.72,p.y,p.y+16,.95,CREAM)
        p.rod([(x-w-11,p.y,z+8*a),(x-w,p.y+15,z+8*a)],.98,CREAM,n=6)
    for k in range(6):
        p.block((x-w-11+k*2,p.y+2+k*2.38,z),(2.5,.73,16),CREAM)


def solar(p,tint):
    pos,r = p.bounds['disc']
    sun = p.m.joint('sunset',pos.copy())
    p.ball(pos,r*.968,tint,SUN,32,20,sun)


def mesa(p):
    (x,y,z),(w,h,d) = p.bounds['butte']
    for i,(a,b,s,k) in enumerate([
        (0,0,.71,1),(.55,-.1,.57,.68),(.81,.15,.44,.32),(-.6,0,.65,.53),
        (.04,.87,.73,.31),(-.44,.67,.44,.69),(.42,.66,.47,.55)]):
        top = y+h*k
        xx,zz = x+a*w,z+b*d
        radius = s*w
        def stratum(pts,angle,v):
            amp = 1+.081*np.cos(5*angle+.5*i)+.044*np.sin(7*angle+2*v)
            pts[...,0] = xx+(pts[...,0]-xx)*amp
            pts[...,2] = zz+(pts[...,2]-zz)*amp
        for j,(lo,hi) in enumerate(zip([0,.47,.69,.87],[.47,.69,.87,1])):
            shelf = (top-p.y)
            low,high = p.y+lo*shelf,p.y+hi*shelf
            rr = radius*(1.31-.92*lo)
            top_r = rr-.16*radius
            p.lathe(xx,zz,[(low-2,rr),(low+3,rr*.952),(high-1,top_r),(high,top_r*.91),
                           (high,0)],('a33525','c34428','e05927','d04b2d')[j],CLAY,
                    n=14,aspect=.82,wave=stratum)


def desert(p):
    y,r = p.y,p.r
    def sandstone(pts,a,v):
        q = np.sin(4*a)+.75*np.sin(7*a+1.1)+.37*np.cos(9*a+v)
        pts[...,1] += (3.5*np.sin(a*3+v)+3.12*np.cos(4*a+2*v))*np.sin(pi*v)
        pts[...,(0,2)] *= 1+.026*q[...,None]*np.sin(pi*v[...,None])
    for lo,hi,bottom,top,ink in [(0,.49,0,.897,'9f3b28'),(.32,.72,.726,.921,'b43a29'),
                                 (.52,.968,.753,.922,'af4030')]:
        p.lathe(0,0,[(lo*y,r*bottom),((lo+hi)*y*.5,r*top*.934),
                     (hi*y-3,r*top),(hi*y,r*top*.965),(hi*y,r*top*.84)],
                ink,n=58,wave=sandstone)
    p.lathe(0,0,[(y*.835,r*.929),(y-4,r*.984),(y+1,r*.93),(y,0)],'f5aa66',n=63)
    p.ledges(['a63d27','b74c2b','b3422b','b83f2d','923726'],25,.526,.876)
    waterway(p,[(23,123),(66,102),(102,67),(113,26)],18,'197ec5','ef9951',wall=1.67)


def cactus(p):
    x,y,z,w,d = p.roof('saguaro')
    r = w*.351
    ink = '40853d'
    def rib(pts,a,v):
        factor = 1+.038*np.cos(a*11)
        pts[...,0] = x+(pts[...,0]-x)*factor
        pts[...,2] = z+(pts[...,2]-z)*factor
    p.lathe(x,z,[(p.y,r*.86),(p.y+37,r),(y-10,r*1.13),(y-4,r*.91),
                  (y-1,r*.56),(y,0)],ink,LEAF,n=33,wave=rib)
    for a in np.arange(11)*2*pi/11:
        p.rod([(x+r*q*sin(a),h,z+r*q*cos(a)) for h,q in
               [(p.y,.91),(p.y+37,1.04),(y-10,1.17),(y-4,.965),(y-1,.619)]],
              .47,'89ab39',LEAF,4)
    for s in [-1,1]:
        dx = s*w*.889
        b = y-48+s*3
        pts = [(x,b,z),(x+dx*.61,b+1,z),(x+dx*.89,b+5,z),(x+dx,b+11,z),
               (x+dx,y-20,z),(x+dx,y-16,z),(x+dx,y-14,z)]
        p.rod(pts,[5.52,5.71,6,6,6,4.71,.1],ink,LEAF,n=13)
        for a in [-3,1,4]:
            p.rod(np.array(pts[:-1])+[a,0,sqrt(36-a*a)],.48,'7cab38',LEAF,5)
    for xx,zz,r in [(-74,77,12),(-34,92,11)]:
        p.ball((xx,p.y+15,zz),(r,17,r),'5d923b',LEAF,13,8)
        for a in np.arange(9)*pi*2/9:
            p.rod([(xx+sin(a)*r*cos(v),p.y+15+17*sin(v),zz+cos(a)*r*cos(v))
                   for v in np.linspace(-1.39,1.38,7)],.71,'abb63e',LEAF,n=4)
        for a in range(6):
            p.ball((xx+cos(a)*3.7,p.y+32,zz+sin(a)*3.7),(2.64,3.21,2.18),
                   'fc5342',CLAY,7,4)


def aloe(p,x,z,r):
    for i in range(9):
        a = i*pi*2/9
        dx,dz = r*sin(a),r*cos(a)
        p.rod([(x,p.y,z),(x+.41*dx,p.y+.81*r,z+.41*dz),
               (x+dx,p.y+(.94+.67*(i%2))*r,z+dz)],
              [r*.15,r*.31,.17],'228578' if i%2 else '41973f',LEAF,6)


def adobe(p):
    x,y,z,w,d = p.roof('adobe')
    start = len(p.m.verts)
    sand = 'fbad66'
    p.block((x,(y+p.y)*.5,z),(2*w,y-p.y,2*d),sand,bevel=5)
    p.block((x-7,y+4,z-4),(1.46*w,11,d*1.38),sand,bevel=2)
    p.block((x-9,y+11,z-6),(w,6,d*.86),'dc7f49',bevel=2)
    p.block((x,y,z),(2*w+3,4,2*d+3),'fdbb70',bevel=5)
    p.block((x-11,p.y+18,z+d+2),(47,2.14,4.93),'8d492a',bevel=2)
    p.block((x-15,p.y+33,z+d+1),(35,1.63,1.47),WOOD)
    for q in (-22,-10):
        p.block((x+q,p.y+32,z+d+1),(3,32,1.57),sand)
    for dx in [-37,-26,-15,3,15,27,39]:
        p.rod([(x+dx,y-9,z+d-1),(x+dx,y-9,z+d+6)],2.02,'72402c',n=6)
        p.ball((x+dx,y-9,z+d+6),1.98,WOOD,CLAY,7,5)
    for s in [-1,1]:
        p.house(x-16,z+s*(d-.26),p.y+19,p.y+47,38,1.22,'d57d45',3,1,
                style='deco',bevel=.25)
        p.block((x+s*(w-.51),p.y+32,z),(1.46,21,12),WOOD)
        p.block((x+s*(w+.27),p.y+32,z),(1.33,18,9),'ffac39',LIGHT)
    dx = x+19
    front = z+d
    p.block((dx,(p.y+y)*.5,front),(33,y-p.y,7),'e18d4a',bevel=3)
    p.block((dx,p.y+17,front+4),(17,32,1.93),'713629')
    p.ball((dx,p.y+33,front+4),(8.5,10,.95),'713629',CLAY,13,7)
    p.arc([dx,p.y+33,front+5],(10.2,12),sand,2.23,span=(0,pi))
    for s in (-1,1):
        p.block((dx+10*s,p.y+16,front+5),(4,34,3),sand,bevel=1)
        p.ball((dx+14*s,p.y+31,front+4),(2.27,4.8,2.11),'ff912b',LIGHT,8,4)
    p.block((dx,p.y+29,front+5),(6.77,8,1),GOLD,LIGHT)
    for i in range(4):
        p.block((dx,p.y+2.2+i*2.96,front+13-i*2.4),(31-2*i,3,11),'ebac79',bevel=1)
    pose(p.m,start,[x,p.y,z],-13)
    x,y,z,w,d = p.roof('porch')
    p.house(x,z,p.y,y,2*w,2*d,'c56c2f',3,2,style='stone')
    p.block((x,y-4,z+9),(2*w+3,4,2*d+20),WOOD,bevel=2)
    for i in range(8):
        p.rod([(x-w+8*i,y,z),(x-w+8*i,y,z+d+30)],2.17,WOOD,n=6)
    for s in (-1,1):
        p.post(x+s*w*.79,z+d+13,p.y,y-4,2.05,WOOD)


def phoenix(p):
    desert(p)
    solar(p,'ff391a')
    mesa(p)
    p.skyline('sand','stone')
    xx,yy,zz,w,_ = p.roof('tower2')
    p.lathe(xx,zz+7,[(p.y,w*1.21),(yy,w*1.21)],'314878',n=16,
            printwork=('glass',14,10))
    for h in np.arange(yy,p.y+11,-6.7):
        p.drum(xx,zz+7,h,h+1.1,w*1.23,'dc9e66',n=17)
    for key in ('campanile','dome'):
        x,y,z,w,d = p.roof(key)
        p.house(x,z,p.y,y-14,2*w,2*d,'ec9652',2,3,style='arch')
        p.block((x,y-15,z),(2*w+3,2,2*d+2),CREAM,bevel=1.6)
        cupola(p,x,z,y-26,y,w*.79,'f8ba6e','2483dc')
    adobe(p)
    for x,y,z in [(-41,p.y+101,-7),(82,p.y+86,-6),(-103,p.y+73,-21)]:
        palm(p,[x,y,z],12,2,leaves=7)
    cactus(p)
    for x,z,r in [(-104,47,20),(-78,94,19),(-56,106,15),(-89,89,18),
                  (-43,108,11),(7,116,8),(104,36,11)]:
        p.ball((x,p.y+5,z),(1.36*r,r,.932*r),'b74529',CLAY,9,6)
        for i in range(3):
            center = np.array([x,p.y+1,z])+p.rng.uniform(-.63*r,.63*r,3)
            p.ball(center,(r*.677,r*.671,r*.837),'b84230' if i%2 else 'cf5532',CLAY,7,5)
    for x,z in [(-103,69),(-20,84),(-11,105),(75,43),(90,26),(-73,101)]:
        aloe(p,x,z,14.56)
    for x,z in [(-115,33),(-78,80),(-25,92),(-9,109),(8,108),(54,70),(88,40),
                (-83,-79),(-67,-85),(91,-67),(9,-104)]:
        bush(p,x,p.y+4,z,5,['577331','789332','3e5825'])


def lookout(p):
    x,top,z,w,d = p.roof('needle')
    (_,y,_),(r,h,_) = p.bounds['lookout']
    p.post(x,z,p.y,y,(6.8,4.52),'e2b681',n=11)
    for a in np.arange(6)*pi/3:
        p.rod([(x+6.79*sin(a),p.y,z+6.79*cos(a)),(x+4.73*sin(a),y,z+4.73*cos(a))],
              .86,'cd8353',n=5)
    p.lathe(x,z,[(y-11,6),(y-8,11),(y-4,r),(y+7,r),(y+9,7),(y+10,0)],'a95430',n=22)
    for y0 in [-7,2,5]:
        p.drum(x,z,y+y0,y+y0+1.5,r+1.24,CREAM,n=18)
    p.lathe(x,z,[(y-5,r+1),(y+2,r+1)],BLUE,n=21,printwork=('glass',19,1))
    p.post(x,z,y+8,top,.58,STEEL,n=6)
    p.ball((x,top,z),1.11,'ff742e',LIGHT,6,4)


def mission(p):
    x,y,z,w,d = p.roof('alamo')
    bottom = p.y+4
    front = z+d
    hue = 'ecbc81'
    # The central lunette and the ogee shoulders are silhouettes
    # through the entire depth of the limestone front.
    main = y-27
    p.block((x,(bottom+main)*.5,z),(w*2,main-bottom,d*2),hue,STONE,bevel=2)
    p.block((x,main+.5,z),(w*2+1,2.36,d*2+2),CREAM,bevel=1.8)
    p.block((x,main+4,z),(w*1.46,9,d*2),hue,STONE,bevel=2)
    for a in (-1,1):
        p.block((x+w*a,(bottom+main)*.5,z-3),(20,main-bottom-7,d+3),hue,STONE,bevel=2)
    p.block((x,main+8,z),(w*1.52,2.19,d*2+2),CREAM,bevel=1.82)
    crown = [(x-27,main+9),(x+27,main+9),(x+22,main+15),(x+15,main+17),
             (x+8,main+25),(x,main+28),(x-8,main+25),(x-15,main+17),(x-22,main+15)]
    p.extrude(crown,z,d,hue,STONE)
    for b in (-1,1):
        p.rod([(xx,yy,front if b==1 else z-d) for xx,yy in crown[1:]+crown[:1]],
              1.51,'ffd491',n=5)
    for floor in (bottom+5,bottom+46,bottom+50):
        p.block((x,floor,front+1),(54,3,10),'e7a75e',bevel=1.46)
    for s in (-1,1):
        for xx in (x+s*16,x+s*24):
            for lo,hi in ((bottom+5,bottom+46),(bottom+50,main+5)):
                p.lathe(xx,front+5,[(lo,3.83),(lo+4,3.88),(lo+6,2.39),
                        (hi-5,2.24),(hi-4,3.71),(hi,3.89)],'f9ce91',n=10)
        for yy in (bottom+21,bottom+60):
            xx = x+40*s
            p.block((xx,yy,front+.1),(8.52,14,1.21),'6f493b')
            p.block((xx,yy,front+1),(5.24,10,.95),'ffab3d',LIGHT)
            p.block((xx,yy,front+1.61),(1,11,.68),WOOD)
            p.block((xx,yy,front+1.61),(6,1,.68),WOOD)
    p.block((x,bottom+15,front),(21,31,2.4),'4b2824')
    p.ball((x,bottom+30,front+.31),(10.62,10,1.15),'4b2824',CLAY,14,7)
    p.arc([x,bottom+30,front+2],11.52,'bf7a49',1.94,span=(0,pi))
    p.block((x,bottom+16,front+1),(17,27,.975),'804734')
    p.block((x,bottom+16,front+1.56),(1,27,.51),'351925')
    for dx in (-7,-3,3,7):
        for k in (11,21):
            p.ball((x+dx,bottom+k,front+2),.59,'ffc266',CLAY,5,3)
    p.block((x,main-11,front),(11,17,3),WOOD)
    p.block((x,main-11,front+2),(7.55,12,1.94),GOLD,LIGHT)
    for i in range(4):
        p.block((x,p.y+1.1*i,front+8),(50-i*4,2.4,21-i*2),'f2d09b',bevel=1.5)


def cypress(p,key):
    x,y,z,w,d = p.roof(key)
    w *= 1.24
    h = y-p.y-7
    def ridges(pts,a,v):
        radial = 1+.136*np.cos(a*5+4*v)+.076*np.cos(11*a+5*v)
        pts[...,0] = x+(pts[...,0]-x)*radial
        pts[...,2] = z+(pts[...,2]-z)*radial
    p.post(x,z,p.y,p.y+15,1.61,WOOD)
    for i in range(4):
        r = w*1.39*(1-i*.182)
        low = p.y+5+i*h*.206
        p.lathe(x,z,[(low,0),(low+.055*h,r*.917),(low+.124*h,r),
                     (low+.26*h,r*.84),(low+.365*h,r*.45),(low+.39*h,0)],
                ('1c4938','295938','3d6726','55772e')[i],LEAF,n=13,wave=ridges)


def walk(p):
    (x,y,z),(w,h,d) = p.bounds['bridge']
    z += 6
    # Deep rail caps, abutments and a pierced opening for the water.
    a = np.linspace(0,pi,24)
    top = p.y+6+18.5*np.sin(a)
    path = np.stack((x+np.cos(a)*w,top,a*0+z),-1)
    for s in (-1,1):
        p.rod(path+[0,0,s*d],3.24,'cd8653',n=7)
        p.rod(path+[0,7,s*d],1.14,WOOD,n=5)
        for xx,yy,zz in path[::2]:
            p.post(xx,zz+s*d,yy,yy+7,.63,BLUE,n=4)
        p.block((x+s*(w-5),p.y+5,z),(12,16,2*d),'db9053',bevel=2)
    u,v,t = lattice(23,1)
    pts = path[None,:,:]+np.stack([0*u,0*u,(2*v-1)*d],-1)
    n = unit(np.cross(np.gradient(pts,axis=1),np.gradient(pts,axis=0)))
    p.patch(pts,t,np.stack([u,v],-1),n,'ffce8c')
    for xx,zz in [(-72,69),(-41,61),(-17,51)]:
        p.block((xx,p.y+8,zz),(25,2,8),WOOD,bevel=.7)
        for dx in [-9,9]:
            p.post(xx+dx,zz,p.y,p.y+11,.83,BLUE,n=5)
        for lift in [12,15,18]:
            p.block((xx,p.y+lift,zz-4),(25,2.33,1.27),'b97730')
    for xx in [-101,-43,27,111]:
        p.lamp(xx,38,25)
    previous = None
    for i in range(10):
        a = -90+i*14
        b = 68-22*sin(.017*(a+20))
        p.post(a,b,p.y,p.y+11,.92,BLUE,n=5)
        p.ball((a,p.y+11,b),1.65,WOOD,CLAY,6,4)
        if previous:
            q,r = previous
            p.rod([(q,p.y+11,r),(.5*(q+a),p.y+7,.5*(b+r)),(a,p.y+11,b)],.51,WOOD,n=4)
        previous = (a,b)


def sanantonio(p):
    p.disc('ccb28d','fac995',CLAY,'74555d',False,True)
    p.ledges(['836060','8c6b55','70565e','946344'],35,.48,.891)
    waterway(p,[(-52,113),(-13,98),(41,82),(71,57),(79,27),(83,-9)],
             32,'045467','a86445',wall=1.37)
    solar(p,'ff8f25')
    p.skyline('sand','stone')
    x,y,z,w,d = p.roof('tower2')
    p.lathe(x,z,[(y-4,w),(y+5,w*.78),(y+9,w*.53),(y+9,0)],'c39873',n=8)
    p.drum(x,z,y+9,y+10,w*.52,'285f64',n=9)
    lookout(p)
    mission(p)
    (x,y,z),(w,h,d) = p.bounds['oak']
    p.rod([(x,p.y,z),(x+1,p.y+36,z),(x-3,y-30,z),(x,y,z)],[5,4,3,2],WOOD,n=9)
    for i in range(7):
        xx,zz = x+sin(i*2.4)*24,z+cos(i*2.4)*19
        yy = y+12*cos(i*.916)
        p.rod([(x,p.y+39,z),(.5*(xx+x),yy-21,zz),(xx,yy,zz)],[2.76,2.17,1.87],WOOD,n=6)
        bush(p,xx,yy,zz,14,['48651e','74931e','658522'])
        bush(p,xx*.85+x*.15,yy+7,zz+7,10,['53761a','60802b','517325'])
    for key in p.forms('cypress'):
        cypress(p,key)
    walk(p)
    vessel(p,'barge',False)
    for i,(xx,zz) in enumerate([(-91,75),(-105,50),(-68,37),(-52,35),(26,31),(56,31),
                                (-114,11),(-79,67),(58,111),(102,71),(115,54)]):
        bush(p,xx,p.y+5,zz,9,['406822','799322','274d19'])
        for a in range(9):
            p.ball((xx+sin(a*2.4)*6.8,p.y+9+a%3,zz+cos(a*2.4)*6.8),1.82,
                   'f33045' if i%4 else 'ff9221',CLAY,5,3)


def balcony(p,x,z,w,d,low,high):
    shade = '222736'
    for y in [low,high]:
        p.block((x,y,z),(2*w,2.77,2*d),shade,bevel=1.31)
        p.block((x,y+1.44,z),(2*w+.61,1.34,2*d+.69),'c58c5d')
    for axis in [0,1]:
        width = w if not axis else d
        for s in [-1,1]:
            def at(q,h):
                return (x+q,h,z+d*s) if not axis else (x+w*s,h,z+q)
            for height in [low+2,low+12,high-4]:
                p.rod([at(-width,height),at(width,height)],.72,shade,n=4)
            for q in np.arange(-width,width,4.1):
                p.rod([at(q,low+2),at(q,low+12)],.53,shade,n=4)
            for q in np.linspace(-width,width,4):
                p.rod([at(q,p.y),at(q,high)],1.06,shade,n=5)
                for dx in [-1,1]:
                    p.rod([at(q,low-9),at(np.clip(q+dx*6,-width,width),low)],.71,shade,n=4)


def quarter(p,key,angle,hue):
    x,y,z,w,d = p.roof(key)
    w *= .87
    start = len(p.m.verts)
    roof = y-27
    half = (roof+p.y)*.5
    p.house(x,z,p.y,roof,w*2-8,d*2-8,hue,5,3,style='city',bevel=1.62)
    for floor in [p.y,half]:
        for a in np.linspace(-w*.686,w*.686,4):
            h = half-p.y
            center = z+d-2.61
            shade = '853c26' if key=='cottage' else '144959'
            p.block((x+a,floor+h*.444,center),(11.42,h*.732,2.36),shade)
            p.block((x+a,floor+h*.447,center+1.52),(7.49,h*.571,.83),'ed8633',LIGHT)
            p.block((x+a,floor+h*.448,center+2.31),(1.27,h*.643,1.31),shade)
            for divider in (.28,.5,.645):
                p.block((x+a,floor+h*divider,center+2.39),(9,.91,1.18),shade)
            p.arc([x+a,floor+h*.8,center],5.2,shade,1.47,span=(0,pi),steps=8,n=5)
    balcony(p,x,z,w+3,d+1,half,roof)
    p.extrude([(x-w-5,roof),(x+w+5,roof),(x+w*.625,y-5),(x-w*.625,y-5)],
              z,d-1,'25406d')
    p.block((x,y-5,z),(w*1.34,2,2*d),BLUE,bevel=.82)
    p.rod([(x-w*.656,y-4,z+d-1),(x+w*.656,y-4,z+d-1)],.94,CREAM,n=5)
    for s in [-1,1]:
        p.rod([(x+s*w*.656,y-4,z+d-1),(x+s*(w+4),roof,z+d-1)],.9,CREAM,n=4)
        p.block((x+s*w*.596,y-8,z-19),(7,22,9),'9b4126',bevel=.76)
    p.house(x,z+d-1,roof,roof+13,15,7,'ac5e35',2,1,style='arch')
    p.extrude([(x-10,roof+13),(x,roof+21),(x+10,roof+13)],z+d-1,5,BLUE)
    for a in np.linspace(-w,w,8):
        for q in (half,roof):
            p.arc([x+a,q-7,z+d+1],(4.61,4.09),BLUE,.62,steps=8,n=4)
    for dx in [-20,14]:
        p.block((x+dx,half+11,z+d+1),(17,3,5),'0e4431')
        for k in range(7):
            p.ball((x+dx-6+2*k,half+11+2*sin(k*2),z+d+3),(2.1,2.96,2.52),
                   'ed294e' if k%3==0 else '397428',LEAF,5,4)
    if key=='cottage':
        for i in range(11):
            a = z-23+4.32*i
            pts = np.array([[-w-1,half-2,a],[-w-14,half-13,a],
                            [-w-14,half-13,a+4.52],[-w-1,half-2,a+4.52]])+[x,0,0]
            p.patch(pts,[[0,1,2],[0,2,3]],[[0,0],[1,0],[1,1],[0,1]],None,
                    CREAM if i%2 else '15b4c1')
    pose(p.m,start,[x,p.y,z],angle)


def cathedral(p):
    x,y,z,w,d = p.roof('cathedral')
    p.house(x,z,p.y,y-76,w*2,d*2,'afb7cd',7,6,style='stone')
    for i in (-1,0,1):
        a = x+i*w*.816
        b = y-28*abs(i)
        s = 11 if i==0 else 7.36
        p.house(a,z+7,y-98,b-36,s*2,s*2,'c2b39d',3,3,style='deco')
        p.block((a,b-36,z+7),(s*2+2,3,s*2+2),CREAM,bevel=1)
        p.lathe(a,z+7,[(b-34,s*1.33),(b-31,s),(b,0)],'2e5887',n=8)
        p.post(a,z+7,b-2,b+4,.56,CREAM,n=5)
        if not i:
            p.rod([(a-3,b+2,z+7),(a+3,b+2,z+7)],.57,CREAM,n=5)
            p.ball((a,b-47,z+18),(5.42,5.42,.698),FROST,ICE,9,7)


def streetcar(p):
    (x,y,z),(w,h,d) = p.bounds['tram']
    y = p.y+6
    start = len(p.m.verts)
    j = p.m.joint('streetcar',[x,y,z])
    d *= .88
    ink = '9c2530'
    for sign in (-1,1):
        b = z+sign*d*.64
        p.rod([(x-83,p.y+1,b),(x+100,p.y+1,b)],1.36,'333144',n=5)
        p.rod([(x-83,p.y+1.84,b),(x+100,p.y+1.84,b)],.64,STEEL,ICE,n=5)
    for s in (-1,1):
        for q in [-1,1]:
            pos = x+s*w*.672
            p.ball((pos,y,z+q*d*.64),(4.51,4.56,2.37),BLUE,CLAY,9,5,j)
    p.block((x,y+5,z),(w*2,8,d*2),BLUE,j=j,bevel=3)
    p.block((x,y+13,z),(w*2.09,13,d*2.13),ink,j=j,bevel=2)
    p.house(x,z,y+18,y+36,w*2,d*2,WOOD,8,1,style='shop',j=j)
    for height in [9,19,33,37]:
        p.block((x,y+height,z),(2*w+3,1.87,d*2+3),GOLD if height!=33 else ink,
                j=j,bevel=2)
    for i in range(9):
        xx = x-w+i*w*.25
        p.block((xx,y+22,z),(1.75,29,d*2+1),ink,j=j)
    for side in [-1,1]:
        a = x+side*(w+.59)
        p.block((a,y+25,z),(2.5,23,d*1.92),ink,j=j)
        for zz in [-9,0,9]:
            p.block((a+side*1.34,y+26,z+zz),(1.86,11,6.81),'ffae41',LIGHT,j=j)
        p.ball((a+2*side,y+12,z),(2,3,3),GOLD,LIGHT,8,5,j)
    p.block((x,y+38,z),(w*2+6,4.4,d*2+6),'394362',j=j,bevel=3.77)
    p.block((x,y+41,z),(w*2+2,1.31,d*2+3),ink,j=j,bevel=2.61)
    p.block((x,y+42,z),(w*1.73,5.37,d*1.35),'803842',j=j,bevel=2.8)
    p.block((x,y+45,z),(w*1.91,1.73,d*1.53),STEEL,j=j,bevel=2.82)
    p.rod([(x-9,y+45,z),(x+33,y+68,z)],[1.12,.63],BLUE,n=5,j=j)
    p.rod([(x-83,y+68,z),(x+103,y+68,z)],.374,BLUE,n=4)
    for xx in [-83,103]:
        p.post(x+xx,z,p.y,y+69,.61,BLUE,n=5)
    for xx in np.linspace(-w,w,9):
        p.block((x+xx,y+26,z+d+1),(2.1,12,2.68),WOOD,j=j)
        p.block((x+xx,y+12,z+d+1),(1.38,7,2.61),'6e172b',j=j)
    pose(p.m,start,[x,y,z],34)


def oak(p):
    (x,y,z),(w,h,d) = p.bounds['liveoak']
    p.rod([(x+21,p.y,z),(x+25,p.y+22,z),(x+14,y-35,z),(x-16,y,z)],
          [13,9,7,4],WOOD,n=10)
    for i in range(7):
        a = i*2*pi/7
        p.rod([(x+17+12*sin(a),p.y,z+12*cos(a)),(x+24+9*sin(a),p.y+22,z+9*cos(a)),
               (x+14+7*sin(a),y-35,z+7*cos(a))],1.74,'8c5d36',n=5)
    for i in range(15):
        a = i*2.4
        r = w*(.714 if i<9 else .312)
        xx,yy,zz = x+r*cos(a),y+11*sin(2*a)+(16 if i>=9 else 0),z+r*sin(a)
        p.rod([(x+20,p.y+30,z),(x+12,y-33,z-6),(xx,yy-14,zz),(xx,yy,zz)],
              [5,4,2.47,1.86],'573528',n=6)
        bush(p,xx,yy,zz,13,['446139','153632','4c763f','234a39'])
        for k in range(6):
            dx,dz = 12*cos(k),12*sin(k)
            p.rod([(xx+dx,yy,zz+dz),(xx+dx,yy-13,zz+dz+3),
                   (xx+dx-1,yy-17-p.rng.uniform(0,15),zz+dz)],
                  [2.21,1.29,.19],'617951' if k%2 else '385032',LEAF,n=4)
    for i in range(6):
        bush(p,100+9*sin(i),p.y+13,18+29*cos(i),10,['205032','326512','5d9138'])


def gaslight(p,x,z,top,scale):
    n = '191e37'
    p.lathe(x,z,[(p.y,6*scale),(p.y+4,6*scale),(p.y+6,4*scale),
                 (p.y+21,3*scale),(p.y+23,1.68*scale),(top-14,1.4*scale),
                 (top-10,4.66*scale)],n,n=10)
    p.lathe(x,z,[(top-11,4*scale),(top,7*scale),(top+5,0)],'ffbd48',LIGHT,n=6)
    p.lathe(x,z,[(top-1,9.7*scale),(top+1,10*scale),(top+8,2*scale),(top+13,0)],n,n=6)
    for a in np.arange(6)*pi/3:
        p.rod([(x+4.32*scale*sin(a),top-11,z+4.32*scale*cos(a)),
               (x+7.14*scale*sin(a),top,z+7.14*scale*cos(a))],.71,n,n=4)


def nola(p):
    p.disc('202751','164770',STREET,'373c55',True,True)
    p.ledges(['575566','44415f','827576','304565'],35,.478,.798)
    cathedral(p)
    quarter(p,'cottage',31,'ed823f')
    quarter(p,'veranda',28,'219298')
    streetcar(p)
    oak(p)
    (x,y,z),r = p.bounds['gaslight']
    gaslight(p,x,z,y+5,1)
    gaslight(p,-73,74,p.y+63,.661)
    gaslight(p,83,51,p.y+71,.69)
    for a in range(7):
        p.post(58+a*6,91,p.y,p.y+16,.93,BLUE,n=4)
    for h in (12,16):
        p.rod([(58,p.y+h,91),(94,p.y+h,91)],.92,BLUE,n=5)
    p.drum(-104,71,p.y,p.y+12,9,'ad4927',n=11)
    aloe(p,-104,71,18)
    p.weather(316,0,112,p.y+74,p.y+172,(-60,27))
