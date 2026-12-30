"""Paper medallions of Seattle, Chicago, Denver and Buffalo."""
from math import cos, pi, sin, sqrt

import numpy as np

from diorama import (
    BLUE, CHROME, CLAY, CLOUD, CREAM, FROST, GLASS, GOLD, ICE, LIGHT, SNOW,
    STEEL, WATER, WOOD, pose,
)
from mesh import unit
from surface import lattice, normal_grid
from town import bush, cupola, vessel, waterway


def spire(p):
    x,top,z,w,d = p.roof('spire')
    (_,mid,_),(r,h,_) = p.bounds['saucer']
    p.post(x,z,p.y,mid,(2.6,1.78),GLASS,n=9)
    p.post(x,z,mid,top,.57,STEEL,n=6)
    p.ball((x,top,z),1.47,'ff5f27',LIGHT,8,5)
    for a in np.arange(3)*2*pi/3+pi:
        dx,dz = sin(a),cos(a)
        p.rod([(x+rr*dx,y,z+rr*dz) for rr,y in [
            (12,p.y),(7,mid-80),(4.8,mid-50),(5.24,mid-30),(12.1,mid-2)]],
            [2.49,1.93,1.53,1.29,1.59],CREAM,n=7)
    p.lathe(x,z,[(mid-9,4),(mid-6,11),(mid-3,r*.92),(mid-1,r),(mid+3,r*.84),
                 (mid+6,10),(mid+8,8),(mid+10,3),(mid+10,0)],'e1a789',n=24)
    p.drum(x,z,mid-2,mid+3,r*.913,'343f58',n=24)
    for k in range(28):
        a = k*2*pi/28
        p.post(x+r*.912*sin(a),z+r*.912*cos(a),mid-1.86,mid+1.6,.49,GOLD,LIGHT,4)
    for y,radius,tint,kind in [
        (mid-6,11,'e49043',LIGHT),(mid-3,r*.92,CREAM,CLAY),(mid-1,r*1.03,'ffe68c',LIGHT),
        (mid+3,r*.92,'ebf7ff',CLAY),(mid+6,12,'ffa436',LIGHT),(mid+10,6,CREAM,CLAY),
        (p.y+43,14,GOLD,LIGHT),(p.y+45,14,BLUE,CLAY),(p.y+48,11,CREAM,CLAY)]:
        p.drum(x,z,y-.81,y+.81,radius,tint,kind,n=18)


def shells(p):
    # Folding canopies, rebuilt as a set of curved sheets with gold rims.
    (x,y,z),(w,h,d) = p.bounds['sails']
    y -= h
    for i in (-1,0,1):
        u,v,t = lattice(10,7)
        a = u*pi*.5
        reach = (2*v-1)*10
        xx = x+i*12+(np.cos(a)-.6)*41+reach
        yy = y+np.sin(a)*(h*1.63+.82*reach)-1.7*v
        zz = z-i*9+9*np.sin(a)+reach
        pts = np.stack([xx,yy,zz],-1)
        n = unit(np.cross(np.gradient(pts,axis=1),np.gradient(pts,axis=0)))
        p.patch(pts,t,np.stack([u,v],-1),n,'bdd8fa',ICE)
        p.rod(pts[-1],1.11,CREAM,n=5)
        p.rod(pts[:,-1],1.12,STEEL,n=5)
    p.house(x,z,p.y+3,y,2*w,2*d,'996949',10,2,style='shop')
    p.block((x,y,z),(2.14*w,2.1,2.12*d),CREAM,bevel=1.56)


