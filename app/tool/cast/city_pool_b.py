"""Free cities 17–32. Broad contours, real relief and very few seams."""
import numpy as np

from city_toy import BLUE, CORAL, GOLD, ICE, NAVY, TEAL, WHITE, bezier, star
from city_league import leaf
from mesh import unit

OBJECTS = {
    "Omaha": "T-bone steak",
    "Spokane": "Lilac spray",
    "Tampa": "Bay sloop",
    "El Paso": "Chile pepper",
    "Milwaukee": "Cheese wedge",
    "Philadelphia": "Liberty Bell",
    "Dallas": "Lone star",
    "San Diego": "Striped surfboard",
    "Burlington": "Maple leaf",
    "Cheyenne": "Bucking bronco",
    "Charleston": "Pineapple",
    "St. Louis": "Gateway Arch",
    "Syracuse": "Snowplow",
    "Rochester": "Film camera",
    "Erie": "Striped lighthouse",
    "Duluth": "Ore freighter",
}


def omaha(t):
    outline = [(-.912, .512), (-.736, .268), (-.204, .11), (.362, .124), (.771, .25),
               (.971, .785), (.973, 1.263), (.711, 1.66), (.316, 1.838), (-.036, 1.767),
               (-.293, 1.584), (-.394, 1.262), (-.796, 1.079), (-.954, .874)]
    with t.orient(roll=-42, pitch=18, yaw=-11):
        t.cut(WHITE, (0, 0, 0), outline, .264, .092, .286, smooth=5)
        with t.orient(center=(0, .935, 0), scale=(.874, .861, 1)):
            t.cut(CORAL, (0, 0, 0), outline, .324, .074, .283, smooth=5)
        for i in (-1, 1):
            p = bezier([(-.494, .487, i*.278), (-.035, .278, i*.29), (.564, .473, i*.278)])
            t.pipe(WHITE, p, .113)
            t.pipe(WHITE, bezier([(.015, .392, i*.281), (.161, .632, i*.282), (.104, 1.157, i*.3)]),
                   np.linspace(.136, .075, 9))
            t.ball(WHITE, (.094, 1.18, .286*i), (.124, .117, .098))
            for j in range(3):
                t.bar(CORAL, (.314, .673+.236*j, i*.318), (.674-j*.053, .798+.236*j, i*.318),
                      .043, n=8, finish="recess")


def spokane(t):
    with t.orient(roll=-21):
        t.bar(TEAL, (0, .018, 0), (0, 1.381, 0), .089)
        for sign in (-1, 1):
            leaf(t, (0, .231, 0), (sign*.777, .713, .151),
                 .222, bend=-.241)
        with t.move("bloom", (0, .635, 0)):
            t.ball(BLUE, (0, 1.242, 0), (.485, .664, .411), n=16)
            for i, (x, y, s) in enumerate([(0, 1.76, .269), (-.233, 1.4, .338),
                                            (.239, 1.441, .319), (-.322, .971, .344),
                                            (.302, .99, .389), (.012, 1.086, .292)]):
                with t.orient(shift=(x, y, .447 if i == 5 else .279),
                              scale=s, roll=17+31*i):
                    for sign in (-1, 1):
                        for axis in range(2):
                            t.ball(BLUE, (.482*axis*sign, .482*(1-axis)*sign, 0),
                                   (.532, .532, .456), n=12)
                    t.ball(WHITE, (0, 0, .337), .242, n=10)
            for x, y in [(.18, 1.294), (-.19, 1.265), (0, .947), (0, 1.6)]:
                t.ball(BLUE, (x, y, -.234), .301, n=12)


