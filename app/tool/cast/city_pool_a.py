"""First sixteen free cities, in the same order as the platform view."""
import numpy as np

from city_toy import GOLD, TEAL, ICE, BLUE, CORAL, WHITE, NAVY, bezier
from city_league import leaf
from mesh import unit
from surface import lattice

OBJECTS = {
    "Boston": "Lobster",
    "Minneapolis": "Snowflake mitten",
    "Salt Lake City": "Beehive",
    "Atlanta": "Peach",
    "Fargo": "Fleece trapper hat",
    "Las Vegas": "Slot machine",
    "Pittsburgh": "Steelworker’s hard hat",
    "San Francisco": "Cable car",
    "Detroit": "Motor City sedan",
    "Nashville": "Stage microphone",
    "Boise": "Baked potato",
    "Albuquerque": "Hot air balloon",
    "New York": "Liberty torch",
    "Raleigh": "Acorn",
    "Houston": "Space shuttle",
    "Billings": "Cowboy hat",
}


def boston(t):
    # Two opposing curved jaws. Leave dark sky visible in each open claw.
    t.ball(CORAL, (0, .914, 0), (.331, .507, .224), n=18)
    for i in range(3):
        t.ball(CORAL, (0, .367+i*.129, .019), (.151+.047*i, .099, .108+.023*i))
    for side in (-1, 1):
        with t.move("claw"+str(int(side > 0)), (side*.236, .903, 0)):
            t.pipe(CORAL, [(side*.241, .883, 0), (side*.562, .887, 0),
                           (side*.692, 1.18, .022)], [.08, .079, .105], n=10)
            t.ball(CORAL, (side*.683, 1.32, .004), (.243, .26, .184), n=16)
            p = bezier([(side*.765, 1.273, 0), (side*.929, 1.626, 0),
                        (side*.65, 1.858, .007)])
            t.pipe(CORAL, p, np.linspace(.168, .049, len(p)), n=12)
            t.bar(CORAL, (side*.562, 1.414, .028), (side*.452, 1.601, .048), .094)
        t.ball(CORAL, (side*.128, .219, .004), (.197, .115, .109), roll=-side*27, n=14)
        t.ball(CORAL, (side*.148, 1.278, .082), .109, n=12)
        t.ball(NAVY, (side*.141, 1.307, .167), .069, n=12)
        t.ball(WHITE, (side*.141-.016, 1.332, .228), .017, n=8)
        t.pipe(CORAL, bezier([(side*.069, 1.291, 0), (side*.045, 1.506, 0),
                               (side*.241, 1.652, 0)], 5), .038, n=8)
        for i in range(2):
            t.bar(CORAL, (side*.193, .656+.099*i, 0), (side*(.368+i*.106), .491+.171*i, 0), .048, n=8)


def flake(t, center, radius, color=WHITE, detail=True):
    # Six equal branches, chunky enough to preserve the valleys at 28 pt.
    with t.orient(scale=radius, shift=center):
        t.ball(color, (0, 0, 0), .197, n=8)
        for j in range(6):
            with t.orient(roll=j*60):
                t.bar(color, (0, .082, 0), (0, .911, 0), .103, n=8)
                if detail:
                    for side in (-1, 1):
                        t.bar(color, (0, .431, 0), (side*.233, .654, 0), .083, n=6)


def minneapolis(t):
    with t.orient(roll=19):
        t.box(BLUE, (.088, 1.122, 0), (.61, .887, .377), .557, .339, n=6)
        t.ball(BLUE, (-.53, .963, 0), (.266, .417, .261), roll=35, n=18)
        t.box(ICE, (.073, .258, 0), (.573, .201, .364), .132, .111, n=4)
        for n in range(-2, 3):
            t.bar(ICE, (.073+.189*n, .178, .352), (.073+.189*n, .335, .352), .041, n=8)
        flake(t, (.076, 1.238, .384), .428)