def seattle(p):
    p.disc('083f74','255682',WATER,'0d5868',True,True)
    p.ledges(['676997','9b8d82','3b527a','767b87'],41,.48,.98,snow=True)
    p.bank(lambda x:47-x*.26+6*np.sin(x*.04),STEEL,5)
    p.peak('rainier')
    for ix in range(7):
        p.pine(-100+ix*7,-43,35+6*sin(ix),5.8,False)
    p.skyline('blue')
    for i in (0,1,5,6,7,9,11,12):
        x,top,z,w,d = p.roof('tower'+str(i))
        if i == 5:
            p.lathe(x,z,[(top+1,w),(top+12,0)],'5b9de2',ICE,4)
            p.rod([(x,top+12,z),(x+w,top+1,z)],.62,CREAM,n=5)
        elif i%2:
            p.ball((x,top,z),(w*.86,4,d*.81),'88b5d8',ICE,9,5)
        else:
            p.drum(x,z,top,top+3,w*.76,'70aad2',n=10)
    for x,z in [(-111,70),(-82,96),(-34,63),(0,53),(123,42)]:
        p.ball((x,p.y+2,z),(12,3.4,10),'536572',CLAY,9,4)
    p.block((-72,p.y+4,66),(78,2,42),STEEL,bevel=8)
    p.cloud(True)
    p.weather(213,0,54,p.y+65,p.y+155,(-29,-8))
    p.trees(True)
    spire(p)
    shells(p)
    p.ferris()
    p.block((74,p.y+6,47),(65,4,27),WOOD,bevel=3)
    p.house(75,45,p.y+7,p.y+14,63,19,'2862a4',11,1,style='shop')
    p.block((75,p.y+14,46),(65,1.61,21),FROST)
    for x in range(44,106,8):
        for z in (39,58):
            p.post(x,z,p.y-1,p.y+6,1.23,WOOD,n=5)
    vessel(p,'ferry')
    for x,z in [(-99,84),(-47,86),(-7,54),(19,47),(109,51)]:
        p.lamp(x,z,19)


def deciduous(p,x,z,h,r,snow=False):
    y = p.y+h
    p.post(x,z,p.y-1,y,(r*.184,r*.125),WOOD,n=6)
    for sign in (-1,1):
        p.rod([(x,y-.64*r,z),(x+sign*.61*r,y+.1*r,z)],1.06,WOOD,n=5)
    bush(p,x,y,z,r,['105465','27777e','478678'],snow)


def chicago_rail(p):
    (x,y,z),(w,h,d) = p.bounds['track']
    z += 12
    theta = -14
    start = len(p.m.verts)
    j = p.m.joint('tram',[x,y+11,z])
    ink = '703929'
    for i in range(-3,4):
        a = x+i*w*.303
        for b in (z-6,z+6):
            p.block((a,(y+p.y)*.5,b),(3.38,y-p.y,3.47),ink)
            p.block((a,p.y+5,b),(5.67,10,5.67),'805140',bevel=1)
            for s in (-1,1):
                p.rod([(a,y-11,b),(a+8*s,y-2,b)],1.24,'9d4c2d',n=5)
    p.block((x,y+3,z),(2*w,2.67,19),ink)
    for s in (-1,1):
        for lift in (-3.3,3.3):
            p.block((x,y+lift,z+s*8),(2*w,1.6,1.7),'b45628')
        for a in np.arange(-w,w-4,5):
            flip = (-1)**int((a+w)/5)
            p.rod([(x+a,y+3*flip,z+s*8),(x+a+5,y-3*flip,z+s*8)],
                  .687,'b96327',n=5)
        p.rod([(x-w,y+5,z+5*s),(x+w,y+5,z+5*s)],.85,STEEL,n=5)
    for i in (-1,0,1):
        a = x+43*i+5
        p.block((a,y+8,z),(42,4,14),BLUE,j=j,bevel=1.93)
        for k in (-13,13):
            p.block((a+k,y+12,z),(1,11,14),STEEL,j=j)
        p.house(a,z,y+9,y+18,42,13.4,'504860',9,1,style='rail',j=j)
        p.block((a,y+18,z),(42,2.56,14),STEEL,j=j,bevel=2.37)
        p.block((a,y+20,z),(29,2,10),'838aaa',j=j,bevel=2)
        for at in (-13,13):
            p.post(a+at,z,y+4,y+7,3,BLUE,n=6,j=j)
        for zz in [-4,4]:
            p.ball((a+21.11,y+9,z+zz),1.43,'ffad45',LIGHT,7,4,j)
    pose(p.m,start,[x,y,z],theta)


