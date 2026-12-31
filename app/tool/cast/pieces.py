"""Original three-pigment vinyl objects. Y is up, a positive Z faces the player.

The pairs are built at the hero's origin with no second camera transform.
Dimensions used as contact sockets in the authored actions are in model units.
"""
from math import pi

import numpy as np

from city_toy import Toy, star, bezier, GOLD, TEAL, WHITE, NAVY, ICE
from surface import lattice, normal_grid
from mesh import unit
from awards import AWARDS
from weather_pieces import WEATHER
from title_piece import title


def stamp(m):
    # Rubber shoe, brass carriage, then two real grip pads. The bevel is
    # broad enough to leave a bright crescent on both sides at 44 points.
    m.drum(NAVY,(0,.074,0),.667,.074,.043,n=36,finish="satin")
    m.drum(GOLD,(0,.192,0),.714,.118,.063,n=44)
    m.hoop(TEAL,(0,.19,0),.701,.039,pitch=0,n=44)
    m.drum(TEAL,(0,.312,0),.612,.082,.058,n=36)
    m.drum(GOLD,(0,.401,0),.363,.069,.051,n=28)
    for d in (-1,1):
        m.bar(GOLD,(d*.56,.225,0),(d*.769,.225,0),.086,n=12)
        m.ball(TEAL,(d*.797,.225,0),(.105,.169,.208),n=16)
    m.spin(TEAL,(0,0,0),[(0,.417),(.285,.417),(.286,.462),(.242,.498),(.197,.571),
                           (.179,.655),(.184,.752),(.211,.827),(.299,.902),
                           (.369,.958),(.417,1.035),(.439,1.124),(.437,1.202),
                           (.398,1.289),(.324,1.353),(.223,1.397),(.113,1.415),(0,1.42)],n=36)
    m.hoop(GOLD,(0,.579,0),.19,.037,pitch=0,n=30)
    m.hoop(GOLD,(0,.824,0),.207,.034,pitch=0,n=30)
    m.drum(GOLD,(0,1.148,.405),.255,.06,.041,n=28,pitch=90)
    m.cut(TEAL,(0,1.148,.47),star(5,.55)*.211,.039,.017,corner=.027)
    m.cut(TEAL,(0,.004,0),star(5,.55)*.477,.026,.013,corner=.051,pitch=90)


def crown(m):
    # A rolled, hollow band with five tapered peaks. Both sides of each
    # peak are real geometry. The inner gold continues down to the lining.
    u,v,tri = lattice(110,14)
    angle = (u-.5)*2*pi
    peak = (.5+.5*np.cos(5*angle))**1.66
    rise = .617+(.481+.196*np.cos(angle))*peak
    section = np.asarray([
        [.653,.073,0], [.70,.064,0], [.733,.086,0], [.743,.127,0],
        [.75,.192,0], [.868,-.059,1], [.869,-.022,1], [.85,.011,1],
        [.813,.018,1], [.773,.011,1], [.749,-.022,1], [.744,-.061,1],
        [.626,.19,0], [.63,.118,0], [.653,.073,0]])
    r,b,h = section.T[:,:,None]
    radius = r+peak*h*.052
    points = np.stack([radius*np.sin(angle),b+h*rise,radius*np.cos(angle)],-1)
    normal = normal_grid(points)
    normal[0] = normal[-1] = unit(normal[0]+normal[-1])
    m.patch(points,tri,m.part,m.material(GOLD,"polish"),np.stack([u,v],-1),normal)
    # Flush velvet lining rests on the supporting hand.
    m.drum(TEAL,(0,.068,0),.68,.058,.029,n=38,finish="satin")
    m.hoop(GOLD,(0,.111,0),.709,.101,pitch=0,n=46)
    m.hoop(GOLD,(0,.348,0),.762,.069,pitch=0,n=46)
    m.spin(TEAL,(0,0,0),[(.705,.127),(.756,.127),(.794,.171),(.799,.248),
                           (.78,.291),(.752,.322),(.697,.31)],n=52,loop=True)
    for i in range(5):
        a = 2*pi*i/5
        height = 1.098+.196*np.cos(a)
        m.ball(GOLD,(.857*np.sin(a),height,.857*np.cos(a)),.129,n=16)
        if i:
            m.ball(TEAL,(.847*np.sin(a),.672,.847*np.cos(a)),.099,n=12)
    for d in (-1,1):
        for a in (.62,1.42,2.21,2.94):
            m.ball(WHITE,(d*.787*np.sin(a),.224,.787*np.cos(a)),.053,n=10)
    # A lozenge-shaped enamel setting and a high, four-point reflection.
    lozenge = np.array([(0,-.343),(.299,.023),(.196,.248),(-.196,.248),(-.299,.023)])
    m.cut(GOLD,(0,.654,.832),lozenge,.114,.041,corner=.062)
    m.cut(TEAL,(0,.658,.939),lozenge*.798,.078,.037,corner=.053)
    m.cut(WHITE,(-.024,.69,1.009),star(4,.351)*[.128,.167],.028,.011,corner=.017)


def powder(m):
    # Six independent clumps, each with a trailing grain. No permanent
    # scenery is baked into any of the 72 city models.
    for i in range(6):
        a = i*pi/3+.273
        x,z = np.sin(a),np.cos(a)
        c = np.array([.784*x,.126,.546*z])
        with m.move("puff"+str(i),c):
            m.ball(WHITE,c,(.181,.132,.141),n=10,rows=6,finish="powder")
            m.ball(WHITE,c+[.142*z,-.038,-.134*x],(.12,.091,.105),n=8,rows=5,finish="powder")
            m.ball(ICE,c+[-.119*z,.101,.124*x],.063,n=8,rows=5,finish="satin")
            m.ball(WHITE,c+[.144*x,.251+.07*(i%2),.124*z],.045,n=7,rows=4,finish="powder")


BUILD = {"stamp": stamp, "crown": crown, "snowPuff": powder, **AWARDS, **WEATHER, "titleGauge":title}


def model(name):
    m = Toy()
    BUILD[name](m)
    if name.endswith("Badge"):
        # Place the lowest ribbon or shield edge on the same contact plane.
        foot = min(part["POSITION"][:,1].min() for part in m.verts)
        for part in m.verts:
            part["POSITION"][:,1] -= foot
        for bone,(index,pivot,parent) in m.bones.items():
            if bone != "base":
                m.bones[bone] = index, np.float32(pivot-[0,foot,0]), parent
    assert len(m.pigments) == len(m.verts) and len(set(m.pigments)) <= 3
    for v in m.verts:
        v["POSITION"] = np.rint(v["POSITION"]*8192)/8192
        v["NORMAL"] = unit(np.rint(v["NORMAL"]*2048))
    return m
