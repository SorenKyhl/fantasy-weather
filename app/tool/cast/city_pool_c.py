"""Free cities 33–48. Hand-authored sculpted objects for Metal."""
import numpy as np

from city_toy import BLUE, CORAL, GOLD, ICE, NAVY, TEAL, WHITE, bezier
from city_league import leaf
from mesh import unit
from surface import lattice

OBJECTS = {
    "Indianapolis": "Checkered flag",
    "Columbus": "Buckeye in its husk",
    "Washington": "Capitol dome",
    "Caribou": "Caribou",
    "Charlotte": "Jeweled crown",
    "Memphis": "Blues record",
    "Jacksonville": "Big cat paw",
    "Mobile": "Carnival mask",
    "Austin": "Bat",
    "Oklahoma City": "Tornado",
    "Tucson": "Desert sun",
    "Sacramento": "Tower Bridge",
    "Anchorage": "Bush plane",
    "Fairbanks": "Snow crystal",
    "Juneau": "Humpback whale",
    "Honolulu": "Hibiscus",
}


def indianapolis(t):
    with t.orient(roll=15, yaw=-13):
        t.bar(GOLD, (0, .012, 0), (0, 1.974, 0), .092)
        t.ball(GOLD, (0, 1.991, 0), .133, n=14)
        with t.move("flag", (0, 1.299, 0)):
            # Keep the checks raised above one continuous white backing.
            # All sides bend along the same wave, including the reverse.
            start = len(t.verts)
            t.box(WHITE, (.79, 1.282, 0), (.787, .609, .052), .061, .038)
            for i in range(4):
                for j in range(3):
                    shade = NAVY if (i+j) % 2 == 0 else WHITE
                    t.box(shade, (.227+i*.379, .901+j*.381, 0), (.19, .191, .137),
                          .029, .023)
            for v in t.verts[start:]:
                a = 3.963*v["POSITION"][:, 0]
                curve = np.sin(a)
                v["POSITION"][:, 1] += .102*curve
                v["POSITION"][:, 2] += .069*curve
                n = v["NORMAL"]
                n[:, 0] -= 3.963*np.cos(a)*(.102*n[:, 1]+.069*n[:, 2])
                v["NORMAL"] = unit(n)


def columbus(t):
    with t.orient(roll=-11, yaw=8):
        t.ball(CORAL, (0, .945, 0), (.773, .767, .773), n=24, rows=16)
        t.ball(GOLD, (.011, 1.203, .665), (.414, .324, .128), pitch=-17, n=22)
        # One split cup, tapering over both sides of the seed.
        t.spin(TEAL, (0, 0, 0), [(0, .034), (.295, .091), (.617, .266), (.802, .527),
               (.881, .862), (.867, .939), (.79, .967), (.711, .786), (0, .314)], n=24)
        for j in range(8):
            with t.orient(yaw=45*j):
                t.spin(TEAL, (0, .577, .771), [(0, -.104), (.139, -.071), (.117, .108),
                       (.041, .237), (0, .258)], n=12, pitch=106)
        with t.move("sprig", (0, 1.29, -.338)):
            for tip in [(-.884, 1.88, -.336), (-.443, 2.163, -.228), (.239, 2.122, -.285)]:
                leaf(t, (0, 1.276, -.313), tip, .208, bend=.171)


