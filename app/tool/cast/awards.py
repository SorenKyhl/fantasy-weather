"""Original vinyl collectibles. All relief, cut-outs and inscriptions are
physical solids. Positive Y is up, +Z faces the player. No baked type.
"""
from math import pi

import numpy as np
from city_toy import bezier, star, GOLD, NAVY, TEAL, WHITE, ICE, CORAL


def week(m):
    # The bowl has a rolled rim and a full inner wall. A mound of powder
    # breaks the silhouette above the lip. Independent handles can ring.
    m.drum(TEAL,(0,.095,0),.545,.095,.067,n=32)
    m.drum(GOLD,(0,.164,0),.511,.056,.036,n=32)
    m.drum(TEAL,(0,.245,0),.436,.084,.051,n=30)
    m.spin(GOLD,(0,0,0),[(0,.28),(.372,.28),(.356,.354),(.29,.389),(.197,.43),
                          (.145,.49),(.129,.592),(.148,.681),(.219,.766),(0,.79)],n=26)
    m.hoop(TEAL,(0,.562,0),.141,.059,pitch=0,n=22)
    for d,side in ((-1,"L"),(1,"R")):
        with m.move("handle"+side,(.468*d,1.28,0)):
            top = bezier([(.562,1.456,0),(.752,1.58,0),(1.04,1.571,0),(.914,1.242,0)],9)
            low = bezier([(.914,1.242,0),(.841,1.038,0),(.569,.929,0),(.386,.924,0)],9)
            path = np.concatenate([top,low[1:]])*[d,1,1]
            m.pipe(GOLD,path,np.linspace(.089,.069,len(path)),n=10,round_ends=False)
            m.ball(GOLD,(.456*d,.925,0),(.103,.117,.113),n=12)
    m.spin(GOLD,(0,0,0),[(.05,.697),(.159,.686),(.263,.742),(.397,.833),(.502,.963),
                          (.563,1.073),(.605,1.24),(.626,1.416),(.632,1.52),(.659,1.566),
                          (.649,1.613),(.596,1.631),(.548,1.594),(.549,1.485),
                          (.514,1.227),(.433,.996),(.316,.88),(.118,.811),(.05,.804)],n=40,loop=True)
    m.hoop(GOLD,(0,1.556,0),.612,.073,pitch=0,n=38)
    m.hoop(TEAL,(0,1.448,0),.621,.033,pitch=0,n=36)
    with m.move("snow",(0,1.508,0)):
        m.ball(WHITE,(0,1.575,0),(.555,.205,.52),n=22,finish="powder")
        for x,y,z,r in ((-.331,1.614,.048,.198),(-.13,1.715,.08,.212),
                        (.128,1.69,-.016,.239),(.326,1.633,.083,.162),(.036,1.651,.258,.184)):
            m.ball(WHITE,(x,y,z),r,n=12,finish="powder")
    m.drum(GOLD,(0,1.152,.543),.324,.083,.036,n=28,pitch=90)
    m.drum(TEAL,(0,1.152,.615),.273,.044,.035,n=28,pitch=90)
    with m.move("emblem",(0,1.152,.65)):
        m.cut(WHITE,(0,1.159,.676),star(5,.542)*.233,.052,.023,corner=.038)
    for d in (-1,1):
        m.ball(WHITE,(d*.209,.247,.383),.039,n=9)
    m.box(GOLD,(0,.245,.419),(.145,.059,.028),.035,.016)


