"""Construct the calibrated character busts in Blender."""
import numpy as np
from features import feature, mouth, brow, faces, gloves
from mesh import unit
from forms import fillet,relief
from surface import lattice,normal_grid,oval,paint,strand
from portrait import (Portrait, Face, HEAD, WHITE, FROST, NAVY, EYE, INK, TEAL,
                      PINK, GOLD, TEETH, TONGUE, mesh_grid, curve, vinyl)


def bear(a):
    a.bust(WHITE,215,w=120)
    for side in (-1,1):
        x = 155+side*106
        profile = [(x,310,0,0,0),(x,310,0,36,59),(x,307,0,41,64)]
        for t in np.linspace(.03,np.pi/2,10):
            profile.append((x-side*30*np.sin(t)**1.4,305-72*np.sin(t),-8*np.sin(t),
                            41*np.cos(t),65*np.cos(t)))
        a.meridian(WHITE,profile,sides=26)
    a.f['chin'][1,0] *= .945
    a.volume(WHITE,[('head',0),('chin',33),('muzzle',7)],68,40)
    a.sweep(TEAL,[(49,129,-11,10),(57,78,-11,12),(93,48,-11,12),
                  (155,36,-11,12),(216,48,-11,12),(252,78,-11,12),
                  (261,129,-11,10)],n=42,k=16)
    cup = vinyl([7,169,188],.30,.58)
    for i,s in enumerate((-1,1)):
        a.part('ear'+str(i),WHITE,n=31,r=17)
        a.part('inner'+str(i),vinyl([252,130,139],.45,.37),n=24,r=11)
        x,y,z,w,h,d = a.box('pad'+str(i))
        u,v,_ = lattice(42,20)
        t,b = 2*np.pi*u,(v-.5)*np.pi
        rim = 1+.033*np.cos(t*13)*np.cos(b)**2
        # One continuous quilted cushion, including its hidden face.
        p = a.p(x-s*3+w*1.055*np.sin(b),y-h*rim*np.cos(b)*np.sin(t),z+d*rim*np.cos(b)*np.cos(t))
        mesh_grid(a.m,HEAD,cup,p[:,::-1],u,v)
        a.lens(PINK,155+s*70,165,20,16,1.2,.74,spin=-s*.18)
        with brow(a,i,155+s*51,100):
            a.stroke(vinyl([48,36,52]),[(155+s*43,102,2.6),(155+s*50,98,4.1),
                                         (155+s*56,98,2.8),(155+s*60,99,.1)],2)
        with mouth(a,155,174):
            a.stroke(INK,[(155,168,2.1),(155+s*3,175,2.1),
                          (155+s*12,179,2.3),(155+s*20,177,2.3),(155+s*23,170,2.3)],1.8)
    a.eyes()
    a.ball(vinyl([38,30,41],.24,.88),155,149,108,21.7,13.4,11,n=34,r=18)
    with mouth(a,155,174):
        a.stroke(INK,[(155,156,2.3),(155,164,2.1),(155,170,2.15)],2)
    for y in (242,220):
        a.collar(TEAL,y,112-(242-y)*.19,102,19,12)
    a.block(TEAL,219,283,86,37,23,17,13,11,.20)
    R = np.array([[.91,0,-.414],[0,1,0],[.414,0,.91]])
    a.block(cup,205,253,94,36,37,24,18,19,.29,pose=R)


def grin(a,keys):
    # Soft border, rounded teeth and the original narrow gaps.
    snow = a.art=='a_snowman'
    rim = vinyl([100,91,105],.61,.12) if snow else INK
    enamel = vinyl([248,239,236],.38,.23) if snow else TEETH
    a.inset(rim,keys,1.6,2.6)
    b = np.array(keys,dtype=float)
    b[:,0] = b[:,0]*.973+np.mean(b[:,0])*.027
    b[1:-1,1] += 2.1
    b[1:-1,2] -= 1.7
    a.inset(enamel,b,2.2,4.1)
    for i in ((2,3,4) if snow else (2,4)):
        x,y,y1=b[i]
        if y1-y<7: continue
        seam = vinyl([155,142,144],.5,.08)
        a.stroke(seam,[(x,y+.2,.45),(x+1,(y+y1)/2,.63),
                  (x+1.5,y1-.2,.45)],6.3,n=10,k=7)