def towers(p):
    x,top,z,w,d = p.roof('willis')
    height = top-22
    for i,(off,front,rise) in enumerate([
        (0,0,0),(9,2,27),(-7,10,55),(10,11,83),(-9,-7,37),(0,-8,9),
        (-11,7,90),(5,17,106)]):
        a,b = x+off,z+front
        y = height-rise
        tint = ('292f4a','523744','2d3347','503340')[i%4]
        p.house(a,b,p.y-1,y,13.7,14,tint,4,max(3,round((y-p.y)/4.8)),12,bevel=.5)
        p.block((a,y,b),(14.1,1.1,14.4),'c47648',angle=12)
        p.rod([(a+7.7,p.y,b+5),(a+7.7,y,b+5)],.51,'ef9052',n=5)
        if i in (1,2,3):
            for h in np.arange(y,p.y+19,-21):
                p.block((a,h,b),(14,.97,14.2),'a55c49',angle=12)
                for s in (-1,1):
                    p.rod([(a+1.44+s*6.41,h,b+7-1.31*s),
                           (a+1.44-s*6.41,h-21,b+7+1.31*s)],.54,'241f2c',n=4)
    for s in (-1,1):
        p.post(x+4.4*s,z,height,top,(1.1,.37),CREAM,n=6)
        p.ball((x+4.4*s,top,z),1.05,'ff3817',LIGHT,7,4)
    x,y,z,w,d = p.roof('prism')
    p.house(x,z,p.y-1,y-16,2*w,2*d,'49579b',4,15,-18,style='glass')
    p.extrude([(x-w,y-16),(x,y),(x+w,y-16)],z,d,'425da2')
    p.rod([(x-w,y-16,z+d),(x,y,z+d),(x+w,y-16,z+d),(x,p.y+64,z+d)],
          .708,'ffb85e',LIGHT,n=5)
    x,y,z,w,d = p.roof('tower5')
    x += 2
    z += 39
    p.lathe(x,z,[(p.y,w+1),(y,w+1)],'47334b',n=24,printwork=('city',19,17))
    p.drum(x,z,y-1,y+2,w*.94,'dc967d',n=18)
    for hi in np.arange(p.y+5,y+1,4.87):
        p.drum(x,z,hi,hi+1.14,w+2.76,'ec8a44',n=15)
    x,y,z,w,d = p.roof('tower6')
    for s in (-1,1):
        p.post(x+s*3,z,y,y+16,.51,CREAM,n=5)
        p.ball((x+s*3,y+16,z),.77,'ff4927',LIGHT,6,4)


def gate(p):
    (x,y,z),(w,h,d) = p.bounds['gate']
    z -= 1
    y += 5.37
    p.drum(x,z,p.y+2,p.y+10,38,'786879',n=27,aspect=.59)
    u,v,t = lattice(42,22)
    a,b = 2*pi*(u-.5),pi*(v-.5)
    dx = np.sin(a)*np.cos(b)
    low = np.clip(-np.sin(b),0,1)
    lift = .67*low**2*np.exp(-5.9*dx**2)
    yy = h*(1.03*np.sin(b)+.078+lift-.15*dx**2)
    pts = np.stack((x+dx*w,y+yy,z+np.cos(a)*np.cos(b)*d*1.21),-1)
    n = normal_grid(pts)
    n[0],n[-1] = [0,-1,0],[0,1,0]
    p.patch(pts,t,np.stack([u,1-v],-1),n,'efdcdb',CHROME)