def season(m):
    # A globe cradled by two gilded wings on a stepped podium. Deep blue
    # lacquer makes this a different silhouette and value from the cup.
    m.drum(NAVY,(0,.117,0),.584,.117,.064,n=32)
    m.hoop(GOLD,(0,.106,0),.571,.037,pitch=0,n=32)
    m.drum(GOLD,(0,.249,0),.503,.064,.038,n=32)
    m.spin(NAVY,(0,0,0),[(0,.248),(.42,.25),(.44,.318),(.391,.452),(.296,.527),
                          (.242,.586),(.211,.684),(.225,.765),(0,.796)],n=24)
    m.drum(GOLD,(0,.688,0),.282,.082,.057,n=28)
    m.hoop(GOLD,(0,.478,0),.336,.038,pitch=0,n=26)
    diamond = np.array([(0,-.172),(.165,0),(0,.172),(-.165,0)])
    m.cut(GOLD,(0,.363,.424),diamond,.045,.023,corner=.034)
    m.cut(ICE,(0,.363,.471),.718*diamond,.029,.016,corner=.022)
    for d,side in ((-1,"L"),(1,"R")):
        with m.move("wing"+side,(d*.226,.711,0)):
            # Three overlapping, curved feathers. Scoop out a crescent
            # of sky beneath each tip so it survives the 44 pt turn.
            for k in range(3):
                tip = np.array([[.993,1.713],[.928,1.311],[.782,1.012]])[k]
                base = np.array([.162,.708-.052*k])
                edge = bezier([base,[.39,.827],[tip[0]-.121,tip[1]-.125],tip],9)
                back = bezier([tip,[tip[0]+.016,tip[1]-.173],[.737-.079*k,.639-.047*k],
                                [.215,.556-.032*k]],11)
                outline = np.concatenate([edge,back[1:]])*[d,1]
                m.cut(GOLD,(0,0,-.091+.097*k),outline,.106,.032)
            m.ball(GOLD,(d*.202,.688,.114),(.143,.149,.133),n=12)
    # Real meridians sit just above the ice. Tilting the whole cage
    # gives a different reflection during every phase of the flourish.
    center = np.array([0,1.255,0])
    with m.move("orb",center):
        with m.orient(center=center,roll=-14):
            m.ball(ICE,center,.482,n=28,rows=15)
            m.hoop(GOLD,center,.483,.034,pitch=0,n=36)
            for yaw in (-35,35):
                m.hoop(GOLD,center,.482,.027,pitch=90,yaw=yaw,n=32)
    with m.move("crest",(0,1.681,0)):
        m.drum(NAVY,(0,1.711,0),.181,.064,n=20)
        m.hoop(GOLD,(0,1.743,0),.175,.038,pitch=0,n=20)
        points = np.array([(-.169,-.069),(-.258,.147),(-.092,.052),(0,.222),
                           (.092,.052),(.258,.147),(.169,-.069)])
        m.cut(GOLD,(0,1.795,.016),points,.085,.016,corner=.032)
        m.ball(GOLD,(0,1.985,.016),.045,n=10)


def snow_medal(m):
    # The ice-blue ribbons are split once. Pick out the top face of the ice
    # and leave a broad navy field behind the six-limbed snowflake.
    for d,side in ((-1,"L"),(1,"R")):
        with m.move("tail"+side,(d*.284,.931,-.091)):
            ribbon = np.array([(.055,.848),(.141,.083),(.418,.224),(.662,.015),
                               (.519,.938)])*[d,1]
            m.cut(ICE,(0,0,-.107),ribbon,.08,.029,corner=.052)
            stripe = np.array([(.277,.916),(.371,.199),(.424,.22),(.488,.167),(.398,.916)])*[d,1]
            m.cut(WHITE,(0,0,-.021),stripe,.027,.009,corner=.017)
    m.drum(ICE,(0,1.191,0),.789,.154,.077,n=42,pitch=90)
    m.drum(NAVY,(0,1.191,.122),.679,.099,.061,n=38,pitch=90,finish="satin")
    m.hoop(WHITE,(0,1.191,.146),.717,.032,n=36)
    with m.move("crystal",(0,1.191,.246)):
        center = np.array([0,1.191,.246])
        for i in range(6):
            a = i*pi/3
            axis = np.array([np.sin(a),np.cos(a),0])
            side = np.array([axis[1],-axis[0],0])
            m.bar(WHITE,center,center+.539*axis,.058,n=9)
            for d in (-1,1):
                m.bar(WHITE,center+.263*axis,center+.416*axis+.157*d*side,.046,n=8)
        m.drum(WHITE,center,.187,.081,.031,n=6,pitch=90)
        m.drum(ICE,center+[0,0,.078],.117,.033,.022,n=6,pitch=90)