def snowman(a):
    a.bust(FROST,205,w=122,depth=.866)
    for i,s in enumerate((-1,1)):
        x = 155+s*92
        arm = [(x,310,-6,0,0),(x,310,-6,58,53),(x,307,-6,59,54)]
        for t in np.linspace(.02,np.pi/2,11):
            arm.append((x-17*s*np.sin(t),305-67*np.sin(t),-6,59*np.cos(t),54*np.cos(t)))
        a.meridian(FROST,arm,sides=32)
    a.volume(FROST,[('head',0),('cheeks',21)],n=68,r=39)
    band = paint(28,184,184,.64,.19,43)
    _,y,_,w,h,_ = a.box('band')
    a.collar(band,y+18,w,108,h,-21,.52,HEAD,64,18)
    coal = vinyl([44,35,41],.27,.73,41)
    for i in range(2):
        x,y,_,w,h,_ = a.box('eye'+str(i))
        c = a.skin(x,y,2)
        eye = a.m.joint('coal'+str(i),c,HEAD)
        for v in (oval(a.m,eye,coal,c,np.array([w,h,10])/a.u,11,8,rotate=.2+i),
                  a.ball(coal,156,263+31*i,88+11*i,16.7,15,12,j='base',n=11,r=8,spin=i+.4)):
            rng=np.random.default_rng(804+i)
            v['NORMAL'] = unit(v['NORMAL']+rng.normal(0,.13,v['NORMAL'].shape))
    with mouth(a,155,184):
        grin(a,[(92,165,165),(96,162,178),(122,173,198),(155,178,206),
                (193,171,201),(213,157,184),(219,156,172),(220,161,161)])
    # Softly ribbed carrot rotated toward the viewer's right.
    u,v,_ = lattice(28,28)
    t = u*2*np.pi
    r = 21*(1-v**1.23)**.74*(.965+.035*np.cos(v*28))
    r *= .78+.22*np.minimum(1,v*9)
    # The tube axis follows v. Its rear cap sits inside the snow.
    p = a.p(146+46*v-.765*r*np.sin(t),142+.45*v-r*np.cos(t),
            102+54*v+.64*r*np.sin(t))
    mesh_grid(a.m,HEAD,vinyl([255,104,11],.29,.78,40),p,u,v)


def bolt(a):
    storm = vinyl([36,49,96],.35,.73)
    # The shoulders form a second bank, rising into the back of the head.
    a.bust(storm,223,w=102)
    for i,s in enumerate((-1,1)):
        x = 155+s*97
        a.meridian(storm,[(x,310,-4,0,0),(x,310,-4,47,52),(x,307,-4,49,53),
                          (x,291,-5,43,48),(x,271,0,24,32),(x,269,0,0,0)],sides=26)
        a.ball(storm,x-s*34,269,-21,54,29,61,j='base',n=26)
    a.volume(storm,[('head',0)]+[('lobe'+str(i),k)
             for i,k in [(0,17),(3,11),(4,10),(5,12),(6,12)]],78,48)
    for k in (1,2):
        a.part('lobe'+str(k),storm,n=34,r=20)
    # A white inset behind each eye and independent raised brows.
    for i,s in enumerate((-1,1)):
        x,y,_,w,h,_ = a.box('white'+str(i))
        a.lens(vinyl([255,239,211],.34,.43,45),x,y,w*.965,h*.96,3.2,1,spin=s*.15,j=a.lid(i))
        with brow(a,i,155+s*49,146):
            a.stroke(vinyl([33,43,84],.29,.68,36),[
                (155+s*25,156-i*2,4.2),(155+s*39,147-i*2,6.1),
                (155+s*60,138-i*1,8.2),(155+s*73,140-i*2,3.5)],4.3,n=21)
    a.eyes(bottom=4.7,rise=3.5)
    with mouth(a,158,204):
        grin(a,[(122,196,196),(126,195,204),(146,196,218),(162,194,220),
                (178,191,217),(196,185,204),(200,186,186)])
    p,r = a.f['strike']
    # A bevel rolls continuously from the bright forehead to the back.
    tuft = a.m.joint('crest',p-[0,r[1],0],HEAD)
    q = np.array(a.notes['bolt'])*r[:2]
    # Reach back into the head at the base of the cowlick.
    R = np.array([[1,0,0],[0,.98,-.199],[0,.199,.98]])
    relief(a.m,tuft,GOLD,p-[0,0,12/a.u],fillet(q,5.3/a.u,6),r[2],3.9/a.u,pose=R,concave=True)