def chicago(p):
    p.disc('036381','544759',WATER,'605464',True)
    p.bank(lambda a:78-128*np.tanh((a-46)/17)-12*np.sin(.079*a),'b3bcd5',7,SNOW)
    for i,angle in enumerate(np.linspace(-2.84,.417,47)):
        a,b = sin(angle),cos(angle)
        p.ball((p.r*a*.971,p.y-2.7+1.31*sin(1.68*i),p.r*b*.971),
               (9.4,9.7+i%3,9.57),'cee4fd',SNOW,9,6)
    p.rod([(p.r*.963*sin(a),p.y+1,p.r*.963*cos(a)) for a in np.linspace(-2.84,.417,43)],
          8.92,'d4e7ff',SNOW,n=13)
    p.skyline('evening')
    towers(p)
    x,y,z,w,d = p.roof('quay')
    z += 26
    p.drum(x,z,p.y,p.y+7,34,'e7b58d',n=24,aspect=.67)
    p.house(x,z,p.y+7,y-7,w*1.91,d*1.88,'d26828',9,4,style='deco')
    for floor in np.linspace(p.y+7,y-7,4):
        p.block((x,floor,z),(w*2,1.41,d*2),'f4bd81',bevel=1.5)
    p.ball((x,y-7,z),(15,10,10),'268395',ICE,12,7)
    p.block((x,y-7,z),(2*w,1.64,2*d),CREAM,bevel=3)
    p.bounds['wheel'][0,2] += 17
    p.bounds['wheel'][0,0] -= 3
    p.ferris()
    chicago_rail(p)
    x,y,z,w,d = p.roof('clock')
    z += 7
    p.house(x,z,p.y+3,y-14,w*2,2*d,'ce8866',6,6,14,style='deco')
    for floor in np.linspace(p.y+7,y-14,5):
        p.block((x,floor,z),(w*2+.66,1.1,d*2+.66),'e5af75',angle=14)
    p.block((x,y-14,z),(2*w+2,2,2*d+2),CREAM,angle=14)
    p.house(x,z,y-14,y-5,w*1.42,d*1.67,'e59465',4,1,14,'arch')
    p.ball((x,y-5,z),(8,7,8),'139ca4',ICE,12,6)
    gate(p)
    for x,z in [(-119,34),(-101,66),(-86,82),(-68,66),(-12,67),(9,83),(36,99),
                (-121,10),(-93,42),(31,51),(52,-13)]:
        deciduous(p,x,z,20,9,True)
    for x,z in [(-97,84),(-69,103),(-16,121),(3,105),(22,111),(42,74),(46,22),(88,-23)]:
        p.lamp(x,z)
    for x,z in [(102,37),(116,3)]:
        p.ball((x,p.y+2,z),(7,2,4),CREAM,CLAY,9,4)
        p.extrude([(x-5,p.y+4),(x,p.y+18),(x,p.y+4)],z,.6,'f3af66')
        p.extrude([(x+1,p.y+4),(x+1,p.y+21),(x+6,p.y+4)],z,.56,FROST)


def span(p):
    (x,y,z),(w,h,d) = p.bounds['span']
    start = len(p.m.verts)
    y = p.y+13
    for a in (-1,1):
        p.block((x+a*w,(p.y+y)*.5,z),(8,y-p.y,d*2.15),'7884a3',bevel=1.2)
        p.block((x,y-1,z+a*d),(w*2+17,3,2),BLUE)
    p.block((x,y,z),(w*2+20,3,d*2),FROST,SNOW)
    for sign in (-1,1):
        b = z+sign*d
        xs = np.linspace(-w,w,15)
        arch = np.maximum(0,1-(xs/w)**2)*22
        p.rod(np.array([x+xs,y+arch,b+xs*0]).T,2.3,'d0ddfc',SNOW,n=7)
        p.rod([(x-w-10,y+3,b),(x+w+10,y+3,b)],.81,CREAM,n=6)
        for i in range(14):
            start_top = i%2==0
            p.rod([(x+xs[i],y+(arch[i] if start_top else 0),b),
                   (x+xs[i+1],y+(0 if start_top else arch[i+1]),b)],1.1,STEEL,n=5)
    pose(p.m,start,[x,y,z],-9)


