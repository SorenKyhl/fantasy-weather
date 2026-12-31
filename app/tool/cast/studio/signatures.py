"""Titles, reading notes and the common front / 24 degree review camera."""

# The first 16 follow city_catalog.names("league"). The bronco completes
# the core list. The last two are the other examples from the full draft.
CITIES = {
    "Buffalo": ("Buffalo", "Sniff twice and flick the tail.", "Dip the horns, snort and shake snow from the hump.", .279),
    "Seattle": ("Seattle", "The deck scans the horizon and glances back.", "Spin the deck and lock it home.", .332),
    "Phoenix": ("Phoenix", "Turn the blossom toward the sun.", "The cactus contracts and the flower springs open.", .317),
    "SanAntonio": ("San Antonio", "Two toe taps on a planted heel.", "Kick, stamp the sole and spin the badge.", .290),
    "Miami": ("Miami", "The leaves trail the trunk in a breeze.", "A gust bends the trunk. The fronds lash back.", .273),
    "Denver": ("Denver", "Turn the snowy side into the morning light.", "Rock back and thrust the tallest summit upward.", .317),
    "Chicago": ("Chicago", "The aerials take turns sending a signal.", "Extend the tower and splay the twin antennae.", .306),
    "NewOrleans": ("New Orleans", "Run down the three valves and tap them together.", "Tip the bell out for one swelling note. The valves spring back.", .321),
    "Portland": ("Portland", "Bow the bud and turn on the stem.", "Unfurl the rose with a twist of the outer petals.", .318),
    "Orlando": ("Orlando", "Roll on the rind. The leaf follows.", "Squeeze into two juicy bounces.", .298),
    "Cleveland": ("Cleveland", "Rock gently through three strums.", "Strike the long chord. The bar vibrates.", .316),
    "Reno": ("Reno", "Balance on a pip-side corner.", "Roll one face, hold the result and rock back.", .308),
    "KansasCity": ("Kansas City", "Let the three jets rise and fall.", "Draw the water in, then send the jet high.", .294),
    "SiouxFalls": ("Sioux Falls", "Foam wells up and drifts across the falls.", "A surge hits the pool and throws up a crest.", .319),
    "Bangor": ("Bangor", "Balance the axe on the handle.", "Swing the edge down and let the shaft ring.", .298),
    "LosAngeles": ("Los Angeles", "Wind the reels one after the other.", "Swing the lens toward the player. The second reel coasts.", .330),
    "Cheyenne": ("Cheyenne", "Paw, nod and lash the tail.", "Rear, kick the hind hooves high and land.", .284),
    "Boston": ("Boston", "Offer one claw, then the other.", "Snap the pincers in together.", .312),
    "Houston": ("Houston", "Feather the three engines.", "Ignite and lift off, then ease back onto the pad.", .275),
}

# Include the flight or delayed detail that a uniformly sampled sheet misses.
STOPS = {
    "Buffalo": (0,.131,.244,.32,.408,.482,.621,1.1),
    "Seattle": (0,.127,.222,.306,.43,.537,.69,1),
    "Phoenix": (0,.106,.197,.28,.392,.538,.673,.9),
    "SanAntonio": (0,.116,.206,.272,.43,.546,.704,.9),
    "Miami": (0,.12,.236,.35,.441,.612,.745,1.10),
    "Denver": (0,.152,.26,.39,.495,.617,.784,1.05),
    "Chicago": (0,.091,.185,.26,.328,.411,.594,.85),
    "NewOrleans": (0,.119,.225,.29,.416,.53,.671,.95),
    "Portland": (0,.152,.272,.37,.468,.612,.777,1),
    "Orlando": (0,.078,.229,.38,.53,.636,.718,.9),
    "Cleveland": (0,.12,.197,.24,.326,.488,.571,.90),
    "Reno": (0,.112,.27,.41,.509,.744,.856,1.1),
    "KansasCity": (0,.121,.223,.32,.439,.537,.62,.90),
    "SiouxFalls": (0,.132,.239,.35,.466,.56,.646,.95),
    "Bangor": (0,.198,.32,.39,.42,.553,.69,1.0),
    "LosAngeles": (0,.149,.27,.36,.487,.59,.748,1.0),
    "Cheyenne": (0,.111,.239,.356,.419,.57,.678,1.1),
    "Boston": (0,.154,.236,.31,.434,.526,.701,.90),
    "Houston": (0,.144,.268,.39,.543,.685,.869,1.1),
}
SIGNATURES = [prefix+name for name in CITIES for prefix in ("idle","scored")] + ["bisonFlurry"]