def penguin(a):
    plum = vinyl([43,40,65],.36,.76)
    a.bust(plum,207,w=123)
    a.meridian(WHITE,[(155,310,47,0,0),(155,310,47,86,63),(155,307,47,89,64),
                       (155,291,48,86,62),(155,272,49,82,59),(155,249,51,77,53),
                       (155,229,52,68,47),(155,216,55,49,38),(155,201,56,0,0)])
    for i,s in enumerate((-1,1)):
        x = 155+s*143
        a.meridian(plum,[(x,310,0,0,0),(x,310,0,23,38),
                         (x,305,0,26,42),(x-10*s,278,0,25,52),(x-29*s,246,2,22,45),
                         (x-43*s,230,3,12,28),(x-53*s,227,4,0,0)],sides=31)
    a.volume(plum,[('head',0),('chin',27)],n=67,r=39)
    # The cream mask is a single patch carried over the cheeks, under
    # the two enamel eye caps and around the two halves of the beak.
    a.inset(WHITE,[(47,178,178),(49,160,190),(60,135,205),(77,103,213),
                   (102,89,219),(128,102,222),(139,124,223),(145,147,226),
                   (155,156,226),(165,147,226),(171,124,223),(182,102,222),
                   (208,89,218),(233,103,213),(250,135,205),(261,160,190),(263,178,178)],
            2.2,2.6,n=66,k=18)
    a.eyes(bottom=6.4,rise=8)
    for s in (-1,1):
        a.lens(PINK,155+s*83,162,17,14,1,4.5)
    with mouth(a,155,163):
        a.ball(GOLD,155,167,110,21,16,11,n=25,r=12)
        a.inset(vinyl([248,144,12],.27,.73,40),[(121,154,154),(127,154,163),(142,153,183),
                 (155,153,187),(168,153,183),(183,154,163),(189,154,154)],8.7,8)
        a.inset(vinyl([161,46,12]),[(127,154,154),(141,154,171),
                        (155,153,178),(169,154,171),(183,154,154)],14,4)
        a.inset(TONGUE,[(139,170,170),(143,168,174),(155,166,178),(166,168,174),
                        (171,170,170)],18.5,1.2)
    # Bill curves forward to the lower lip and then back under the brow.
    with feature(a,'bill',a.p(155,151,109)):
        a.meridian(GOLD,[(155,159,106,0,0),(155,157,111,27,22),(155,155,111,32,21),
                        (155,153,111,32,22),(155,150,110,29,20),(155,148,108,24,18),
                        (155,139,104,12,12),(155,137,102,6,7),(155,136,102,0,0)],HEAD,36)
    c = a.m.joint('crest',a.p(155,60,0),HEAD)
    for x,y,dx,dy,rot in ((141,44,22,10,-.37),(178,40,19,10,1.05),(154,31,28,14,-.95)):
        a.ball(plum,x,y,-4,dx,dy,14,j=c,spin=rot)
    for y in (204,227):
        a.collar(GOLD,y-3,133,119,21,10,sides=56)
    a.block(GOLD,232,260,99,33,37,18,14,14,.28)
    a.block(GOLD,226,223,106,33,26,24,16,14,.21)


