"""Four tiny weather performers on the same axes as the city toys.

A neutral WebP doubles as the icon. Each independent prop joint's pivot
is its anchor when the cue carries it away from that compact layout.
"""
from math import pi
import numpy as np
from city_toy import GOLD, CORAL, NAVY, WHITE, ICE, BLUE, star, bezier


def eyes(m, center, separation, radius, tip, color=NAVY, glint=WHITE):
    for i,d in enumerate((-1,1)):
        anchor = np.array(center)+[d*separation,0,0]
        with m.move("eye"+str(i),anchor):
            m.ball(color,anchor,(radius,1.37*radius,.77*radius),n=12,roll=d*tip,finish="eye")
            m.ball(glint,anchor+[-.28*radius,.45*radius,.648*radius],radius*.275,n=8)


def curve(m, color, y, z, size, up=True):
    d = 1 if up else -1
    path = bezier([(-size,y,z),(0,y-1.33*d*size,z+.04),(size,y,z)],7)
    m.pipe(color,path,size*.295,n=8,finish="eye")


def snow(m):
    # Ice-blue lower lip is the first part to hit. The centre lobe rolls
    # over that lip as the layer compresses into the actor.
    with m.move("bank",(0,.64,0)):
        m.ball(ICE,(0,.645,0),(.941,.233,.578),n=24,finish="satin")
        m.ball(WHITE,(0,.772,.016),(.956,.245,.611),n=24,finish="powder")
        for d in (-1,1):
            m.ball(WHITE,(d*.527,.938,.003),(.348,.328,.423),n=16,finish="powder")
            m.ball(WHITE,(d*.643,.7,.363),(.219,.177,.182),n=14,finish="powder")
        m.ball(WHITE,(0,1.111,.081),(.547,.48,.492),n=22,finish="powder")
        m.ball(WHITE,(-.069,1.477,.008),(.285,.206,.282),n=14,finish="powder")
        m.ball(WHITE,(-.243,1.617,.007),(.129,.117,.155),n=12,finish="powder")
        eyes(m,(0,1.174,.538),.202,.081,4)
        curve(m,NAVY,1.074,.572,.096)
        for d in (-1,1):
            m.ball(ICE,(d*.309,1.044,.486),(.088,.038,.035),n=10)
        m.cut(ICE,(.018,1.467,.4),star(4,.45)*[.107,.134],.021,.009,.016)
    for i in range(6):
        d = -1 if i%2==0 else 1
        x,y,z = [(.821,1.421,.081),(.579,1.653,-.125),(.91,.422,.164)][i//2]
        c = np.array([d*x,y+.048*d,z])
        with m.move("flock"+str(i),c):
            if i<2:
                m.cut(WHITE,c,star(6,.487)*.138,.052,.016,.018)
            else:
                m.ball(WHITE,c,.089 if i<4 else .109,n=10,finish="powder")
            m.ball(ICE,c+[-.124*d,.127,.026],.046,n=8,finish="satin")


def rain(m):
    # The two side lobes twist in opposite directions around the face.
    with m.move("vapor",(0,1.402,0)):
        m.ball(BLUE,(0,1.266,0),(.871,.274,.423),n=20)
        m.ball(BLUE,(-.083,1.506,.03),(.568,.46,.456),n=20)
        m.ball(BLUE,(.284,1.486,-.071),(.363,.371,.403),n=16)
        for i,d in enumerate((-1,1)):
            with m.move("wring"+str(i),(d*.379,1.362,0)):
                m.ball(BLUE,(d*.601,1.329,.044),(.397,.337,.368),n=16)
                m.ball(ICE,(d*.831,1.41,.294),(.064,.074,.034),roll=d*-32,n=10)
        # Give the front a continuous swollen forehead and a determined face.
        m.ball(BLUE,(0,1.391,.234),(.571,.365,.29),n=20)
        eyes(m,(0,1.438,.499),.197,.076,17,glint=ICE)
        m.ball(NAVY,(0,1.291,.513),(.074,.064,.039),n=12,finish="eye")
        m.ball(ICE,(-.271,1.81,.339),(.107,.04,.037),roll=26,n=10)
    drops = [(-.664,.754),(-.329,.449),(0,.701),(.329,.451),(.664,.747),(-.685,.254),(.685,.271)]
    for i,(x,y) in enumerate(drops):
        center = (x,y,.094-.081*(i%2))
        with m.move("drop"+str(i),center):
            m.spin(ICE,center,[(0,-.147),(.07,-.13),(.111,-.083),(.12,-.025),
                                (.109,.034),(.043,.168),(.017,.211),(0,.224)],n=12)
            m.ball(ICE,(x-.043,y+.007,center[2]+.107),(.028,.057,.019),roll=-26,n=8)

def heat(m):
    # The face and the pinwheel revolve separately. Each ribbon is a
    # curved solid with round ends, visible even in a 24-degree turn.
    c = (0,1.136,0)
    with m.move("sun",c):
        with m.move("rays",c):
            for i in range(9):
                with m.orient(c,roll=i*40):
                    m.cut(CORAL,(0,1.839,0),[(-.139,-.122),(-.069,.084),(.061,.171),
                                              (.129,-.094),(.064,-.139)],.087,.033,.048)
        m.ball(GOLD,c,(.632,.631,.488),n=28,rows=16)
        for d in (-1,1):
            m.box(NAVY,(d*.257,1.193,.448),(.23,.151,.067),.125,.047,yaw=15*d,n=5)
            m.bar(GOLD,(d*.246-.054,1.175,.521),(d*.246+.018,1.252,.521),.018,n=9)
            m.ball(CORAL,(d*.381,1.006,.376),(.078,.042,.047),n=10)
        m.bar(NAVY,(-.524,1.278,.325),(.524,1.278,.325),.04,n=10)
        m.bar(NAVY,(-.074,1.246,.483),(.074,1.246,.483),.048,n=10)
        curve(m,NAVY,.974,.457,.133)
    for i in range(3):
        x = (i-1)*.475
        y = .313 if i!=1 else .243
        c = np.array([x,y,.242])
        with m.move("wave"+str(i),c):
            path = bezier([(-.061,-.157,0),(.227,-.078,0),(-.195,.114,0),(.022,.207,0)],11)
            m.pipe(CORAL,path+c,.049,n=9)


def cold(m):
    # A little ice face emerges from a band of blue crystals. Each pillar
    # has a different shoulder and a light-catching ridge on its bevel.
    for i,(x,y) in enumerate([(-.718,1.252),(.718,1.279),(-.412,1.748),(.412,1.862)]):
        d = np.sign(x)
        c = (x,.117,.083 if i<2 else -.084)
        with m.move("spike"+str(i),c):
            with m.orient(c,roll=-d*(9 if i<2 else 3)):
                h = y-.117
                profile = np.array([(-.182,.078),(-.169,.81),(.029,1),(.172,.764),(.156,.062)])*[1,h]
                m.cut(BLUE,c,profile,.148,.035,.082)
                m.cut(ICE,(x,.117,c[2]+.101),profile*[.682,.935],.087,.021,.053)
                m.cut(WHITE,(x,.117+c[2]*.06,c[2]+.183),
                      [(-.082,.748*h),(.021,.896*h),(-.019,.685*h),(-.072,.612*h)],.019,.004,.011)
    with m.move("chip",(0,.076,.167)):
        m.box(BLUE,(0,.597,.151),(.561,.516,.299),.206,.144,n=5)
        m.box(ICE,(0,.663,.246),(.543,.503,.296),.199,.166,n=5)
        m.cut(WHITE,(.272,1.077,.493),star(4,.391)*[.106,.136],.026,.011,.017)
        eyes(m,(0,.741,.533),.205,.076,-11,color=BLUE)
        m.box(BLUE,(0,.519,.531),(.18,.08,.04),.064,.019,finish="eye")
        m.box(WHITE,(0,.516,.565),(.149,.054,.02),.043,.013)
        for i in (-1,0,1):
            m.bar(BLUE,(i*.073,.478,.583),(i*.073,.552,.583),.009,n=8)
    for i in range(5):
        x = (i-2)*.404
        y = .213+.064*(i%2)
        c = (x,y,.407 if i%2 else .435)
        with m.move("rime"+str(i),c):
            m.ball(WHITE,c,(.274,.188,.169),n=12,finish="powder")
            m.ball(ICE,(x+.164,y+.09,c[2]),.104,n=10)


WEATHER = {"snowDump":snow, "rainBurst":rain, "heatShimmer":heat, "coldSnap":cold}