def tampa(t):
    with t.orient(roll=-8, yaw=14):
        hull = [(-.969, .546), (-.674, .043), (.547, .035), (.727, .141),
                (.976, .661), (.38, .493), (-.507, .466)]
        t.cut(BLUE, (0, 0, 0), hull, .408, .086, .126, smooth=4)
        for sign in (-1, 1):
            for i in (-1, 0, 1):
                t.ball(GOLD, (i*.392, .271, .396*sign), (.081, .081, .044), n=12)
        t.drum(GOLD, (-.133, 1.09, 0), .074, .828, .049)
        with t.move("pennant", (-.134, 1.797, 0)):
            t.cut(BLUE, (0, 0, 0), [(-.136, 1.627), (-.688, 1.776), (-.136, 1.964)],
                  .081, .036, .066)
        for sign in (-1, 1):
            with t.orient(scale=(1 if sign == 1 else .68, 1 if sign == 1 else .84, 1),
                          shift=(-.137, .546, 0)):
                t.bar(GOLD, (0, .07, 0), (sign*.821, .103, .022), .039)
                edge = np.array([(.063, .014), (.997, .107), (.064, 1.266)])*[sign, 1]
                sail = t.cut(WHITE, (0, 0, 0), edge,
                             .128, .058, .109, smooth=5)
                _, y, _ = sail["POSITION"].T
                sail["POSITION"][:, 2] += .322*y*(1.27-y)
                sail["NORMAL"][:, 1] -= .322*(1.27-2*y)*sail["NORMAL"][:, 2]
                sail["NORMAL"] = unit(sail["NORMAL"])


def el_paso(t):
    p = bezier([(-.847, .036, .083), (.174, .162, .024), (.199, .654, 0), (.362, 1.338, 0)], 19)
    width = .035+.461*np.sin(np.linspace(0, 1, len(p))*1.795)**.991
    t.pipe(CORAL, p, width, n=24)
    with t.move("sprig", (.373, 1.559, 0)):
        t.ball(TEAL, (.382, 1.601, 0), (.389, .241, .412), roll=-11, n=20)
        t.pipe(TEAL, bezier([(.402, 1.662, 0), (.701, 2.022, 0), (.517, 2.153, 0)]),
               np.linspace(.141, .088, 9))


def milwaukee(t):
    # A triangular wheel slice. Shadowed wells break up the three plain
    # faces without depending on a painted texture.
    def well(pos, r, pitch=0):
        cavity = [(0, -.028), (.92, -.028), (1, .008), (.98, .023), (.92, .034),
                  (.836, .026), (.743, .016), (.573, .012), (0, .011)]
        inset = t.spin(GOLD, pos, cavity, n=20, pitch=pitch, scale=(r, 1, r))
        inset["_SURFACE"].reshape(-1, 21, 4)[:, :, 3] = np.array(
            [255, 255, 255, 239, 215, 159, 131, 112, 102])[:, None]

    with t.orient(pitch=30, yaw=-29, roll=12):
        edge = [(-1.25, -.527), (.851, -.527), (.961, -.094), (.941, .297),
                (.77, .677), (.462, .971)]
        t.cut(GOLD, (0, .446, 0), edge, .446, .084, .13, pitch=-90, smooth=4)
        for x, y, r in [(-.757, .305, .167), (-.268, .577, .171),
                        (.253, .353, .232), (.625, .657, .112)]:
            well((x, y, .527), r, 90)
        for x, z, r in [(-.415, .271, .131), (.43, .117, .216), (.438, -.454, .146)]:
            well((x, .892, z), r)


def philadelphia(t):
    t.box(CORAL, (0, 1.745, 0), (.892, .143, .232), .112, .093, n=4)
    for s in (-1, 1):
        t.box(GOLD, (.582*s, 1.745, 0), (.085, .183, .261), .059, .045)
    t.hoop(GOLD, (0, 1.56, 0), .201, .086)
    with t.move("swing", (0, 1.658, 0)):
        t.ball(NAVY, (0, .193, 0), .202)
        t.spin(GOLD, (0, 0, 0), [(0, .164), (.834, .164), (.893, .217), (.883, .283),
               (.774, .417), (.676, .694), (.636, .953), (.589, 1.164), (.493, 1.307),
               (.304, 1.399), (.093, 1.447), (0, 1.45)], n=30, scale=(1, 1, .723))
        t.hoop(GOLD, (0, 1.144, 0), .558, .077, pitch=0, n=26, scale=(1, 1, .723))
        t.pipe(NAVY, [(.171, .204, .618), (.109, .272, .618), (-.052, .482, .524),
                      (.024, .58, .511), (-.129, .783, .474), (-.088, .964, .456)],
               [.064, .061, .054, .04, .034, .017], n=10, finish="satin")