class Fluted(Face):
    """Keep the ridges on the cheeks shallow under the enamel."""
    def sdf(self,p):
        x,y,z = np.moveaxis(p,-1,0)
        angle = np.arctan2(x,z)
        r = np.sqrt(x*x+z*z)
        wave = np.cos(11*angle)
        chin = np.exp(-np.square((y-.86)*5))
        amplitude = .032-.023*chin*np.clip(2*z,0,1)
        k = 1+amplitude*np.minimum(1,r*2.5)*(wave-.22*np.cos(22*angle))
        return super().sdf(np.stack([x/k,y,z/k],-1))


def cactus(a):
    green = vinyl([138,190,54],.36,.65)
    a.bust(green,223,w=122,depth=.82,flute=11,sides=68)
    a.face = Fluted([(a.f['head'],0),(a.f['jaw'],.32)])
    a.face.sculpt(a.m,HEAD,green,a.f['head'][0],94,46)
    a.eyes(vinyl([61,30,24],.19,.8,38),bottom=1.7,rise=5.6)
    with mouth(a,155,188):
        a.stroke(vinyl([68,36,25],.24,.23,37),[(138,183,3.1),(142,190,3.1),
                 (153,193,3.5),(164,189,3.3),(169,181,3.2)],2)
    for i in (0,1):
        a.lens(vinyl([252,107,86],.36,.51,39),81+148*i,199-4*i,16,12.5,1.4,.9)
    buff = vinyl([248,217,94],.3,.75,40)
    # A few thorns continue onto the back and the shoulder lobes.
    for i,angle in enumerate([-2.28,-1.95,-1.61,-1.13,-.64,.17,.68,1.17,1.73,2.26]):
        dx,dy = np.sin(angle),-np.cos(angle)
        x,y = 154+108*dx,159+100*dy
        a.sweep(buff,[(x,y,10,0),(x+4*dx,y+6*dy,12,8.8),
                      (x+10*dx,y+12*dy,13,8.5),(x+20*dx,y+20*dy,15,4),
                      (x+21*dx,y+22*dy,15,0)],n=9,k=10)
    for i in range(6):
        x,y = 155+70*np.sin(i*2.4),95+i*23
        z = a.skin(x,y)[2]*a.u
        a.ball(buff,x,y,-z+3,8,10,9,n=10,r=6)
    a.ball(buff,151,96,a.skin(151,96)[2]*a.u,7.8,11,8,n=16,r=8)
    for s in (-1,1):
        a.sweep(buff,[(155+91*s,283,-3,0),(155+100*s,281,0,7),
                      (155+114*s,274,0,6),(155+118*s,272,0,0)],j='base',n=8,k=8)
    flower = a.m.joint('crest',a.p(101,69,47),HEAD)
    coral = vinyl([255,97,75],.26,.81)
    for i in range(5):
        x,y,z,w,h,d = a.box('petal'+str(i))
        a.ball(coral,x,y+6+(.20*(50-y)),z-6,26,16,19,j=flower,n=22,r=12,spin=-np.pi*i/5+.33)
    a.part('pollen',GOLD,j=flower)
    drop = vinyl([112,206,245],.21,.72)
    a.meridian(drop,[(234,151,77,0,0),(234,149,79,8,6),(234,142,80,12,9),
                  (233,134,82,11.3,9),(231,124,82,8,7),(228,113,80,4.5,4),
                  (225,107,78,0,0)],HEAD,20)


