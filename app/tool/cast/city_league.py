"""D1 objects for the two sample teams."""
import numpy as np
from city_toy import GOLD, TEAL, ICE, BLUE, CORAL, WHITE, NAVY, star, bezier
from surface import lattice, normal_grid

OBJECTS = {
    "Buffalo": "Bison with a snowy hump",
    "Seattle": "Space Needle",
    "Phoenix": "Flowering saguaro",
    "San Antonio": "Starred cowboy boot",
    "Miami": "Bent palm",
    "Denver": "Three snowcapped peaks",
    "Chicago": "Twin-antenna tower",
    "New Orleans": "Brass trumpet",
    "Portland": "Rose",
    "Orlando": "Orange",
    "Cleveland": "Electric guitar",
    "Reno": "Die",
    "Kansas City": "Fountain",
    "Sioux Falls": "Split waterfall",
    "Bangor": "Lumberjack axe",
    "Los Angeles": "Movie camera",
}


def chicago(t):
    # The bottom is wider and the rods thicker than the study silhouette.
    with t.orient(yaw=-9):
        block = t.box(CORAL, (0, .816, 0), (.57, .816, .319), .115, .102, n=5)
        taper = 1.104 - block["POSITION"][:, 1]*.191
        block["NORMAL"][:, 1] += .191 * block["NORMAL"][:, 0] * block["POSITION"][:, 0]
        n = block["NORMAL"]
        block["NORMAL"] = n/np.linalg.norm(n, axis=1)[:, None]
        block["POSITION"][:, 0] *= taper
        t.box(CORAL, (0, 1.636, 0), (.33, .1, .26), .085, .064)
        for side in (-1, 1):
            for y in np.linspace(.19, 1.431, 6):
                t.box(GOLD, (0, y, .314*side), (.225, .075, .043), .061, .035)
            with t.move("tip"+str(int(side > 0)), (.157*side, 1.7, 0)):
                t.bar(WHITE, (.157*side, 1.7, 0), (.157*side, 1.966, 0), .063, n=12)


def seattle(t):
    # Broad deck and potato-shaped blue shoes leave two pockets of clear sky.
    for x, z in [(-.494, -.19), (0, .292), (.494, -.19)]:
        t.bar(WHITE, (x, .135, z), (x*.305, .85, z*.305), .084, n=12)
        t.ball(BLUE, (x, .118, z), (.163, .147, .162), flat=True, n=16)
    t.spin(WHITE, (0, 0, 0), [(0, .534), (.233, .534), (.291, .55), (.307, .592),
            (.176, 1.267), (.151, 1.311), (0, 1.311)], n=24)
    for i in range(3):
        t.box(ICE, (0, .704+i*.193, .282-i*.038), (.086-i*.009, .060, .028),
              .041, .022, pitch=11)
    with t.move("lookout", (0, 1.28, 0)):
        t.spin(BLUE, (0, 0, 0), [(0, 1.21), (.48, 1.21), (.583, 1.259),
                (.604, 1.294), (.60, 1.34), (.54, 1.351), (.606, 1.525),
                (.653, 1.528), (.676, 1.54), (.688, 1.564), (.68, 1.61), (.64, 1.652),
                (.565, 1.684), (.38, 1.728), (.31, 1.739), (.244, 1.805),
                (.17, 1.854), (.091, 1.876), (0, 1.885)], n=36)
        for yaw in range(0, 360, 36):
            with t.orient(yaw=yaw):
                t.box(ICE, (0, 1.438, .536), (.145, .079, .053), .04, .027, pitch=-19)
        t.bar(WHITE, (0, 1.816, 0), (0, 1.983, 0), .048)
        t.ball(BLUE, (0, 2, 0), .069, n=12)