def dallas(t):
    # A broad rolled edge and a second convex star catch light as it turns.
    with t.orient(yaw=-13, roll=8):
        t.cut(GOLD, (0, 0, 0), star(inner=.526), .223, .071, .11, smooth=5)
        with t.move("badge", (0, 0, 0)):
            t.cut(GOLD, (0, 0, 0), star(inner=.536)*.694, .279, .055, .069, smooth=5)


def san_diego(t):
    with t.orient(roll=-31, yaw=16):
        profile = [(0, 0), (.171, 0), (.297, .039), (.353, .172), (.411, .412),
                   (.468, .817), (.481, 1.097), (.456, 1.302), (.379, 1.546), (.259, 1.761),
                   (.114, 1.941), (.051, 1.989), (0, 2.005)]
        t.spin(TEAL, (0, 0, 0), profile, scale=(1, 1, .306), n=26)
        for y, r, h, c in [(.66, .459, .112, GOLD), (.904, .493, .093, WHITE),
                           (1.107, .493, .064, GOLD)]:
            t.drum(c, (0, y, 0), r, h, .037, scale=(1, 1, .354), n=24)
        for s in (-1, 1):
            t.cut(GOLD, (.212*s, 0, 0), [(-.264, .012), (-.009, .061), (-.037, .448), (-.233, .281)],
                  .046, .022, .036, yaw=-90)


def burlington(t):
    side = [(.182, 1.611), (.412, 1.739), (.34, 1.18), (.817, 1.489), (.774, 1.228),
            (1.126, 1.206), (.923, .978), (1.063, .842), (.501, .584), (.643, .319),
            (.217, .391)]
    profile = [(0, 2.127), *side, (0, .491), *((-x, y) for x, y in reversed(side))]
    with t.orient(roll=16, yaw=-11):
        t.bar(GOLD, (0, .019, 0), (0, .861, 0), .096)
        with t.move("sprig", (0, .536, 0)):
            t.cut(CORAL, (0, 0, 0), profile, .166, .038, .079, smooth=4)
            t.pipe(GOLD, [(0, .431, .13), (0, .82, .164), (0, 1.554, .143)],
                   [.076, .069, .038])
            for s in (-1, 1):
                t.bar(GOLD, (0, .703, .152), (s*.631, 1.066, .151), .051)


def cheyenne(t):
    coat, mane = CORAL, WHITE
    with t.orient(yaw=21, roll=6):
        with t.move("swing", (.015, 1.014, 0)):
            # A curved crest, chest and barrel share one continuous surface.
            torso = [(-.558, 1.618, 0), (-.41, 1.503, 0), (-.321, 1.377, 0),
                     (-.282, 1.235, 0), (-.268, 1.128, 0), (-.215, 1.015, 0),
                     (-.098, .917, 0), (.051, .856, 0), (.239, .806, 0), (.426, .795, 0)]
            t.pipe(coat, torso, [.244, .259, .268, .302, .337, .363, .38, .368, .361, .368],
                   n=24, flatten=.915)
            with t.move("nod", (-.446, 1.474, 0)):
                t.ball(coat, (-.556, 1.617, 0), (.339, .322, .306), roll=28, n=24, rows=16)
                t.pipe(coat, [(-.639, 1.614, 0), (-.791, 1.493, 0), (-.951, 1.38, 0)],
                       [.264, .227, .231], n=22, flatten=1.06)
                for side in (-1, 1):
                    t.pipe(coat, [(-.49, 1.794, .145*side), (-.453, 1.955, .181*side),
                           (-.406, 2.104, .216*side)], [.092, .104, .035], flatten=.704, n=14)
                    t.ball(NAVY, (-.673, 1.645, .283*side), (.075, .09, .053), n=18, finish="polish")
                    t.ball(mane, (-.696, 1.676, .326*side), .026, n=12)
                    t.ball(NAVY, (-1.059, 1.421, .201*side), (.047, .039, .028), roll=-19, n=12, finish="satin")
                t.pipe(mane, bezier([(-.45, 1.829, 0), (-.722, 2.038, 0), (-.86, 1.727, .04)]),
                       np.linspace(.119, .055, 9), flatten=1.53, n=16)
                for x, y, angle, r in [(-.185, 1.786, -16, .282), (-.083, 1.584, -20, .263),
                                       (-.042, 1.38, -32, .229)]:
                    t.ball(mane, (x, y, 0), (r, .156, .19), roll=angle, n=20)
            with t.move("tail", (.65, .937, 0)):
                arc = bezier([(.62, .928, 0), (.751, 1.474, 0), (.961, 1.581, 0),
                              (1.138, 1.278, 0), (1.343, 1.37, 0)], 15)
                t.pipe(mane, arc, [.105, .116, .13, .155, .18, .193, .205, .206, .202,
                                   .191, .176, .144, .106, .075, .04], flatten=.895, n=20)
            # Stagger the knees to keep the hooves apart in the 28-point view.
            for side, points in [
                (-1, [(-.316, 1.015), (-.824, .849), (-.998, .552)]),
                (1, [(-.366, .924), (-.634, .671), (-.523, .336)]),
                (-1, [(.44, .774), (.88, .68), (1.184, .805)]),
                (1, [(.386, .79), (.245, .409), (.567, .108)]),
            ]:
                z = .171*side
                p, q, r = [np.array([x, y, z]) for x, y in points]
                bend = q+.17*(2*q-p-r)
                t.pipe(coat, bezier([p, bend, bend, r]),
                       [.192, .176, .16, .149, .134, .123, .116, .11, .105], n=16)
                t.drum(mane, r, .147, .117, .049, n=16,
                       roll=np.rad2deg(np.arctan2(r[0]-q[0], q[1]-r[1])))