def salt_lake_city(t):
    for y, radius in zip((.254, .564, .87, 1.176, 1.46), (.859, .843, .772, .643, .417)):
        t.drum(GOLD, (0, y, 0), radius, .206, .179, n=24, scale=(1, 1, .68))
    t.hoop(GOLD, (0, 1.67, 0), .154, .067)
    t.hoop(CORAL, (0, .589, .553), .253, .069)
    t.drum(NAVY, (0, .589, .564), .213, .045, .037, pitch=90, n=22)


def atlanta(t):
    with t.orient(roll=-12):
        for side in (-1, 1):
            t.ball(CORAL, (.244*side, .777, 0), (.63, .742, .675),
                   roll=-15*side, n=24, rows=16)
        t.ball(CORAL, (0, .176, 0), (.331, .237, .374), n=16)
        t.bar(TEAL, (0, 1.277, 0), (-.074, 1.694, 0), .071)
        with t.move("sprig", (0, 1.519, .016)):
            leaf(t, (-.063, 1.489, .015), (.833, 1.794, .036), .218, bend=.223)
            leaf(t, (-.041, 1.553, 0), (-.473, 1.911, .035), .139)


def fargo(t):
    with t.orient(yaw=-14):
        t.ball(BLUE, (0, .968, 0), (.779, .77, .673), n=22, rows=14)
        t.box(WHITE, (0, 1.215, .546), (.685, .268, .206), .204, .14, n=5, finish="powder")
        for s in (-1, 1):
            with t.move('flap'+str(int(s > 0)), (.596*s, 1.102, 0)):
                t.box(BLUE, (.669*s, .689, .029), (.218, .549, .454), .197, .171,
                      roll=13*s, n=4)
                t.box(WHITE, (.654*s, .627, .303), (.167, .452, .184), .145, .129,
                      roll=13*s, n=4, finish="powder")
        with t.move("pom", (0, 1.694, 0)):
            t.ball(CORAL, (0, 1.833, 0), .209, n=16, finish="powder")


def las_vegas(t):
    with t.orient(yaw=-10):
        t.box(CORAL, (-.128, .902, 0), (.754, .822, .465), .186, .151, n=5)
        t.box(GOLD, (-.128, 1.019, .367), (.716, .448, .159), .133, .093)
        t.box(GOLD, (-.128, .32, .437), (.661, .102, .22), .078, .067)
        for i in range(3):
            x = -.562+i*.434
            t.box(WHITE, (x, 1.019, .507), (.191, .327, .052), .077, .04)
            t.ball(CORAL, (x, 1.025, .554), (.119, .119, .062), n=12)
        t.drum(GOLD, (.689, .656, 0), .221, .155, .078, roll=-90)
        with t.move("lever", (.801, .648, 0)):
            t.bar(GOLD, (.822, .683, 0), (.911, 1.547, 0), .068)
            t.ball(CORAL, (.908, 1.546, 0), .183, n=16)


def pittsburgh(t):
    with t.orient(yaw=-40, roll=7):
        t.spin(GOLD, (0, .156, 0), [(0, 0), (.788, 0), (.851, .023), (.867, .17),
               (.843, .428), (.757, .713), (.591, .951), (.39, 1.101), (.21, 1.168),
               (0, 1.189)], scale=(1, 1, 1.054), n=26)
        # Protecting peak and a band of reflective paint. Raised ribs
        # follow the crown from the nape toward the brim.
        t.drum(GOLD, (0, .184, .175), .983, .091, .079, scale=(1, 1, 1.192), pitch=3, n=26)
        t.drum(CORAL, (0, .391, 0), .881, .081, .043, scale=(1, 1, 1.057), n=26)
        for i in (-1, 0, 1):
            a = np.linspace(-1.22, 1.21, 17)
            arc = [(.382*i, .374+(.962-.105*abs(i))*np.cos(x),
                    (.88-.091*abs(i))*np.sin(x)) for x in a]
            t.pipe(GOLD, arc, .133 if i == 0 else .08, follow=(1, 0, 0), n=12)