def new_orleans(t):
    # The bell has a return lip and an actual cavity. Its throat points
    # towards the eye instead of ending as a flat yellow disc.
    with t.orient(roll=28, yaw=-18):
        bell = t.spin(GOLD, (.426, .303, 0), [(0, -.368), (.092, -.368), (.108, -.263),
                (.133, -.05), (.19, .17), (.31, .363), (.429, .466), (.462, .478),
                (.487, .515), (.485, .57), (.451, .6), (.392, .594), (.352, .537),
                (.299, .457), (.21, .356), (.14, .206), (.089, .05), (0, .025)],
               roll=-90, n=32)
        bell['_SURFACE'].reshape(-1, 33, 4)[-6:, :, 3] = np.array([211, 165, 139, 113, 93, 81])[:, None]
        # One continuous return pipe and three individually sprung keys.
        right = np.linspace(-np.pi/2, np.pi/2, 10)
        x = .251 + np.cos(right)*.227
        y = np.sin(right)*.227-.066
        tube = np.stack([np.r_[x, -x-.25], np.r_[y, -y-.132], np.full(20, .114)], -1)
        t.pipe(GOLD, tube, .103, closed=True, n=14)
        t.bar(GOLD, (-1.015, .01, .098), (-.648, .01, .098), .084)
        t.drum(ICE, (-1.028, .01, .098), .134, .093, .045, roll=90)
        for j in range(3):
            x = -.42+.301*j
            t.drum(GOLD, (x, -.019, 0), .11, .451)
            t.drum(ICE, (x, -.461, 0), .121, .053, .032, n=12)
            with t.move("key"+str(j), (x, .37, 0)):
                t.drum(GOLD, (x, .472, 0), .058, .105, n=10)
                t.drum(ICE, (x, .575, 0), .119, .067, .052, n=14)


def phoenix(t):
    # Shallow longitudinal flutes, modelled through the domed crown.
    stem = t.spin(TEAL, (0, 0, 0), [(0, 0), (.222, 0), (.311, .013), (.343, .067),
        (.357, .44), (.361, 1.253), (.354, 1.50), (.332, 1.621), (.288, 1.716),
        (.204, 1.788), (.121, 1.827), (0, 1.843)], n=48)
    p = stem['POSITION'].reshape(-1, 49, 3)
    p[:, :, ::2] *= (1-.10*np.sin(np.linspace(0, 8*np.pi, 49))**6)[None, :, None]
    n = normal_grid(p)
    n[0], n[-1] = (0, -1, 0), (0, 1, 0)
    stem['NORMAL'] = n.reshape(-1, 3)
    for sign in (-1, 1):
        a = np.linspace(-np.pi/2, 0, 8)
        y = .97-.115*sign
        path = [(.275*sign, y-.23, 0), *[((.37+.255*np.cos(v))*sign, y+.23*np.sin(v), 0) for v in a],
                (.625*sign, y+.21, 0)]
        t.pipe(TEAL, path, .188, n=20)
    with t.move("bloom", (.18, 1.766, .21)):
        for angle in np.arange(5)*72:
            with t.orient((.18, 1.787, .217), roll=angle):
                t.ball(CORAL, (.18, 1.918, .219), (.1, .127, .087), n=12)
        t.ball(GOLD, (.18, 1.787, .281), .089, n=12)