def upset(m):
    # An underdog's sharp climb breaks out of the shield. Two coral
    # flares recoil separately on the reveal.
    outline = np.array([(0,-.938),(.558,-.502),(.744,-.178),(.831,.573),
                        (0,.844),(-.831,.573),(-.744,-.178),(-.558,-.502)])
    m.cut(CORAL,(0,.99,0),outline,.148,.052,corner=.128)
    m.cut(NAVY,(0,.99,.131),outline*.836,.086,.033,corner=.093)
    m.cut(CORAL,(0,.99,-.139),star(4,.451)*.41,.064,.025,corner=.059,finish="satin")
    for d,side in ((-1,"L"),(1,"R")):
        with m.move("spark"+side,(d*.654,1.59,.089)):
            m.bar(GOLD,(d*.684,1.66,.096),(d*.846,1.814,.096),.062,n=10)
            m.bar(CORAL,(d*.839,1.483,.049),(d*.958,1.514,.049),.055,n=9)
    with m.move("arrow",(0,1.027,.245)):
        profile = np.array([(-.452,-.71),(-.139,-.065),(-.498,-.078),
                            (-.096,.512),(-.275,.51),(.517,.982),
                            (.371,.208),(.229,.346),(.043,.121),(.355,.108)])
        m.cut(GOLD,(0,1.017,.266),profile,.093,.021,corner=.042)


def perfect(m):
    # Three lineup cards with a single check. Seven white studs mark
    # the active spots and light up in order during the pop.
    for d,side in ((-1,"L"),(1,"R")):
        with m.move("card"+side,(d*.19,.394,-.182)):
            x,y,z = d*.351,1.012,-.183
            m.box(NAVY,(x,y,z),(.438,.741,.108),.145,.056,roll=-d*19,n=4)
            m.box(WHITE,(x,y,z+.063),(.389,.681,.079),.113,.047,roll=-d*19,n=4)
            for i in range(3):
                m.box(TEAL,(d*(.61+.059*i),1.089+.161*i,z+.137),(.103,.04,.032),
                      .029,.015,roll=-d*19,n=3)
    m.box(NAVY,(0,1.012,.008),(.596,.943,.139),.189,.069,n=5)
    m.box(TEAL,(0,1.014,.108),(.544,.872,.123),.141,.063,n=5)
    m.drum(NAVY,(0,1.175,.203),.476,.108,.067,n=32,pitch=90)
    with m.move("check",(0,1.175,.295)):
        tick = np.array([(-.414,-.016),(-.271,.138),(-.093,-.005),(.25,.335),
                         (.408,.166),(-.095,-.304)])
        m.cut(WHITE,(0,1.175,.328),tick,.073,.034,corner=.069)
    m.box(NAVY,(0,.441,.214),(.494,.128,.052),.087,.028)
    for i in range(7):
        at = ((i-3)*.128,.441,.267)
        with m.move("spot"+str(i),at):
            m.ball(WHITE,at,(.051,.067,.044),n=10)


def ticket(m):
    # Notches are genuine negative space in the contour. A separate
    # hinged tear-off stub runs along the right edge. The large recessed
    # face is reserved for the six-character code drawn by the app.
    full = np.array([[-1.045,-.586],[.421,-.586],[.519,-.48],[.519,.48],
                     [.421,.586],[-1.045,.586],[-1.045,.142],[-.928,.079],
                     [-.928,-.079],[-1.045,-.142]])
    m.cut(TEAL,(0,.586,0),full,.136,.036,corner=.058)
    m.box(NAVY,(-.225,.586,.111),(.614,.286,.054),.111,.031,n=4,finish="satin")
    for d in (-1,1):
        y = .586+d*.414
        m.box(GOLD,(-.225,y,.113),(.311,.026,.038),.024,.016)
        for x in (-.626,.176):
            m.ball(GOLD,(x,y,.143),.046,n=10)
    with m.move("stub",(.49,.586,0)):
        contour = np.array([[.491,-.485],[.584,-.586],[1.045,-.586],[1.045,-.148],
                            [.916,-.069],[.916,.069],[1.045,.148],[1.045,.586],
                            [.584,.586],[.491,.485]])
        m.cut(GOLD,(0,.586,0),contour,.134,.034,corner=.059)
        m.cut(NAVY,(.732,.586,.143),star(5,.546)*.169,.043,.013,corner=.022)
        for d in (-1,1):
            for j in range(2):
                m.box(NAVY,(.762,.586+d*(.304+.104*j),.126),(.122,.027,.027),.024,.016)
    for i in range(6):
        m.box(NAVY,(.481,.226+.144*i,.13),(.028,.046,.024),.021,.014)
    m.cut(NAVY,(-.229,.586,-.113),star(5,.576)*.47,.053,.024,corner=.045)
    m.cut(GOLD,(-.229,.586,-.161),star(5,.576)*.322,.036,.017,corner=.033)


AWARDS = {"weekTrophy":week,"seasonTrophy":season,"snowBadge":snow_medal,
          "upsetBadge":upset,"lineupBadge":perfect,"inviteTicket":ticket}