def denver(p):
    p.disc('d2e9ff','97b4d9',SNOW,'5e7096',True,True)
    p.ledges(['675960','9b7e71','56516a','827e92'],36,.5,.93)
    p.gems([FROST,'d4eaff','bddfff'],56,9,SNOW,height=.94,reach=.947)
    waterway(p,[(-40,54),(-12,63),(6,89),(36,103),(77,78),(89,36),(81,-24)],
             26,'146cb5',FROST,SNOW,2.4)
    wind = p.m.joint('storm',[0,p.y+105,-72])
    for side in (-1,1):
        for i in range(5):
            p.ball((side*(97+13*sin(i)),p.y+93+4*cos(i),-59+i),
                   (11.3,7.6,8.96),'d3e5ff',CLOUD,11,6,wind)
    for key in ('summit','west','east'):
        p.peak(key)
    p.skyline()
    for i in (3,6):
        x,y,z,w,d = p.roof('tower'+str(i))
        if i==3:
            p.lathe(x,z,[(p.y,w*1.165),(y,w*1.165)],'358acb',ICE,20,
                    printwork=('glass',19,24))
        for hi in np.arange(y,p.y+11,-6.9):
            if i==3:
                p.drum(x,z,hi,hi+1.3,w*1.23,STEEL,n=17)
            else:
                p.block((x,hi,z),(w*2,1.3,d*2),'9bd4ff',angle=-5)
    x,y,z,w,d = p.roof('capitol')
    p.house(x,z,p.y+1,y-56,2.16*w,2*d,'e7bd96',9,3,style='city')
    p.house(x,z,y-56,y-41,1.4*w,1.53*d,'eebf9f',7,1,style='arch')
    for floor in [p.y+6,p.y+16,y-55,y-43]:
        p.block((x,floor,z),(w*2.29,2.12,d*2.1),CREAM,bevel=1)
    p.block((x,y-57,z),(2*w+2,2.5,2*d+2),CREAM,bevel=2)
    p.extrude([(x-w*.79,y-56),(x,y-49),(x+w*.79,y-56)],z+5,d,'f6d3ad')
    for dx in np.linspace(-13,13,6):
        p.post(x+dx,z+d+1,p.y,y-56,1.64,CREAM)
    cupola(p,x,z,y-44,y,11,'d4a987','ffc147')
    x,y,z,w,d = p.roof('depot')
    p.house(x,z,p.y,y-13,w*2,d*2,'a44c42',8,3,style='arch')
    for floor in (p.y+3,p.y+15,y-19):
        p.block((x,floor,z),(2*w+6,2,d*2.36),CREAM,bevel=1.5)
    p.house(x,z+6,p.y,p.y+14,2*w+2,d*2,'693847',8,1,style='shop')
    p.block((x,p.y+14,z+6),(2*w+5,2,d*2.2),FROST,SNOW)
    p.block((x,y-17,z),(2*w+4,2,2*d+6),FROST,SNOW)
    p.arc([x,y-15,z+d],(w,15),'a93b26',4,span=(0,pi))
    p.arc([x,y-15,z+d+1],(w-3,14),CREAM,1.41,span=(0,pi))
    for dx in range(-13,15,3):
        p.post(x+dx,z+d,y-14,y-15+12*sqrt(1-(dx/15)**2),1.42,'ffb83e',LIGHT,n=5)
    p.trees()
    span(p)
    for i in range(8):
        dx = -29+i*7
        p.ball((dx+39,p.y+2,68+6*sin(i*.48)),(4.5,4.86,5),
               FROST if i%3 else STEEL,SNOW,7,5)