def buffalo(t):
    with t.orient(yaw=19, scale=(.94, 1.06, 1)):
        # A short front-heavy stance, a low forehead and a separate muzzle.
        t.ball(ICE, (.083, .686, 0), (.824, .454, .418), n=24)
        t.ball(ICE, (-.18, .883, 0), (.597, .525, .474), n=22)
        t.ball(ICE, (.544, .711, 0), (.395, .428, .372), n=18)
        for side in (-1, 1):
            for x in (-.362, .57):
                px = x+side*.05
                t.ball(ICE, (px, .521, .252*side), (.223, .327, .192), n=14)
                t.spin(ICE, (px, 0, .263*side), [(0, .007), (.124, .007), (.151, .024),
                       (.157, .066), (.152, .123), (.141, .14), (.14, .177), (.167, .357),
                       (.124, .441), (0, .45)], n=14)
        # Cap follows the slope of the back. Scallops are icing on a solid,
        # not alpha planes. Snow shares the same local-space sparkle as the gauge.
        powder = [(0, 1.177, .763, .237), (-.23, 1.313, .407, .249),
                  (.504, 1.088, .35, .162), (-.514, 1.164, .268, .22)]
        for x, y, w, h in powder:
            t.ball(WHITE, (x, y, 0), (w, h, .381 if w > .39 else .273),
                   roll=-12, n=18, finish="powder")
        for k, (x, y) in enumerate([(-.49, 1.2), (-.25, 1.216), (.06, 1.157),
                                     (.26, 1.122), (.478, 1.066), (.665, 1.055)]):
            for side in (-1, 1):
                t.ball(WHITE, (x, y, side*(.29-.09*x)), (.154, .103+.022*(k%2), .103),
                       n=12, finish='powder')
        with t.move('tail', (.813, .913, 0)):
            t.pipe(ICE, [(.806, .928, 0), (.96, .896, 0), (1.017, .808, 0)], [.074, .063, .075])
        with t.move('nod', (-.602, .94, 0)):
            t.ball(ICE, (-.708, .805, 0), (.365, .377, .369), roll=-15, n=22)
            t.ball(ICE, (-.942, .71, 0), (.206, .156, .24), n=18)
            t.ball(ICE, (-.711, .59, 0), (.148, .187, .152), roll=25, n=14)
            t.ball(WHITE, (-.635, 1.117, 0), (.29, .164, .317), roll=12, n=18, finish="powder")
            for side in (-1, 1):
                t.ball(ICE, (-.856, .867, side*.338), .064, n=14, finish='eye')
                t.ball(WHITE, (-.874, .891, side*.396), .014, n=8)
                t.ball(ICE, (-1.104, .745, side*.14), .032, n=10, finish='recess')
                t.ball(ICE, (-.567, .957, side*.351), (.113, .067, .078), roll=-18, n=12)
                horn = [(-.727, 1.061, side*.271), (-.652, 1.094, side*.404),
                        (-.616, 1.23, side*.417), (-.691, 1.327, side*.431)]
                t.pipe(GOLD, bezier(horn), np.linspace(.112, .025, 9), n=14)


def san_antonio(t):
    with t.orient(yaw=12):
        t.cut(GOLD, (0, 0, 0), [(.23, .047), (.655, .047), (.715, .319), (.199, .319)],
              .319, .043, .067)
        foot = [(-.945, .104), (-.135, .065), (.337, .237), (.742, .266), (.696, .794),
                (.592, .965), (-.227, .941), (-.38, .588), (-.84, .526), (-.972, .381)]
        t.cut(CORAL, (0, 0, 0), foot, .364, .089, .18, smooth=5)
        # Heel counter and a softly rolled sole.
        t.cut(CORAL, (0, 0, 0), [(-.976, .079), (-.158, .032), (.31, .2), (.721, .257),
                                  (.737, .387), (.196, .345), (-.201, .171), (-.971, .214)],
              .371, .019, .076)
        shaft = [(-.235, .578), (-.388, 1.946), (.029, 1.802), (.35, 1.962),
                 (.734, 1.891), (.654, .703), (.204, .532)]
        t.cut(CORAL, (0, 0, 0), shaft, .334, .099, .17, smooth=5)
        t.cut(CORAL, (0, 0, 0), [(-.392, 1.753), (-.402, 1.978), (.036, 1.841),
                                  (.35, 2.021), (.757, 1.933), (.753, 1.745), (.382, 1.836),
                                  (.025, 1.649)], .35, .052, .13, smooth=4)
        for s in (-1, 1):
            t.pipe(CORAL, bezier([(-.239, .933, .322*s), (.028, .593, .402*s),
                                    (.218, .502, .392*s), (.605, .908, .334*s)]), .038, n=10)
        with t.move("badge", (.178, 1.299, 0)):
            for s in (-1, 1):
                t.cut(GOLD, (.178, 1.299, .346*s), star(inner=.584)*.322, .067, .034,
                      .047, smooth=4)