def washington(t):
    t.drum(WHITE, (0, .161, 0), .976, .119, .086, n=32, scale=(1, 1, .686))
    t.drum(BLUE, (0, .488, 0), .754, .292, .077, n=24, scale=(1, 1, .677))
    for i in range(14):
        a = np.pi*i/7
        t.drum(WHITE, (.755*np.sin(a), .503, .493*np.cos(a)),
               .087, .317, .039, n=12)
    t.drum(WHITE, (0, .795, 0), .884, .11, .079, n=28, scale=(1, 1, .708))
    t.spin(WHITE, (0, 0, 0), [(0, .811), (.76, .811), (.739, .957), (.649, 1.163),
           (.471, 1.368), (.323, 1.467), (.168, 1.534), (0, 1.552)], n=28, scale=(1, 1, .722))
    for i in range(10):
        with t.orient(scale=(1, 1, .722)):
            with t.orient(yaw=36*i):
                t.pipe(WHITE, bezier([(0, .856, .739), (0, 1.433, .629),
                          (0, 1.558, .099)], 10), .049, n=8, follow=(1, 0, 0))
    t.drum(WHITE, (0, 1.563, 0), .191, .129, .047)
    t.drum(GOLD, (0, 1.689, 0), .206, .053, .04)
    t.spin(GOLD, (0, 1.719, 0), [(0, 0), (.129, 0), (.089, .112), (.074, .225), (0, .262)], n=16)
    t.ball(GOLD, (0, 1.951, 0), .082, n=12)


def caribou(t):
    t.ball(GOLD, (0, .788, 0), (.713, .762, .582), n=22, rows=14)
    for s in (-1, 1):
        with t.move("ear"+str(int(s > 0)), (.511*s, 1.031, .026)):
            t.ball(GOLD, (.757*s, 1.183, 0), (.309, .181, .112), roll=24*s)
            t.ball(WHITE, (.761*s, 1.183, .092), (.197, .094, .044), roll=24*s)
        p = bezier([(.263*s, 1.294, 0), (.433*s, 1.729, 0), (.908*s, 1.495, 0),
                    (.921*s, 1.969, 0)])
        t.pipe(WHITE, p, np.linspace(.128, .094, len(p)))
        t.bar(WHITE, (.619*s, 1.578, 0), (.574*s, 2.041, -.037), .092)
        t.bar(WHITE, (.396*s, 1.466, 0), (.234*s, 1.772, 0), .086)
        t.ball(NAVY, (.302*s, .872, .529), (.081, .113, .071), n=14)
        t.ball(WHITE, (.302*s-.021, .917, .585), .025, n=10)
    t.ball(WHITE, (0, .521, .451), (.461, .333, .241), n=18)
    with t.move("nose", (0, .641, .611)):
        t.ball(NAVY, (0, .683, .657), (.233, .166, .131), n=18)


def charlotte(t):
    # Form a single hollow crown. Warp the entire rim rather than letting
    # front and rear points intersect when viewed from the side.
    with t.orient(roll=-9, yaw=1):
        shell = t.spin(GOLD, (0, 0, 0), [(.631, 0), (.723, 0), (.758, .069), (.818, .432),
                       (.914, .944), (.883, 1.003), (.794, 1.013), (.751, .966), (.675, .412),
                       (.601, .091)], loop=True, n=48, scale=(1, 1, .781))
        p = shell["POSITION"].reshape(-1, 49, 3)
        a = np.linspace(-np.pi, np.pi, 49)
        weight = .507+.218*np.cos(a)+.129*np.sin(a)**2
        p[..., 1] = .167+p[..., 1]*(.739+weight*np.cos(2*a)**4)
        # Periodic derivatives across both the seam and the turned lip.
        q = p[:-1, :-1]
        u = np.roll(q, -1, axis=1)-np.roll(q, 1, axis=1)
        v = np.roll(q, -1, axis=0)-np.roll(q, 1, axis=0)
        normals = unit(np.cross(u, v))
        shell["NORMAL"] = np.pad(normals, ((0, 1), (0, 1), (0, 0)), mode="wrap").reshape(-1, 3)
        t.hoop(GOLD, (0, .203, 0), .697, .119, pitch=0, scale=(1, 1, .781))
        for i in range(0, 48, 12):
            t.ball(GOLD, p[5, i], .139, n=16)
        for side in (-1, 1):
            t.ball(CORAL, (.549*side, .657, .474), .112, n=14)
        with t.move("badge", (0, .773, .644)):
            t.box(TEAL, (0, .773, .644), (.219, .219, .108), .071, .058, roll=45)