def charleston(t):
    with t.orient(roll=-11):
        t.ball(GOLD, (0, .686, 0), (.564, .723, .552), n=20, rows=14)
        # Soft diamond scales embossed into the fruit.
        for row, y in enumerate((.245, .509, .782, 1.036)):
            r = .523*np.sqrt(1-((y-.686)/.721)**2)
            for i in range(8):
                with t.orient(yaw=45*(i+.5*(row % 2))):
                    with t.orient(center=(0, y, r), pitch=(.686-y)*73):
                        t.box(GOLD, (0, y, r), (.163, .163, .079), .074, .059, roll=45, n=2)
        with t.move("crown", (0, 1.237, 0)):
            leaf(t, (0, 1.155, 0), (0, 2.056, -.051), .173, bend=.005)
            for side in (-1, 1):
                leaf(t, (0, 1.253, .057), (side*.539, 1.928, -.026), .183, bend=.172)
                leaf(t, (0, 1.197, .092), (side*.693, 1.507, .187), .148, bend=.25)
            leaf(t, (0, 1.191, .164), (-.083, 1.637, .342), .172)


def st_louis(t):
    # Taper a rounded steel section along an inverted catenary.
    with t.orient(yaw=-16, roll=3):
        a = 2.215
        x = np.linspace(-1, 1, 45)
        y = .18+1.789*(np.cosh(a)-np.cosh(a*x))/(np.cosh(a)-1)
        xyz = np.stack([x, y, x*0], axis=-1)
        arc = t.pipe(ICE, xyz, .148+.099*x*x, n=14, flatten=.861)
        # Each foot ends on a flat cut. No separate plinth or terrain.
        arc["POSITION"][:, 1] = np.maximum(arc["POSITION"][:, 1], .028)


def syracuse(t):
    with t.orient(yaw=31, roll=3):
        t.box(CORAL, (.27, .578, 0), (.768, .28, .468), .124, .103, n=4)
        t.box(CORAL, (.059, 1.012, 0), (.413, .459, .408), .159, .115, n=4)
        t.box(CORAL, (.783, .844, 0), (.27, .203, .409), .09, .069)
        t.box(BLUE, (.08, 1.087, 0), (.306, .238, .434), .09, .071)
        t.box(BLUE, (-.335, 1.083, 0), (.055, .238, .336), .05, .037)
        t.box(WHITE, (.053, 1.44, 0), (.443, .097, .457), .093, .071, finish="powder")
        t.drum(CORAL, (.05, 1.587, 0), .151, .141, .088)
        for sign in (-1, 1):
            for x in (-.167, .748):
                t.drum(BLUE, (x, .306, .44*sign), .293, .142, .061, n=18, pitch=90)
                t.drum(WHITE, (x, .306, .569*sign), .148, .044, pitch=90)
            t.bar(CORAL, (-.48, .287, .289*sign), (-.83, .383, .289*sign), .083)
        with t.move("plow", (-.799, .334, 0)):
            blade = [(-1.216, .032), (-.747, .031), (-.674, .553), (-.871, .807),
                     (-1.03, .826), (-.915, .511), (-.981, .264)]
            t.cut(BLUE, (0, 0, 0), blade, .678, .053, .084)
            t.box(WHITE, (-1.193, .121, 0), (.079, .081, .701), .064, .048)
            t.box(WHITE, (-.967, .784, 0), (.113, .076, .68), .071, .051, finish="powder")