def miami(t):
    # Trim the five rings along one continuous bowed centerline. Shared
    # cross sections prevent the trunk opening as it curves.
    for i in range(5):
        y = .119+.237*i
        w = .256-i*.024
        drum = t.spin(GOLD, (0, y, 0), [(0, -.126), (w*.8, -.126), (w*.96, -.12), (w, -.1),
                      (w*.92, .045), (w*.904, .098), (w*.884, .111), (w*.799, .127), (0, .127)], n=18)
        p, n = drum["POSITION"], drum["NORMAL"]
        p[:, 0] += .169*np.sin(p[:, 1]*2.98)
        n[:, 1] -= .5036*np.cos(p[:, 1]*2.98)*n[:, 0]
        n /= np.linalg.norm(n, axis=1, keepdims=True)
    with t.move("crown", (-.022, 1.157, 0)):
        # An upturned leaf and two sets of splayed, cleft fronds.
        path = bezier([(-.022, 1.186, -.04), (.032, 1.626, -.187),
                       (.025, 1.878, -.188), (-.203, 1.813, -.142)])
        t.pipe(TEAL, path, [.10, .14, .165, .181, .188, .181, .16, .129, .079], n=14)
        for sign in (-1, 1):
            for i in range(2):
                def leaf(x, y, depth):
                    return (x*sign, y+.034*sign, depth+.043*sign)
                if i == 0:
                    branch = [(-.028, 1.233, 0), leaf(.254, 1.643, .018),
                              leaf(.68, 1.714, 0), leaf(.845, 1.404, 0)]
                    tip = leaf(.631, 1.349, .032)
                else:
                    branch = [(-.016, 1.249, .024), leaf(.154, 1.288, .346),
                              leaf(.423, 1.23, .419), leaf(.528, .872, .423)]
                    tip = leaf(.312, .898, .371)
                p = bezier(branch)
                t.pipe(TEAL, p, [.091, .135, .161, .172, .179, .184, .177, .149, .08], n=16)
                t.pipe(TEAL, bezier([p[2], p[5], tip], 6),
                       [.115, .148, .146, .126, .089, .052], n=12)


def peak(t, pos, w, h, phase, skew):
    # The snow boundary is a scalloped 3D contour. Each crown overlaps
    # the rock right around the back, with a rolled bottom edge.
    for snow in (False, True):
        bands = [(0, .005), (.78, .005), (.917, .022), (.96, .081), (.936, .17),
                 (.746, .429), (.483, .675), (.187, .859), (0, .896)]
        if snow:
            bands = [(0, .501), (.542, .501), (.705, .496), (.758, .53), (.741, .588),
                     (.654, .683), (.466, .82), (.294, .93), (.157, .981), (0, 1)]
        u, v, faces = lattice(36, len(bands)-1)
        a = 2*np.pi*u
        r, y = np.array(bands).T[:, :, None]
        f = np.sin(a*5+phase)+np.cos(3*a+phase)*.56
        wave = [0, .043, .053, .054, .048, .03, .014, .007, .002, 0] if snow else [0]*len(bands)
        height = (y+f*np.array(wave)[:, None])
        width = w*(r-.68*(height-y))*(1+.042*np.cos(4*a+phase))
        points = np.stack([width*np.sin(a)+skew*y, h*height, width*np.cos(a)*.873], -1)
        n = normal_grid(points)
        n[0], n[-1] = [0, -1, 0], [0, 1, 0]
        mat = t.material(WHITE, "powder") if snow else t.material(ICE, "polish")
        t.patch(points+pos, faces, t.part, mat, np.stack([u, v], -1), n)


def denver(t):
    peak(t, (0, .021, -.239), .767, 1.76, -.939, -.057)
    peak(t, (-.466, 0, .186), .545, 1.075, -.887, -.163)
    peak(t, (.438, 0, .321), .61, 1.16, 1.046, .149)


def leaf(t, center, tip, width, color=TEAL, bend=.13):
    start, end = np.array(center), np.array(tip)
    control = (start+end)/2+[0, bend, .025]
    p = bezier([start, control, end], 10)
    w = width*(.137+.863*np.sin(np.linspace(0, np.pi, len(p)))**.83)
    t.pipe(color, p, w, n=12, flatten=.53)


def portland(t):
    # A rolled rosebud inside two staggered rings of cupped petals.
    t.bar(TEAL, (-.11, .1, 0), (0, 1.058, 0), .091)
    leaf(t, (-.064, .332, 0), (.735, .679, .035), .182, bend=.033)
    leaf(t, (-.093, .336, -.023), (-.772, .793, .002), .191, bend=-.037)
    with t.move("bloom", (0, .794, 0)):
        t.ball(CORAL, (0, 1.262, -.035), (.678, .533, .333), n=18)
        for a in range(0, 360, 72):
            with t.orient((0, 1.301, .11), roll=a+11):
                t.ball(CORAL, (.026, 1.678, .165), (.384, .275, .189),
                       roll=26, pitch=-10, n=14)
        a = np.linspace(0, 3.65*np.pi, 35)
        r = np.linspace(.408, .022, len(a))
        t.pipe(CORAL, np.stack([r*np.sin(a), 1.305+r*np.cos(a), np.linspace(.22, .53, len(a))], -1),
               np.linspace(.154, .067, len(a)), n=10)