def shade(a,s):
    # Shaped sunglass frames and tinted convex lenses. The outer end
    # curves around the side of the head into a separate temple arm.
    frame = vinyl([39,26,37],.23,.38,41)
    lens = vinyl([33,25,40],.21,.61,42)
    def shape(u,r):
        t = u*2*np.pi
        x,y = np.cos(t),np.sin(t)
        x = np.sign(x)*np.abs(x)**.70
        y = np.sign(y)*np.abs(y)**.76
        return 155+54*s+44*x*r*(1+.066*y),141-r*(31*y-3*x*x+2*x*s)
    u,v,_ = lattice(48,13)
    angle = 2*np.pi*v
    x,y = shape(u,1+.10*np.cos(angle))
    p = a.skin(x,y,7+5.8*np.sin(angle))
    n = normal_grid(p)
    n[0]=n[-1]=unit(n[0]+n[-1])
    mesh_grid(a.m,HEAD,frame,p,u,v,n)
    u,v,_ = lattice(46,11)
    x,y = shape(u,.95*(1-v))
    p = a.skin(x,y,7.5+5.5*v*(2-v))
    coords = np.clip(.5+(x-155-54*s)/94,0,1)
    mesh_grid(a.m,HEAD,lens,p,coords,np.clip(.5+(141-y)/71,0,1))
    x = 155+94*s
    a.sweep(frame,[(x,119,54,7.2),(x+5*s,119,48,7.4),(x+9*s,122,34,7.1),
                   (x+12*s,128,0,6.2),(x+6*s,147,-46,5.3),(x-7*s,176,-58,1)],up=(0,1,0))


def sun(a):
    orange = vinyl([255,159,6],.3,.93,40)
    first = len(a.m.verts)
    a.bust(GOLD,236,w=106,depth=.62)
    for s in [-1,1]:
        x = 155+76*s
        a.meridian(orange,[(x,310,0,0,0),(x,310,0,47,41),(x,306,0,48,44),
                      (x,287,0,36,37),(x,271,0,16,23),(x,265,0,0,0)],sides=24)
    for part in a.m.verts[first:]:
        part['POSITION'][:,2] -= 38/a.u
    # A continuous radial collar runs through the 14 rounded peaks.
    u,v,_ = lattice(154,20)
    t,b = 2*np.pi*u,2*np.pi*v
    ray = .5+.5*np.cos(14*t)
    wave = 121+28*ray
    r = 94+(wave-94)*(.5+.5*np.cos(b))
    p = a.p(155+np.sin(t)*r,157-np.cos(t)*r,7+28*np.maximum(-np.cos(t),0)**4+np.sin(b)*(17+8*ray))
    n = -normal_grid(p)
    n[0]=n[-1]=unit(n[0]+n[-1])
    mesh_grid(a.m,HEAD,orange,p,u,v,n)
    a.volume(GOLD,[('head',0)],62,34)
    with feature(a,'shades',a.p(155,141,51)):
        for s in [-1,1]:
            shade(a,s)
        a.stroke(vinyl([41,29,33],.31,.57,41),
                 [(139,124,6.4),(147,123,7.3),(155,122,8.1),(164,124,7),(171,126,6)],8)
    with mouth(a,155,198):
        a.stroke(vinyl([51,21,17],.33,.67,41),[(135,200,1.4),(143,203,4.1),(157,202,4.4),(174,197,4.1),
                      (187,190,3.9),(195,181,3.7)],2.4,n=27)
        a.stroke(INK,[(188,178,1),(195,179,2.5),(199,185,1.1)],2.5,n=12)


class DropFace:
    def __init__(self,a,profile):
        self.a,self.profile = a,profile

    def face(self,xy):
        a = self.a
        x,y = np.moveaxis(xy*a.u,-1,0)
        px,py,pz,w,d = self.profile.T
        cx,h,depth = [np.interp(y,a.foot-py,k) for k in (px,w,d)]
        z = depth*np.sqrt(np.maximum(0,1-((x+155-cx)/np.maximum(.01,h))**2))
        return np.concatenate((xy,z[...,None]/a.u),-1)


