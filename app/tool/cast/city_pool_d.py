"""Last eight free cities, Savannah to Cincinnati."""
import numpy as np
from city_toy import BLUE, CORAL, GOLD, ICE, NAVY, TEAL, WHITE, bezier
from city_league import leaf


OBJECTS = {
    "Savannah": "Magnolia blossom",
    "Richmond": "Cardinal",
    "Birmingham": "Steel anvil",
    "Tulsa": "Pumpjack",
    "Madison": "Dairy barn",
    "Des Moines": "Sweet corn",
    "Louisville": "Horseshoe",
    "Cincinnati": "Flying pig",
}


def savannah(t):
    with t.orient(roll=11, yaw=-12, pitch=25):
        for s in (-1, 1):
            leaf(t, (0, .527, -.146), (s*1.064, .171, .02), .262, bend=.36)
        with t.move("bloom", (0, .611, 0)):
            t.ball(GOLD, (0, 1.237, 0), (.258, .364, .251), n=18)
            for i in range(9):
                a = 2*np.pi*i/9
                t.ball(GOLD, (.251*np.cos(a), 1.302, .251*np.sin(a)), (.069, .191, .067), n=10)
            for i in range(7):
                with t.orient(yaw=i*360/7):
                    t.ball(WHITE, (0, .973, .394), (.436, .581, .127), pitch=33, n=18)
            for i in range(5):
                with t.orient(yaw=36+i*72):
                    t.ball(WHITE, (0, .786, .531), (.493, .612, .161), pitch=61, n=20)


def richmond(t):
    with t.orient(roll=-7):
        t.pipe(CORAL, [(.341, .677, 0), (.988, .244, 0)], [.271, .106])
        t.ball(CORAL, (-.027, .777, 0), (.708, .612, .427), roll=-22, n=22, rows=14)
        with t.move("nod", (-.322, .914, 0)):
            t.ball(CORAL, (-.368, 1.239, 0), (.532, .524, .472), n=20, rows=14)
            t.pipe(CORAL, bezier([(-.376, 1.593, 0), (-.101, 1.751, 0), (-.053, 2.071, 0)]),
                   np.linspace(.211, .041, 9), n=16, flatten=1.16)
            t.ball(NAVY, (-.662, 1.171, 0), (.268, .248, .421), roll=-26, n=18)
            t.spin(GOLD, (-.739, 1.161, 0), [(0, -.098), (.184, -.081), (.197, .094),
                   (.128, .267), (.053, .376), (0, .392)], roll=92, n=16)
            for sign in (-1, 1):
                t.ball(NAVY, (-.51, 1.307, .441*sign), .094, n=14)
                t.ball(GOLD, (-.546, 1.342, .52*sign), .031, n=10)
        for sign in (-1, 1):
            with t.move("flipper"+str(int(sign > 0)), (.016, .923, .349*sign)):
                t.ball(CORAL, (.199, .799, .378*sign), (.511, .316, .168), roll=-22, n=18)
                t.pipe(CORAL, [(.236, .831, .513*sign), (.61, .637, .452*sign)],
                       [.071, .047], n=10)


def birmingham(t):
    with t.orient(roll=8, yaw=18):
        # From horn to heel. Keep the waist cut deep enough to survive
        # the smallest plate and let the light catch the hardened face.
        outline = [(-.601, .032), (.876, .032), (.876, .239), (.533, .48),
                   (.556, .763), (1.032, .997), (1.032, 1.432), (-.655, 1.432),
                   (-.601, 1.017), (-.209, .761), (-.174, .49), (-.601, .266)]
        t.cut(BLUE, (0, 0, 0), outline, .368, .071, .138, smooth=4)
        t.box(ICE, (.194, 1.397, 0), (.874, .106, .411), .078, .066)
        t.spin(ICE, (-.61, 1.285, 0), [(0, -.11), (.286, -.11), (.284, .046), (.162, .359),
               (.078, .628), (0, .696)], roll=76, n=18)
        t.drum(ICE, (.151, 1.032, 0), .084, .383, .051, pitch=90)


def tulsa(t):
    with t.orient(yaw=-12, roll=4):
        for side in (-1, 1):
            x = .424*side-.052
            for z in (.173, -.173):
                t.bar(TEAL, (x, .122, z), (-.063, 1.406, z), .09)
        t.bar(TEAL, (-.391, .47, .189), (.276, .47, .189), .059)
        # A weighted horsehead and the walking beam see-saw on the
        # trunnion. The rod hangs vertically under the forward end.
        with t.move("beam", (-.057, 1.394, 0)):
            t.box(GOLD, (.033, 1.394, 0), (.793, .118, .264), .111, .086, roll=12)
            t.cut(CORAL, (0, 0, 0), [(-.946, .759), (-.56, 1.106), (-.439, 1.487),
                  (-.973, 1.648), (-1.079, 1.34)], .234, .064, .118)
            t.drum(GOLD, (.733, 1.462, 0), .244, .238, .068, pitch=90, n=20)
            with t.move("rod", (-.964, 1.046, 0)):
                t.bar(GOLD, (-.964, .279, 0), (-.964, 1.046, 0), .057)
                t.box(TEAL, (-.964, .273, 0), (.116, .138, .144), .069, .047)
        t.drum(TEAL, (-.057, 1.394, 0), .165, .292, .047, pitch=90, n=20)
        t.drum(GOLD, (-.057, 1.394, 0), .083, .321, .039, pitch=90)