def orlando(t):
    t.ball(GOLD, (0, .746, 0), (.846, .773, .774), n=28, rows=16, finish="satin")
    with t.move("sprig", (.012, 1.451, 0)):
        t.bar(TEAL, (0, 1.433, 0), (.113, 1.794, .012), .069)
        leaf(t, (.047, 1.602, -.016), (-.704, 1.923, .053), .2, bend=.146)
    # Dimples on the rind are recessed orange pigment.
    for angle, y in [(-.703, -.24), (-.57, -.353), (-.487, -.195), (.849, -.164)]:
        pos = (.832*np.sin(angle)*np.cos(y), .746+.767*np.sin(y), .76*np.cos(angle)*np.cos(y))
        t.ball(GOLD, pos, .032, n=8, finish="satin")


def cleveland(t):
    with t.orient(roll=-32, yaw=8):
        t.box(GOLD, (0, 1.37, .103), (.122, .604, .085), .065, .035)
        # Deep waist between the two bouts. The neck reads even at 28 pt.
        t.ball(CORAL, (0, .413, 0), (.526, .436, .191), n=20)
        t.ball(CORAL, (0, .767, 0), (.341, .321, .166), n=16)
        for s in (-1, 1):
            t.ball(CORAL, (s*.317, .819, 0), (.149, .216, .144), roll=-21*s)
        t.ball(WHITE, (0, .571, .151), (.245, .291, .066), n=16)
        t.box(GOLD, (0, .421, .212), (.179, .048, .032), .04, .024)
        for x in (-.049, .049):
            t.bar(WHITE, (x, .483, .227), (x, 1.859, .186), .016, n=8)
            t.ball(CORAL, (x*2.72, 1.973-.045*np.sign(x), 0), .079, n=10)
        t.box(CORAL, (0, 1.946, .091), (.15, .211, .117), .078, .055, roll=-7)
        with t.move('strum', (.132, .441, .23)):
            t.bar(GOLD, (.135, .411, .231), (.32, .689, .217), .03)
            t.ball(WHITE, (.32, .689, .217), .057, n=10)


def die(t, color=CORAL, spot=WHITE):
    t.box(color, (0, 0, 0), (.726, .726, .726), .213, .205, n=6)
    # Opposite sides sum to seven, including the three unseen sides.
    for roll, yaw, pitch, count in [(0, 0, 0, 5), (0, 90, 0, 3), (0, 180, 0, 2),
                                     (0, 270, 0, 4), (0, 0, -90, 1), (0, 0, 90, 6)]:
        positions = []
        if count%2:
            positions.append((0, 0))
        if count >= 2:
            positions.extend([(-1, 1), (1, -1)])
        if count >= 4:
            positions.extend([(-1, -1), (1, 1)])
        if count == 6:
            positions.extend([(-1, 0), (1, 0)])
        with t.orient(roll=roll, yaw=yaw, pitch=pitch):
            for x, y in positions:
                t.ball(spot, (x*.342, y*.342, .716),
                       (.132, .132, .055) if count > 1 else (.188, .188, .074), n=16)


def reno(t):
    with t.orient(roll=-10, yaw=-31, pitch=15):
        die(t)


def basin(t, y, w):
    t.spin(BLUE, (0, y, 0), [(0, -.24), (w*.36, -.214), (w*.78, -.106),
           (w*.94, -.018), (w, .045), (w*.99, .088), (w*.946, .124),
           (w*.878, .113), (w*.756, .066), (0, .061)], n=24)
    t.ball(ICE, (0, y+.082, 0), (w*.81, .062, w*.81), n=18)