def hill_house(p,key,angle):
    x,roof,z,w,d = p.roof(key)
    start = len(p.m.verts)
    eave = roof-19
    half = (eave+p.y+1)*.5
    ink = p.tint(key)
    p.house(x,z,p.y+2,eave,2*w,2*d,ink,5,2,style='city')
    for floor in (eave-3,half+7,half-5,p.y+6):
        p.block((x,floor,z),(w*2.05,1.54,d*2.09),ink,bevel=1.3)
    p.extrude([(x-w,eave),(x,roof),(x+w,eave)],z,d,ink)
    for s in (-1,1):
        p.extrude([(x,eave+20),(x,eave+24),(x+s*(w+5),eave+2),(x+s*(w+5),eave-3)],
                  z,d+4,FROST,SNOW)
        p.rod([(x,eave+21,z+d+3),(x+s*(w+5),eave-2,z+d+3)],1.83,FROST,SNOW,n=7)
        p.block((x+s*w*.912,(half+eave)*.5,z+d),(1.84,eave-half,1.64),CREAM)
    p.block((x,half,z+4),(2.29*w,4,2*d+6),FROST,SNOW,bevel=2)
    p.block((x,half-1,z+6),(2.2*w,3,2*d+9),STEEL,bevel=2)
    p.block((x,half+2,z+d+9),(2*w,2,2.5),FROST,SNOW)
    for dx in np.linspace(-w,w,5):
        p.post(x+dx,z+d+9,p.y+2,half,1.28,CREAM)
    p.block((x,p.y+4,z+6),(2*w+5,5,2*d+12),'cad4f2',SNOW)
    p.block((x,p.y+11,z+d+1.83),(9,14,4),WOOD)
    p.block((x,p.y+13,z+d+4),(5,5,.84),'ffbd42',LIGHT)
    for s in (-1,1):
        p.post(x+8*s,z+d+9,p.y+3,half,1,STEEL,n=6)
        p.ball((x+20*s,p.y+4,z+d+13),(7,5,5),'82b0da',SNOW,7,4)
    p.block((x,eave+6,z+d+.47),(6,9,2),WOOD)
    p.block((x,eave+6,z+d+1.44),(4,7,.86),'ffae43',LIGHT)
    p.block((x-10,roof-6,z-4),(7,17,8),'ab6244',bevel=.97)
    p.block((x-10,roof+3,z-4),(9,3,9),FROST,SNOW,bevel=1)
    pose(p.m,start,[x,p.y,z],angle)


def frozen_maple(p,key):
    (x,y,z),(w,h,d) = p.bounds[key]
    p.rod([(x,p.y,z),(x-3,y-19,z),(x+1,y+6,z)],(3.6,2.63,1.23),WOOD,n=7)
    closeness = .62 if key=='maple2' else 1.
    rng = p.rng
    for i in range(11):
        a = i*2.4
        head = np.array([x+cos(a)*w*(.776+.26*(i%2))*closeness,
                         y+(i-5)*3.06*closeness,z+sin(a)*d*closeness])
        base = [x-1,y-19,z]
        p.rod([base,head*.5+.5*np.array(base)+[3,-3,0],head],(2.11,1.38,.65),WOOD,n=5)
        for k in range(2):
            center = head+rng.uniform(-4,4,3)
            p.ball(center,np.array([8,8,7])*closeness,'7292bb',CLAY,8,4)
            p.ball(center+[0,3,0],np.array([8.12,5.48,7.48])*closeness,FROST,SNOW,9,5)
            p.rod([np.array(base)+[0,0,5],center+[0,-5,5],center+[1,2,7]],
                  (1.26,.88,.41),WOOD,n=4)


def city_hall(p):
    x,y,z,w,d = p.roof('hall')
    for i,(lo,hi,hw,hd,n) in enumerate([
        (p.y,y-99,52,29,14),(y-100,y-84,37,24,5),
        (y-93,y-55,26,18,9),(y-57,y-34,21,17,9),(y-36,y-14,15,12,6),
        (y-14,y-6,11,10,6)]):
        p.house(x,z,lo,hi,hw*2,hd*2,'bc9474',n,max(1,round((hi-lo)/7)),
                style='deco',bevel=4)
        p.block((x,hi,z),(hw*2+2,2.26,hd*2+2),FROST,SNOW,bevel=2)
        for dx in np.linspace(-hw+1.56,hw-1.56,n+1):
            p.block((x+dx,(hi+lo)*.5,z+hd),(1.9 if i else 3.39,hi-lo+1,3.11),CREAM)
    p.block((x,y-141,z+32),(47,77,12),'c49b7c',bevel=1.71)
    p.house(x,z+34,y-174,y-116,41,16,'50302a',6,2,style='arch')
    for lift in [-145,-124]:
        p.block((x,y+lift,z+42),(40,2.6,2.3),WOOD)
    for dx in np.linspace(-22,22,7):
        p.block((x+dx,y-144,z+42),(2.64,58,4),'ecc89a')
    for lift in [-170,-146,-114,-106]:
        p.block((x,y+lift,z+35),(50,3,20),'f2d8b7',bevel=1.52)
    p.lathe(x,z,[(y-8,10),(y-3,7),(y,0)],STEEL,ICE,11)
    p.ball((x,y+1,z),1.51,FROST,LIGHT,7,4)
    x,roof,z,w,d = p.roof('tower1')
    p.lathe(x,z,[(roof,w),(roof+14,0)],'82b1d4',ICE,4)
    x,roof,z,w,d = p.roof('tower3')
    p.post(x,z,roof,roof+19,.59,STEEL,n=6)
    p.drum(x,z,roof,roof+4,9,'a96a54',n=10)
    p.ball((x,roof+20,z),1.29,'ff390c',LIGHT,6,4)
    (x,y,z),(w,h,d) = p.bounds['viaduct']
    for q in np.linspace(-w,w,4):
        p.post(x+q,z,p.y,y+.18*q,3,STEEL)
    for a in [-1,1]:
        p.rod([(x-w,y+.5*a*h-.18*w,z),(x+w,y+.5*a*h+.18*w,z)],
              3.48,STEEL if a<0 else FROST,n=7)
    for dx in (-w*.667,0,w*.667):
        p.arc([x+dx,y-.18*w+.18*dx,z],(w/3,5),BLUE,2.36,span=(0,pi),steps=13)