def san_francisco(t):
    with t.orient(yaw=-25):
        t.box(CORAL, (0, .794, 0), (.718, .666, .559), .137, .108, n=4)
        t.box(GOLD, (0, 1.481, 0), (.804, .118, .652), .089, .068, n=4)
        t.box(CORAL, (0, 1.621, 0), (.495, .112, .368), .104, .085)
        t.box(GOLD, (0, .204, 0), (.779, .091, .631), .064, .06)
        for i in (-1, 1):
            for j in (-1, 1):
                t.box(ICE, (.276*i, 1.01, .56*j), (.222, .246, .051), .084, .042)
                t.box(ICE, (.711*i, 1.011, .218*j), (.176, .247, .053), .07, .044, yaw=90)
                t.drum(CORAL, (.484*i, .119, .373*j), .121, .069, .034, pitch=90, n=12)
            t.drum(GOLD, (0, .516, .571*i), .153, .067, pitch=90, n=16)
            t.ball(ICE, (0, .515, .61*i), (.102, .102, .056), n=12)
        with t.move("bell", (0, 1.684, 0)):
            t.ball(GOLD, (0, 1.75, 0), .143, n=14)


def detroit(t):
    # A generous hood, two white side windows and proper whitewall wheels.
    with t.orient(yaw=15, roll=6):
        t.box(BLUE, (0, .415, 0), (.994, .284, .419), .176, .146, n=5)
        t.cut(BLUE, (0, 0, 0), [(-.675, .591), (-.367, 1.184), (.314, 1.184),
                                    (.77, .591)], .38, .091, .22, smooth=5)
        for s in (-1, 1):
            t.cut(WHITE, (0, 0, .382*s), [(-.525, .697), (-.331, 1.066), (-.066, 1.066),
                                            (-.066, .697)], .036, .028, .079)
            t.cut(WHITE, (0, 0, .382*s), [(.019, .697), (.019, 1.066), (.285, 1.066),
                                            (.571, .697)], .036, .028, .078)
            t.box(WHITE, (.946*s, .282, 0), (.095, .084, .398), .072, .062)
            t.ball(WHITE, (-.969, .51, .227*s), (.06, .107, .11), n=14)
            for i in (-1, 1):
                x, z = .603*i, .401*s
                with t.move('hub'+str(int(i > 0)*2+int(s > 0)), (x, .231, z)):
                    t.drum(NAVY, (x, .231, z), .239, .122, .05, pitch=90, n=18)
                    t.drum(WHITE, (x, .231, .511*s), .134, .032, pitch=90, n=16)
                    t.ball(BLUE, (x, .231, .538*s), (.067, .067, .028), n=12)
        t.box(WHITE, (-.476, .881, 0), (.046, .203, .279), .041, .039, roll=-27)


def nashville(t):
    with t.orient(roll=-12, yaw=-15):
        t.drum(BLUE, (0, .25, 0), .129, .241, .049)
        t.drum(GOLD, (0, .354, 0), .187, .099, .044)
        p = bezier([(-.634, .796, 0), (-.634, .388, 0), (0, .388, 0)])
        t.pipe(BLUE, [(-.634, 1.282, 0), *p, *(p[-2::-1]*[-1, 1, 1]), (.634, 1.282, 0)], .09)
        for side in (-1, 1):
            t.drum(GOLD, (side*.579, 1.183, 0), .166, .181, .062, roll=-90)
        with t.move("mic", (0, 1.183, 0)):
            t.box(GOLD, (0, 1.32, 0), (.487, .676, .341), .358, .282, n=6)
            for i, w in enumerate([.244, .33, .352, .329, .248]):
                for sign in (-1, 1):
                    t.box(NAVY, (0, 1.315+(i-2)*.172, .321*sign),
                          (w, .045, .033), .044, .028, n=3)
            t.box(GOLD, (0, 1.307, 0), (.046, .492, .361), .042, .04)


def boise(t):
    with t.orient(roll=19, pitch=13):
        for s in (-1, 1):
            t.ball(GOLD, (0, .613, s*.173), (.967, .556, .422), n=24, rows=16)
            t.ball(WHITE, (0, 1.063, -.061+s*.151), (.798, .239, .221), n=18)
        t.box(GOLD, (-.081, 1.273, .061), (.298, .105, .217), .093, .071, yaw=-22)
        for x, y, ang in [(-.552, 1.209, 24), (.446, 1.234, -13), (.532, 1.183, 42)]:
            t.bar(TEAL, (x, y-.13, .216), (x+ang*.003, y+.086, .29), .059)
        for x, y, z in [(-.604, .504, .494), (-.329, .736, .559), (.443, .423, .529),
                        (.712, .681, .45), (.082, .363, .544)]:
            t.ball(GOLD, (x, y, z), (.064, .044, .026), n=10, finish="recess")