def kansas_city(t):
    t.headroom = .046  # High point of the center jet.
    t.spin(GOLD, (0, 0, 0), [(0, 0), (.346, 0), (.364, .069), (.218, .183), (.15, .311),
           (.111, .91), (.195, 1.177), (.085, 1.447), (0, 1.447)], n=18)
    basin(t, .487, .864)
    basin(t, 1.114, .459)
    for angle in (0, 90, 180, 270):
        with t.orient(yaw=angle):
            p = bezier([(0, 1.156, .287), (0, 1.157, .54), (0, .924, .606), (0, .541, .635)])
            t.pipe(ICE, p, [.106, .086, .064, .058, .057, .056, .056, .078, .113],
                   follow=(1, 0, 0), n=9)
    with t.move("jet", (0, 1.199, 0)):
        for x in (-.464, 0, .464):
            p = bezier([(0, 1.179, 0), (x*.585, 1.895 if x else 1.616, 0),
                        (x, 1.548 if x else 1.944, 0)])
            t.pipe(ICE, p, [.098, .092, .074, .069, .061, .071, .068, .086, .087])
            t.ball(ICE, p[-1], .12, n=10)


def sioux_falls(t):
    # One spillway of pink stone with a continuous folded sheet of water.
    with t.orient(yaw=15):
        t.box(CORAL, (0, .834, -.117), (.773, .692, .482), .177, .167)
        for s in (-1, 1):
            t.box(CORAL, (s*.687, .509, .201), (.231, .36, .353), .152, .134)
        for i in range(5):
            x = (i-2)*.227
            y = 1.589-.069*(i%2)
            curve = [(x, y, -.427), (x, y, .231), (x, y-.051, .402), (x, y-.164, .548),
                     (x*.973, y-.416, .572), (x*1.063, .643, .602), (x*1.228, .33, .743)]
            t.pipe(BLUE, curve, [.183, .18, .173, .157, .149, .167, .193], n=14, follow=(1, 0, 0))
            if i%2 == 0:
                t.pipe(WHITE, [(x, y+.126, .295), (x, y+.074, .519),
                               (x, y-.071, .675), (x, y-.328+i*.061, .71)], [.046, .05, .047, .034], n=8)
        with t.move("foam", (0, .19, .702)):
            for i, h in enumerate([.16, .25, .176, .14, .242, .119, .178]):
                t.ball(WHITE, ((i-3)*.235, .207+.16*h, .771), (.21, h, .229), n=14)
            for x, size in [(-.668, .069), (.368, .061), (.729, .082)]:
                t.ball(WHITE, (x, .54+.137*x, .791), size, n=10)


def bangor(t):
    with t.orient(yaw=-11, roll=30):
        p = bezier([(0, .03, 0), (.159, .357, 0), (-.058, .881, 0), (0, 1.896, 0)])
        t.pipe(GOLD, p, [.151, .128, .108, .107, .103, .101, .108, .117, .124], n=16)
        t.cut(WHITE, (0, 0, 0), [(-.839, 1.169), (-.973, 1.483), (-.968, 1.763),
                                   (-.851, 2.042), (-.531, 1.92), (-.542, 1.335)],
              .127, .045, .073, smooth=4)
        t.cut(CORAL, (0, 0, 0), [(-.627, 1.251), (-.749, 1.526), (-.738, 1.773),
                                   (-.665, 1.998), (-.272, 1.874), (.333, 1.877),
                                   (.35, 1.446), (-.152, 1.453)], .176, .064, .102)
        t.box(CORAL, (.086, 1.65, 0), (.15, .226, .195), .062, .052)


def los_angeles(t):
    with t.orient(yaw=-14):
        t.box(BLUE, (-.142, .51, 0), (.69, .454, .33), .152, .126, n=5)
        t.spin(GOLD, (.591, .525, 0), [(0, -.131), (.196, -.131), (.163, -.021),
               (.352, .315), (.355, .371), (.299, .415), (.265, .363), (0, .25)],
               roll=-90, n=18)
        t.box(ICE, (-.475, .518, .342), (.105, .113, .042), .062, .028)
        for i in range(2):
            x = -.531+.786*i
            with t.move("reel"+str(i), (x, 1.193, 0)):
                t.drum(ICE, (x, 1.193, 0), .399, .152, .051, pitch=90, n=24)
                for angle in [90, 210, 330]:
                    with t.orient((x, 1.193, 0), roll=angle):
                        t.drum(BLUE, (x+.189, 1.193, 0), .093, .16, .024, pitch=90, n=10)