def memphis(t):
    with t.orient(yaw=19, pitch=9):
        t.drum(BLUE, (0, 1, 0), 1, .151, .067, pitch=90, n=40)
        for side in (-1, 1):
            t.drum(NAVY, (0, 1, side*.139), .892, .043, .032, pitch=90, n=36)
            for r in [.548, .69, .827]:
                t.hoop(NAVY, (0, 1, side*.178), r, .022, n=32)
            t.drum(GOLD, (0, 1, side*.179), .423, .049, .039, pitch=90, n=26)
            t.drum(NAVY, (0, 1, side*.221), .096, .021, pitch=90)
        with t.move("disc", (0, 1, 0)):
            for i in range(2):
                with t.orient(center=(0, 1, 0), roll=44+i*180):
                    t.bar(BLUE, (0, 1.532, .194), (0, 1.821, .194), .057)
                    t.bar(BLUE, (.166, 1.561, .195), (.166, 1.781, .195), .033)


def jacksonville(t):
    with t.orient(roll=16):
        t.ball(GOLD, (0, .746, 0), (.836, .689, .308), n=24)
        for side in (-1, 1):
            for j in range(2):
                x, y, angle = (.314*side, 1.503, -14*side) if j else (.797*side, 1.124, -33*side)
                t.ball(GOLD, (x, y, 0), (.308, .437, .271), roll=angle, n=18)
                t.ball(TEAL, (x, y+.048, .216), (.193, .242, .119), roll=angle, n=16)
        with t.move("pad", (0, .577, .283)):
            t.cut(TEAL, (0, 0, .301), [(-.617, .282), (-.613, .579), (-.346, .746),
                  (-.161, 1.048), (.161, 1.048), (.346, .746), (.613, .579), (.617, .282),
                  (0, .364)], .119, .071, .228, smooth=5)


def mobile(t):
    # Open eyelets. The rim is a gold return lip around each one.
    with t.orient(roll=-10):
        for s in (-1, 1):
            t.hoop(BLUE, (.481*s, .566, .029), .363, .213, roll=19*s,
                   scale=(1, 1, .723), n=26)
            t.hoop(GOLD, (.481*s, .566, .197), .267, .069, roll=19*s,
                   scale=(1, 1, .728), n=24)
            t.cut(BLUE, (0, 0, 0), np.array([(.741, .367), (1.139, 1.332),
                  (.43, .967)])*[s, 1], .149, .057, .079)
        t.box(GOLD, (0, .656, .175), (.137, .137, .095), .062, .043, roll=45)
        with t.move("plume", (.478, .973, 0)):
            for i, (x, y, color) in enumerate([(.118, 1.733, GOLD), (.866, 1.956, TEAL),
                                              (1.182, 1.526, GOLD)]):
                leaf(t, (.544, .904, -.087), (x, y, .026), .194 if i == 1 else .141,
                     color=color, bend=.149)


def austin(t):
    profile = [(.092, .706), (.108, 1.256), (.491, 1.616), (1.078, 1.516), (.978, 1.319),
               (.964, .869), (.712, 1.073), (.626, .657), (.423, .859), (.327, .531)]
    t.ball(BLUE, (0, .757, 0), (.331, .464, .252), n=18)
    t.ball(BLUE, (0, 1.097, .063), (.421, .351, .326), n=20)
    for s in (-1, 1):
        with t.move("wing"+str(int(s > 0)), (.176*s, 1.013, 0)):
            t.cut(BLUE, (0, 0, -.106), np.array(profile)*[s, 1], .107, .035, .087, smooth=4)
            t.pipe(BLUE, bezier([(.177*s, 1.222, -.026), (.506*s, 1.751, 0),
                                 (.991*s, 1.489, -.042)]), .08)
        t.cut(BLUE, (0, 0, .107), np.array([(.085, 1.286), (.368, 1.709),
              (.391, 1.193)])*[s, 1], .102, .047, .065)
        t.ball(WHITE, (s*.167, 1.097, .339), (.094, .107, .048), n=14)
        t.ball(NAVY, (s*.165, 1.093, .383), .062, n=12)
        t.ball(WHITE, (s*.172-.018, 1.119, .43), .019, n=8)
        t.cut(WHITE, (0, 0, .312), np.array([(.039, .943), (.084, .798), (.144, .949)])*[s, 1],
              .039, .012, .021)