def albuquerque(t):
    # Contiguous, gently lobed gores. The basket swings on its own pivot.
    profile = [(0, .397), (.174, .397), (.238, .49), (.362, .624), (.528, .819),
               (.66, 1.018), (.723, 1.226), (.73, 1.408), (.684, 1.593), (.587, 1.761),
               (.431, 1.893), (.237, 1.974), (0, 2.001)]
    t.spin(CORAL, (0, 0, 0), profile, n=36)
    for j in range(4):
        with t.orient(yaw=j*90):
            # Skin follows the turned envelope. Recess the edges so that
            # each stripe meets the body with no coplanar face.
            a = np.linspace(-.455, .455, 10)
            r, y = np.asarray(profile).T
            width = r[:, None]*(.964+.1*np.sin(np.linspace(0, np.pi, len(a))))
            xyz = np.stack([width*np.sin(a), np.broadcast_to(y[:, None], width.shape),
                            width*np.cos(a)], -1)
            u, v, triangles = lattice(len(a)-1, len(y)-1)
            norms = unit(np.cross(np.gradient(xyz, axis=1), np.gradient(xyz, axis=0)))
            norms[0], norms[-1] = (0, -1, 0), (0, 1, 0)
            t.patch(xyz, triangles, t.part, t.material(GOLD, 'polish'),
                    np.stack([u, 1-v], -1), norms)
    t.drum(TEAL, (0, .434, 0), .26, .073, .046)
    with t.move("basket", (0, .423, 0)):
        for s in (-1, 1):
            t.bar(TEAL, (s*.193, .436, 0), (s*.143, .211, 0), .041)
        t.box(GOLD, (0, .117, 0), (.222, .128, .201), .055, .054)
        t.box(TEAL, (0, .232, 0), (.243, .049, .214), .048, .037)


def new_york(t):
    with t.orient(roll=13, yaw=-9):
        t.spin(TEAL, (0, 0, 0), [(0, 0), (.127, 0), (.161, .032), (.173, .15), (.15, .212),
                (.178, .548), (.249, .688), (.424, .769), (.473, .853), (.454, .899), (0, .91)],
               n=24)
        t.drum(GOLD, (0, .268, 0), .189, .059, .034)
        t.drum(TEAL, (0, .973, 0), .368, .176, .069, n=22)
        for i in range(8):
            with t.orient(yaw=45*i):
                t.box(GOLD, (0, .991, .342), (.077, .113, .044), .066, .032)
        t.drum(TEAL, (0, 1.13, 0), .474, .067, .049, n=24)
        with t.move("flame", (0, 1.142, 0)):
            # The upper tongue bends back over a shallower, cooler flame.
            p = bezier([(0, 1.291, 0), (-.285, 1.667, .008), (.161, 1.679, 0), (.241, 2.069, 0)], 16)
            t.pipe(GOLD, p, .037+.273*(1-np.linspace(0, 1, len(p))**1.48), n=20, flatten=.79)
            p = bezier([(.051, 1.335, .139), (.311, 1.433, .053), (.317, 1.706, .008)])
            t.pipe(GOLD, p, np.linspace(.201, .039, len(p)), n=14)
            p = bezier([(.012, 1.301, .192), (-.089, 1.48, .23), (.038, 1.688, .152)])
            t.pipe(CORAL, p, np.linspace(.161, .016, len(p)), n=14)