def umbrella(a):
    # Tilt the canopy. Leave the shaft almost upright in the curled hand.
    j = a.m.joint('umbrella',a.p(213,237,96))
    steel = vinyl([158,158,179],.24,.89)
    inside = vinyl([207,121,8],.34,.41,40)
    a.sweep(steel,[(214,225,91,6.4),(220,152,87,6.3),(224,59,87,6.3)],j,n=11,k=15)
    a.sweep(GOLD,[(179,245,89,0),(179,250,89,8.5),(182,261,88,9.2),
                  (194,267,88,8.9),(208,261,89,8.9),(213,247,91,9.5),
                  (214,219,91,9.2),(214,216,91,0)],j,n=26,k=14)
    n = 7
    def canopy(t,rise,lower=False):
        # Each gore has a raised rim between the rounded tips.
        arch = np.sin(n*(t-.15)/2)**2
        r = (87+1.28*arch)*np.cos(rise)
        x,z = r*np.sin(t),r*np.cos(t)
        y = 66*np.sin(rise)+5*arch*np.cos(rise)**6
        if lower:
            y -= 2.4
        return a.p(210+.938*x+.346*y,110+.346*x-.938*y-.121*z,91+.984*z-.181*y)
    u,v,_ = lattice(84,17)
    t = u*(2*np.pi)+.15
    rise = np.pi*v*.5
    upper = canopy(t,rise)
    lower = canopy(t,rise,True)
    mesh_grid(a.m,j,GOLD,upper,u,v)
    mesh_grid(a.m,j,inside,lower[:,::-1],u,v)
    mesh_grid(a.m,j,GOLD,np.stack([lower[0],upper[0]]),u[:2],v[:2])
    # Rounded rolled hem, including the underside visible in profile.
    strand(a.m,j,GOLD,(upper[0]+lower[0])*.5,2.18/a.u,10,follow=(0,1,0))
    for i in range(n):
        az = .15+2*np.pi*i/n
        path = canopy(az,np.linspace(0,np.pi*.5,16))
        rail = 1.24/a.u
        strand(a.m,j,GOLD,path,rail,8,follow=(np.cos(az),0,-np.sin(az)))
        oval(a.m,j,GOLD,path[0],[4.7/a.u]*3,12,8)
        strand(a.m,j,inside,[path[0],a.p(212,67,85)],.79/a.u,7)
    a.ball(GOLD,230,36,76,9.5,10,9.5,j=j,n=18,r=11)
    # A forward thumb encloses the shaft. The wrist meets the shoulder.
    a.sweep(FROST,[(174,294,27,14),(192,277,36,20),(211,268,60,22),
                   (222,255,83,21),(218,238,90,16),(215,234,90,0)],
            j,n=22,k=17,up=(1,0,0))
    a.ball(FROST,222,248,93,20,32,18,j=j,n=24,r=14,spin=.32)
    for i in range(3):
        a.ball(FROST,214-i,231+11*i,107,15.2-i,9.1,11.2,j=j,n=17,r=9,spin=-.23-.12*i)


def drop(a):
    a.bust(FROST,227,w=73,x=144,depth=.95)
    a.meridian(FROST,[(91,310,0,0,0),(91,310,0,41,43),(91,306,0,42,48),
                   (94,288,0,37,42),(110,266,0,30,37),(118,254,0,21,33),(126,242,0,0,0)])
    # A continuous bent peak, with circular sections all the way around.
    x,y,_,w,_,d = a.box('head')
    keys = [(132,261,0,0,0),(132,259,0,42,40),(132,250,0,73,60),
            (134,231,0,92,78),(x,204,0,w,85),(x,178,0,w-3,d),(x,150,0,85,73),
            (x-4,119,0,63,56),(x-6,91,0,42,40),(118,71,0,27,24),
            (102,61,0,12,12),(92,56,0,0,0)]
    profile = curve(keys,50)
    a.meridian(FROST,profile,HEAD,sides=57)
    a.face = DropFace(a,profile)
    a.eyes(vinyl([52,33,39],.24,.87,38),1.3,8)
    a.lens(PINK,77,216,17,11,2,1.6,-.1)
    a.lens(PINK,194,199,16,12,2,1.6,.08)
    for i in range(2):
        x,y,_,_,_,_ = a.box('eye'+str(i))
        with brow(a,i,x-7,y-29):
            a.stroke(INK,[(x-15,y-25,1.2),(x-12,y-31,2.4),(x-6,y-34,2.3),
                          (x+1,y-33,1.5)],1.4)
    with mouth(a,141,205):
        a.inset(vinyl([135,41,40],.38,.12),[(122,201,201),(126,193,213),(141,190,223),
                (156,189,214),(160,195,195)],2,4,n=23)
        a.inset(vinyl([253,101,97],.39,.32),[(126,213,213),(131,204,219),(142,200,222),(153,201,216),
                         (157,205,205)],7.3,1.6,n=23)
    umbrella(a)