def oklahoma_city(t):
    t.headroom = .089  # High lip of the tilted spiral passes the camera.
    with t.orient(roll=-12, pitch=12):
        # The last quarter-turn disappears into the hollow at the top.
        a = np.linspace(0, 9.5*np.pi, 153)
        h = a/a[-1]
        taper = np.clip((h-.92)/.08, 0, 1)
        taper = taper*taper*(3-2*taper)
        r = .049+.744*h**1.39-.439*taper
        width = .098+.179*h-.126*taper
        x = r*np.cos(a)+.286*(1-h)**2
        y = .097+1.878*h**1.36-.335*taper
        z = r*np.sin(a)
        with t.move("funnel", (0, 1.53, 0)):
            t.pipe(ICE, np.stack([x, y, z], axis=1), width, n=16,
                   flatten=1.042, follow=(0, 1, 0))
        t.ball(BLUE, (0, 1.645, 0), (.608, .156, .585), n=26)


def tucson(t):
    t.ball(GOLD, (0, 1, 0), (.626, .626, .408), n=32, rows=18)
    with t.move("rays", (0, 1, 0)):
        for i in range(9):
            with t.orient(center=(0, 1, 0), roll=i*40):
                t.cut(CORAL, (0, 0, -.022), [(-.221, 1.531), (.221, 1.531), (0, 2.153)],
                      .101, .039, .091, smooth=4)


def sacramento(t):
    # Paired lift towers. Small negative spaces keep the deck legible.
    with t.orient(yaw=17, roll=-5):
        for sign in (-1, 1):
            x = .598*sign
            for z in (-1, 1):
                for s in (-1, 1):
                    t.box(GOLD, (x+s*.158, .972, z*.166), (.077, .831, .083), .051, .042)
                t.box(GOLD, (x, 1.586, .174*z), (.221, .156, .081), .062, .057)
            t.box(ICE, (x, .158, 0), (.276, .163, .289), .083, .073)
            t.box(GOLD, (x, 1.846, 0), (.247, .123, .244), .074, .061)
        t.box(GOLD, (0, 1.473, 0), (.583, .069, .159), .056, .037)
        for side in (-1, 1):
            t.box(GOLD, (.864*side, .568, 0), (.236, .118, .293), .067, .061)
        with t.move("lift", (0, .516, 0)):
            t.box(GOLD, (0, .568, 0), (.573, .118, .186), .087, .063)
            for i in range(4):
                t.bar(GOLD, (-.411+i*.206, .671 if i%2 else .843, .148),
                      (-.205+i*.206, .843 if i%2 else .671, .148), .047)


def anchorage(t):
    # High wing, two blades and fixed gear. The nose leads the turn.
    with t.orient(roll=-19, yaw=-22, pitch=15):
        t.spin(GOLD, (0, 0, 0), [(0, .041), (.117, .061), (.184, .614),
               (.284, .956), (.291, 1.433), (.212, 1.748), (0, 1.766)], n=18)
        t.ball(BLUE, (0, 1.412, .192), (.227, .236, .117), pitch=-23, n=18)
        t.box(GOLD, (0, 1.149, .262), (1.061, .202, .118), .154, .094, n=4)
        t.box(GOLD, (0, .211, .087), (.518, .136, .081), .111, .062)
        t.box(BLUE, (0, .198, .148), (.058, .211, .147), .051, .041)
        for s in (-1, 1):
            t.box(WHITE, (.766*s, 1.149, .264), (.09, .211, .127), .053, .041)
            t.bar(BLUE, (.438*s, 1.115, .184), (.096*s, .992, -.092), .044)
            t.bar(BLUE, (.163*s, 1.317, 0), (.311*s, 1.331, -.271), .039)
            t.drum(BLUE, (.316*s, 1.341, -.239), .144, .071, .043, roll=-90)
        with t.move("propeller", (0, 1.769, 0)):
            t.bar(WHITE, (-.479, 1.783, -.105), (.479, 1.783, .105), .081)
            t.ball(BLUE, (0, 1.797, 0), .148, n=12)