def bison(p):
    (x,y,z),dims = p.bounds['bison']
    y = max(p.y+22,y)
    j = p.m.joint('bison',[x-7,y,z])
    p.block((x,p.y+4,z),(51,11,21),'8893a6',bevel=4)
    p.block((x,p.y+8,z),(54,2,24),STEEL,bevel=2)
    p.block((x,p.y+9,z),(54,3,24),FROST,SNOW,bevel=3)
    bronze = '313443'
    for dx in (-8,10):
        for dz in [-3.6,3.6]:
            p.rod([(x+dx,p.y+9,z+dz),(x+dx+1,y-6,z+dz),(x+dx,y,z+dz)],
                  (1.89,3.08,4.61),bronze,n=6)
    p.ball((x+3,y+1,z),(16,8.41,7.31),bronze,CLAY,14,9)
    p.ball((x-6,y+4,z),(11.52,11.6,8.85),'333644',CLAY,13,8)
    p.ball((x-4,y+13,z),(9,3,6),'8098ae',SNOW,10,5)
    for dx in range(-14,-3,3):
        p.ball((x+dx,y,z+6),(4.17,7,3.24),'2e3342',CLAY,7,4)
    p.ball((x-13,y+1,z),(7,8.07,6.3),'473634',CLAY,11,7,j)
    p.ball((x-18,y-5,z),(4.14,4.27,4.59),bronze,CLAY,9,6,j)
    for sign in [-1,1]:
        p.ball((x-16,y,z+sign*5),1.06,BLUE,ICE,7,4,j)
        p.rod([(x-13,y+4,z+4*sign),(x-14,y+5,z+9*sign),(x-15,y+9,z+9*sign)],
              (1.89,1,.14),CREAM,n=6,j=j)
    p.rod([(x+16,y+5,z),(x+20,y-2,z),(x+19,y-7,z)],.79,bronze,n=5)


def buffalo(p):
    p.disc('bfd7fa','afceed',SNOW,'525579',True,True)
    p.ledges(['7fc2ee','497eb5','9dbadd','5a98c4'],44,.61,.96,ICE)
    p.gems([FROST,'d4eaff','c7e6ff'],40,15,SNOW,height=.927,reach=.914)
    p.skyline('snow','city')
    city_hall(p)
    for i,angle in enumerate([-19,12,17]):
        hill_house(p,'home'+str(i),angle)
    for key in p.forms('maple'):
        frozen_maple(p,key)
    p.weather(348,0,115,p.y+67,p.y+189,(-46,24),True)
    for x,z in [(-104,76),(-57,102),(-43,119),(5,109),(41,100),(99,62)]:
        p.ball((x,p.y+5,z),(18,10,17),FROST,SNOW,11,7)
        p.ball((x-11,p.y+6,z-1),(9,7,10),FROST,SNOW,8,6)
    bison(p)
    for x,z in [(-28,89),(3,86),(107,67)]:
        p.lamp(x,z,43,1.33)