def madison(t):
    with t.orient(yaw=-24):
        t.cut(CORAL, (0, 0, 0), [(-.791, .039), (.791, .039), (.791, .986),
              (.526, 1.504), (0, 1.78), (-.526, 1.504), (-.791, .986)],
              .612, .069, .081, smooth=4)
        for side in (-1, 1):
            t.box(BLUE, (.707*side, 1.261, 0), (.092, .386, .733), .069, .054, roll=29*side)
            t.box(BLUE, (.281*side, 1.669, 0), (.402, .101, .733), .081, .064, roll=-27*side)
            t.box(WHITE, (.452*side, .472, .619), (.067, .444, .044), .043, .034)
            t.bar(WHITE, (-.359, .487-side*.338, .619), (.359, .487+side*.338, .619), .056)
            t.box(WHITE, (.781*side, .533, -.01), (.199, .177, .042), .061, .033, yaw=90)
        t.box(WHITE, (0, .934, .62), (.541, .073, .046), .047, .031)
        t.box(WHITE, (0, 1.301, .62), (.188, .159, .064), .064, .047)
        t.box(BLUE, (0, 1.301, .682), (.114, .09, .031), .036, .027)


def des_moines(t):
    with t.orient(roll=-22):
        t.ball(GOLD, (0, 1.137, 0), (.465, .822, .445), n=22, rows=16)
        # Coarse, slightly staggered kernel rows leave visible grooves.
        for i in range(8):
            with t.orient(yaw=i*45):
                for j in range(5):
                    y = .796+j*.249
                    r = (.321, .354, .344, .31, .229)[j]
                    t.box(GOLD, (0, y, r), (r*.427, .142, .122),
                          .083, .072, pitch=-(j-2)*11, n=2)
        t.ball(GOLD, (0, 1.889, 0), (.243, .126, .231), n=14)
        t.drum(TEAL, (0, .183, 0), .18, .163, .068)
        for s in (-1, 1):
            with t.move("husk"+str(int(s > 0)), (0, .33, .056*s)):
                p = bezier([(-.059*s, .217, .13), (.542*s, .517, .527),
                             (.647*s, 1.103, .229), (.743*s, 1.529, .091)], 14)
                t.pipe(TEAL, p, .043+.244*np.sin(np.linspace(.114, 1, len(p))*np.pi),
                       flatten=.941, n=16)
        t.ball(TEAL, (0, .557, .025), (.496, .379, .464), n=16)


def louisville(t):
    with t.orient(roll=18, yaw=-12):
        # Forged U with flat ends and a rounded web. The dark insets
        # mark the nail seats on both faces of the shoe.
        a = np.linspace(0, -np.pi, 22)
        arc = list(zip(.691*np.cos(a), .882+.703*np.sin(a)))
        p = [(.571, 1.588), (.653, 1.277), *arc, (-.653, 1.277), (-.571, 1.588)]
        t.pipe(GOLD, [(x, y, 0) for x, y in p], .228, flatten=.718, n=18)
        for sign in (-1, 1):
            t.box(GOLD, (.549*sign, 1.69, 0), (.269, .152, .182),
                  .092, .072, roll=sign*12)
            for x, y in [(.649, 1.227), (.673, .753), (.44, .341)]:
                for z in (-1, 1):
                    t.drum(NAVY, (x*sign, y, .151*z), .072, .023, .017, pitch=90, n=12)


def cincinnati(t):
    with t.orient(roll=9, yaw=-8):
        t.ball(CORAL, (.063, .788, 0), (.732, .671, .612), n=24, rows=16)
        for sign in (-1, 1):
            t.cut(CORAL, (0, 0, .188), np.array([(.146, 1.327), (.646, 1.634),
                  (.543, 1.063)])*[sign, 1], .136, .063, .096)
            t.ball(NAVY, (.323*sign-.031, .931, .546), (.064, .091, .061), n=14)
            t.ball(WHITE, (.323*sign-.044, .964, .593), .02, n=8)
            t.ball(CORAL, (.379*sign, .286, .162), (.149, .271, .18), roll=-27*sign)
            with t.move("wing"+str(int(sign > 0)), (.536*sign, .831, -.038)):
                for i in range(3):
                    t.ball(WHITE, ((.873+.054*i)*sign, .625+.197*i, -.061),
                           (.257+.081*i, .137, .152), roll=sign*(i*12+6), n=16)
        with t.move("nose", (0, .653, .593)):
            t.ball(CORAL, (-.083, .651, .612), (.336, .217, .165), n=22)
            for sign in (-1, 1):
                t.ball(NAVY, (-.083+sign*.133, .668, .761), (.043, .069, .026), n=10)