def fairbanks(t):
    with t.move("crystal", (0, 0, 0)):
        for i in range(6):
            with t.orient(roll=i*60):
                t.spin(ICE, (0, 0, 0), [(0, .114), (.111, .114), (.111, .844), (0, .844)], n=12)
                for s in (-1, 1):
                    t.bar(ICE, (0, .437, 0), (.269*s, .714, 0), .079)
                t.spin(WHITE, (0, 0, 0), [(0, .844), (.111, .844), (.137, .902),
                        (.134, .966), (.101, 1.023), (.056, 1.052), (0, 1.063)], n=12)
        t.drum(BLUE, (0, 0, 0), .339, .159, .061, n=6, pitch=90)
        t.drum(WHITE, (0, 0, .159), .191, .048, .043, n=6, pitch=90)


def juneau(t):
    with t.orient(roll=-13, yaw=11):
        # Shared latitude and analytic normals keep the belly line smooth.
        with t.orient(shift=(-.278, .868, 0), scale=(.741, .657, .581)):
            for lo, hi, shade in [(-np.pi/2, -.264, WHITE), (-.264, np.pi/2, BLUE)]:
                u, v, tri = lattice(28, 10)
                a, b = u*2*np.pi, lo+(hi-lo)*v
                p = np.stack([np.sin(a)*np.cos(b), np.sin(b), np.cos(a)*np.cos(b)], axis=-1)
                t.patch(p, tri, t.part, t.material(shade, 'polish'), np.stack([u, v], -1), p)
        spine = bezier([(-.168, .862, 0), (.403, .617, 0), (.823, .754, 0), (.83, 1.368, 0)], 14)
        t.pipe(BLUE, spine, np.linspace(.418, .113, len(spine)), n=16)
        with t.move("fluke", (.816, 1.193, 0)):
            for sign in (-1, 1):
                t.ball(BLUE, (.843+.191*sign, 1.42, 0), (.278, .119, .102), roll=sign*31)
        for s in (-1, 1):
            t.ball(NAVY, (-.63, .943, .481*s), .094, n=14)
            t.ball(WHITE, (-.671, .964, .548*s), .027, n=10)
            with t.move("flipper"+str(int(s > 0)), (-.018, .729, .433*s)):
                t.ball(BLUE, (.116, .596, .512*s), (.306, .154, .127), roll=-36)
        with t.move("spray", (-.339, 1.493, 0)):
            for s in (-1, 1):
                p = bezier([(-.339, 1.472, 0), (-.322, 1.899, 0), (-.329+.292*s, 1.822, 0)])
                t.pipe(WHITE, p, np.linspace(.059, .088, len(p)), n=10)


def honolulu(t):
    with t.orient(yaw=13, roll=-14):
        with t.move("sprig", (0, .967, -.184)):
            leaf(t, (0, .943, -.216), (.932, .132, .005), .356, bend=-.263)
            leaf(t, (0, .943, -.259), (1.196, .994, -.074), .294, bend=-.151)
        for i in range(5):
            with t.orient(center=(0, 1, 0), roll=i*72):
                with t.orient(center=(0, 1.434, 0), yaw=18):
                    t.ball(CORAL, (0, 1.508, 0), (.443, .531, .142), pitch=16, n=22, rows=12)
        t.ball(GOLD, (0, 1, .128), (.257, .243, .114), n=18)
        with t.move("pollen", (0, 1, .197)):
            t.pipe(GOLD, bezier([(0, 1, .176), (.086, 1.321, .501), (.369, 1.474, .526)]),
                   .072, n=12)
            for j in range(3):
                t.ball(GOLD, (.286+j*.081, 1.586-j*.113, .52), .113, n=12)