def raleigh(t):
    with t.orient(roll=-18):
        t.spin(GOLD, (0, 0, 0), [(0, 0), (.075, .026), (.134, .1), (.317, .171),
               (.486, .311), (.591, .501), (.646, .732), (.642, 1.006), (.516, 1.159),
               (0, 1.16)], n=28)
        t.spin(CORAL, (0, 0, 0), [(0, .918), (.609, .918), (.724, .936), (.785, .988),
               (.81, 1.087), (.782, 1.237), (.69, 1.375), (.532, 1.487), (.334, 1.572),
               (.17, 1.609), (0, 1.613)], n=28)
        t.hoop(CORAL, (0, 1.039, 0), .746, .098, pitch=0, n=26)
        for j in range(14):
            with t.orient(yaw=360*j/14):
                t.ball(CORAL, (0, 1.271, .698), (.132, .181, .119), pitch=-33, n=14)
        t.pipe(TEAL, bezier([(0, 1.517, 0), (-.093, 1.773, 0), (.086, 1.93, 0)]), .087)
        with t.move("sprig", (0, 1.777, 0)):
            leaf(t, (-.01, 1.738, 0), (-.643, 1.964, .038), .169, bend=.189)


def houston(t):
    with t.orient(roll=-28, yaw=-12):
        for side in (-1, 1):
            wing = np.array([(.11, .293), (.829, .22), (.823, .539), (.389, .971),
                             (.212, 1.457), (.102, 1.284)])*[side, 1]
            t.cut(NAVY, (0, 0, -.1), wing, .09, .045, .076)
            t.cut(WHITE, (0, 0, -.042), wing*[.918, .924]+[0, .029], .079, .042, .071)
            t.drum(WHITE, (.289*side, .456, -.009), .121, .201, .083)
            t.drum(NAVY, (.269*side, .242, 0), .127, .09, .045)
        t.spin(WHITE, (0, 0, 0), [(0, .208), (.18, .218), (.239, .331), (.243, 1.336),
               (.217, 1.503), (.166, 1.676), (.082, 1.774), (0, 1.794)], n=20)
        t.box(NAVY, (0, 1.399, .202), (.19, .099, .048), .082, .041, pitch=-11)
        t.cut(WHITE, (0, 0, -.346), [(-.071, .181), (.071, .181), (.068, .718),
                                    (0, 1.018), (-.069, .718)], .219, .038, .061)
        t.drum(NAVY, (0, .231, 0), .157, .1, .048)
        with t.move("jet", (0, .195, 0)):
            for i in (-1, 0, 1):
                t.spin(CORAL, (.261*i, .199, 0), [(0, -.466 if not i else -.345),
                       (.056, -.305 if not i else -.247), (.102, -.162), (.086, -.027), (0, 0)], n=14)


def billings(t):
    # Bend the whole brim, including the edge and underside. Transform
    # normals with the inverse transpose of the same warp.
    with t.orient(yaw=-14, roll=8):
        v = t.drum(GOLD, (0, .308, 0), 1.029, .103, .076, n=40, scale=(1, 1, .796))
        x, _, z = v["POSITION"].T
        v["POSITION"][:, 1] += .471*x**4-.121*z**2
        n = v["NORMAL"]
        n[:, 0] -= 1.884*x**3*n[:, 1]
        n[:, 2] += .242*z*n[:, 1]
        v["NORMAL"] = unit(n)
        crown = t.spin(GOLD, (0, 0, 0), [(0, .254), (.61, .254), (.627, .428), (.512, 1.104),
               (.475, 1.198), (.382, 1.239), (.319, 1.222), (.246, 1.128), (0, 1.108)],
               n=32, scale=(1, 1, .901))
        top = crown["POSITION"][:, 1] > 1
        x = crown["POSITION"][top, 0]
        crown["POSITION"][top, 1] += 1.06*x**2-.112
        crown["NORMAL"][top, 0] -= 2.12*x*crown["NORMAL"][top, 1]
        crown["NORMAL"] = unit(crown["NORMAL"])
        t.spin(TEAL, (0, 0, 0), [(0, .375), (.605, .375), (.646, .412), (.658, .47),
               (.627, .618), (.589, .652), (0, .652)], n=28, scale=(1, 1, .901))
        t.drum(GOLD, (0, .521, .588), .144, .044, pitch=90, n=14)
        t.ball(CORAL, (0, .521, .637), (.098, .096, .043), n=12)