def yeti(a):
    ice = vinyl([117,195,254],.38,.56,44)
    blue = vinyl([23,120,214],.26,.68)
    fur = vinyl([251,246,251],.38,.54)
    a.bust(FROST,212,w=151,depth=.68,sides=36)
    for i in range(2):
        x = 155+(2*i-1)*114
        a.ball(ice,x,146,49,22,26,29,n=20,r=13)
        a.ball(blue,x,146,69,14,18,10,n=18,r=10)
    a.ball(FROST,155,152,0,118,121,114,n=34,r=18)
    for i,s in enumerate([-1,1]):
        a.f['cheek'+str(i)] = [a.p(155+s*56,182,107),np.array([31,21,16])/a.u]
    a.volume(ice,[('skin',0),('chin',36),('cheek0',18),('cheek1',18)],n=59,r=33)

    def lock(root,tip,bow,width,out=(0,0,1),j=HEAD,n=9,k=9):
        # Orient each section to the overall fall of the lock, so the
        # curved point stays tapered even on short arcs at the temples.
        r,t = a.p(*root),a.p(*tip)
        delta = t-r
        x = unit(np.cross(delta,out))
        z = unit(np.cross(x,delta))
        u,v,_ = lattice(k,n)
        b = (u*2*np.pi)[...,None]
        v3 = v[...,None]
        w = np.interp(v3,[0,.105,.24,.38,.57,.8,.95,1],[0,.75,.96,1,.82,.42,.098,0])
        shape = 4*v3*(1-v3)*(bow*x+6*z)
        d = width*w*(x*np.sin(b)+.79*z*np.cos(b))
        p = r+delta*v3+(shape+d)/a.u
        mesh_grid(a.m,j,fur,p,u,v)

    # Split the fringe around the cheeks. The curls sweep out over each
    # ear, forward along the jaw and inward at the chin.
    front = [
        (26,240,93, 9,298,126, 9,19),
        (41,235,89, 29,291,116, 13,18),
        (58,223,88, 50,280,107, 12,17),
        (76,210,80, 74,263,102, 11,17),
        (85,190,78, 96,239,96, 13,15),
        (87,167,66, 115,220,86, 6,14),
        (82,146,60, 122,182,81, 6,17),
        (77,113,65, 106,153,81, 9,15),
        (62,91,68, 90,135,95, 8,16),
        (42,76,63, 80,107,101, 9,17)]
    lock((155,239,83),(163,291,126),-7,22,n=12,k=11)
    for s in (-1,1):
        for i,(x,y,z,end,yy,zz,bow,w) in enumerate(front):
            lock((155+s*x,y,z),(155+s*end,yy+s*2,zz+4),-s*bow,w,n=10,k=10)
        # Side locks meet the back behind the ears.
        for i in range(7):
            y = 64+25*i
            x = 93-(y-155)**2*.003
            lock((155+s*x,y,28),(155+s*(x+35),y+44,36),s*(4-1.25*i),19,n=8,k=8)
        for i in range(7):
            x = 12+18*i
            y = 245-14*np.sin(i*.47)
            lock((155+s*x,y,47),(155+s*(x+24),y+55,90),-s*13,18,j='base',n=7,k=8)
            lock((155+s*x,y+11,35),(155+s*(x+36),y+38,44),-s*12,23,j='base',n=7,k=8)
    # Stagger the locks rather than repeating a latitude ring. The
    # hidden back has a central part, flowing down and out to both ears.
    for row,(level,radius,count) in enumerate([(39,84,9),(79,112,12),(131,116,12),(181,103,11)]):
        for i,t in enumerate(np.linspace(-1.66,1.66,count)):
            t += .06*np.sin(i*13+row)
            x,z = np.sin(t),-np.cos(t)
            y = level+7*np.cos(1.1*i+3*row)
            r = (radius-19)*(1 if row>0 else .7)
            d = radius+12-8*row
            skew = 16*np.sin(t*1.1)+7*np.cos(4*i)
            lock((155+x*r,y,z*r),(155+x*d-skew*z,y+73+8*np.sin(3*i),z*d+skew*x),
                 8*np.sin(3*i+.6),26,(x,0,z),n=6,k=6)
    # The crest and asymmetrical fringe are deliberately longer than
    # the surrounding fur. The roots are embedded in the crown.
    crest = a.m.joint('crest',a.p(158,65,25),HEAD)
    hair = [
        [(157,72,22),(170,48,27),(164,28,30),(145,16,30),(134,17,30)],
        [(141,73,29),(134,52,40),(112,38,39),(93,36,34),(79,42,28)],
        [(164,68,12),(183,56,22),(195,45,20),(203,35,18),(206,31,18)],
        [(140,68,67),(123,58,72),(105,62,80),(91,78,93),(86,99,98)],
        [(157,78,58),(178,66,75),(200,69,88),(218,81,93),(220,92,92)],
        [(113,61,75),(139,61,93),(148,75,107),(151,94,112),(169,106,114)],
    ]
    for i,points in enumerate(hair):
        size = [23,20,14,17,17,20][i]
        profile = [(*p,s*size) for p,s in zip(points,[0,.91,1,.59,0])]
        a.sweep(fur,profile,crest,n=15,k=12)

    lock((131,76,73),(115,86,119),11,21,j=crest)
    lock((172,69,77),(194,83,113),-11,21,j=crest)
    for i,s in enumerate((-1,1)):
        x,y,_,w,h,_ = a.box('white'+str(i))
        a.lens(INK,x,y-2-i,w+.2,h+1.1,2.2,.7,j=a.lid(i),n=21,r=5)
        a.lens(vinyl([255,251,246],.33,.51,45),x,y-1.5*i,w,h,5.4,1.7,j=a.lid(i),n=23,r=6)
        with brow(a,i,155+45*s,117):
            a.stroke(blue,[(155+s*26,115-i,6.3),(155+s*36,112-i,8.8),
                           (155+s*54,117-i,6.7),(155+s*67,128-i,1.1)],4.2,n=15,k=9)
    a.eyes(vinyl([26,38,72],.19,.67,38),7.9,3.5)
    a.ball(blue,155,162,134,24,12,13,n=24,r=13)
    with mouth(a,155,197):
        a.inset(vinyl([71,45,67],.44,.09,37),
                 [(86,179,179),(91,172,196),(114,179,215),(154,184,225),
                  (195,177,216),(219,167,196),(224,172,172)],2,3.2,n=34,k=12)
        a.inset(TONGUE,[(119,216,216),(127,206,219),(141,205,222),(155,208,222),
                  (168,204,222),(184,204,217),(193,211,211)],6.2,3,n=25,k=7)
        # One broad central tooth, two smaller incisors and a pair of tusks.
        a.inset(TEETH,[(126,182,182),(132,182,193),(155,184,196),
                  (178,181,192),(186,179,179)],7.1,2.4,n=19,k=6)
        for i,s in enumerate((-1,1)):
            for pts in [[(28,181,181),(32,180,192),(45,177,192),(54,174,174)],
                        [(36,216,216),(44,201,211),(51,199,205),(56,202,202)]]:
                keys = [(155+s*x,y-i*2,b-i*2) for x,y,b in pts]
                a.inset(TEETH,keys[::s],6.2,3,n=11,k=6)


BUILD = {
    'a_bear': bear, 'a_snowman': snowman, 'a_bolt': bolt, 'a_penguin': penguin,
    'a_cactus': cactus, 'a_sun': sun, 'a_drop': drop, 'a_yeti': yeti,
}


def model(guide):
    a = Portrait(guide)
    BUILD[guide['art']](a)
    faces(a)
    gloves(a)
    return a.m