def rochester(t):
    with t.orient(yaw=-18, roll=7):
        t.box(GOLD, (0, .697, 0), (.951, .604, .352), .159, .125, n=4)
        t.box(NAVY, (.511, 1.327, -.034), (.214, .118, .207), .069, .061)
        t.box(ICE, (.511, 1.347, .161), (.143, .058, .029), .034, .018)
        t.box(ICE, (-.582, 1.029, .342), (.184, .118, .053), .072, .039)
        t.box(NAVY, (.153, 1.061, 0), (.329, .211, .31), .091, .079)
        with t.move("shutter", (-.565, 1.267, 0)):
            t.drum(NAVY, (-.581, 1.347, 0), .169, .089, .048)
        t.drum(NAVY, (.123, .684, .406), .537, .21, .097, pitch=90, n=26)
        with t.move("lens", (.123, .684, .483)):
            t.drum(ICE, (.123, .684, .583), .404, .088, .052, pitch=90, n=24)
            t.drum(NAVY, (.123, .684, .668), .296, .079, .059, pitch=90, n=24)
            t.ball(ICE, (.007, .798, .747), (.096, .096, .033), n=12)


def erie(t):
    t.spin(WHITE, (0, 0, 0), [(0, .111), (.556, .111), (.57, .132),
           (.379, 1.267), (0, 1.267)], n=24)
    for y, r in [(0, .646), (.559, .535), (1.175, .54)]:
        t.spin(CORAL, (0, y, 0), [(0, 0), (r-.021, 0), (r, .038),
               (r-.023, .153), (r-.061, .201), (0, .201)], n=26)
    t.box(GOLD, (0, .285, .532), (.149, .223, .096), .129, .061, pitch=-9)
    t.drum(GOLD, (0, 1.538, 0), .399, .231, .069, n=20)
    with t.move("lantern", (0, 1.546, 0)):
        for x in (-1, 1):
            for z in (-1, 1):
                t.bar(CORAL, (.337*x, 1.211, .22*z), (.337*x, 1.761, .22*z), .049)
    t.spin(CORAL, (0, 1.697, 0), [(0, 0), (.413, 0), (.472, .037), (.449, .106),
           (.109, .308), (.064, .319), (0, .32)], n=24)
    t.ball(WHITE, (0, 2.023, 0), .107, n=12)


def duluth(t):
    with t.orient(yaw=23, roll=9):
        keel = [(-1.024, .812), (-.829, .159), (-.711, .086), (.872, .086),
                (1.011, .581), (-.601, .607), (-.762, .771)]
        t.cut(CORAL, (0, 0, 0), keel, .426, .061, .093, smooth=4)
        t.box(BLUE, (-.011, .214, 0), (.869, .119, .449), .089, .067)
        t.box(WHITE, (.576, .891, 0), (.341, .37, .356), .083, .058)
        t.box(WHITE, (.571, 1.168, 0), (.439, .142, .419), .081, .066)
        t.box(BLUE, (.546, 1.202, 0), (.426, .059, .427), .044, .032)
        for j in range(3):
            t.box(BLUE, (-.568+j*.303, .636, 0), (.136, .082, .296), .05, .043)
            for s in (-1, 1):
                t.ball(WHITE, (-.565+j*.286, .468, .422*s), (.071, .071, .032), n=12)
        t.drum(CORAL, (.647, 1.394, 0), .181, .181, .042)
        t.drum(BLUE, (.647, 1.538, 0), .189, .065, .041)
