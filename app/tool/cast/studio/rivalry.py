"""The eight v1 opponents. Each avatar is available on both sides."""
from __future__ import annotations

OPPONENT = {
    "Bear":"Bolt","Bolt":"Bear","Sun":"Snowman","Snowman":"Sun",
    "Yeti":"Drop","Drop":"Yeti","Cactus":"Penguin","Penguin":"Cactus",
}
BEATS = {
    "Stare":("Stare-down","Lean in and narrow both eyes. The second player cracks first.",
             (0,.162,.321,.41,.535,.746,.852,1.2)),
    "Flex":("Left wins","The winner springs up, flexes and winks. The other player slumps and nods.",
            (0,.169,.397,.55,.615,.946,1.246,1.65)),
    "Slump":("Right wins","The right player flexes, the left player slumps. Same clock and contact.",
             (0,.169,.397,.55,.615,.946,1.246,1.65)),
    "Shake":("Close finish","Meet at the centre, shake twice, nod and release.",
             (0,.151,.326,.48,.636,.768,.879,1.5)),
}
DUELS = {"duel"+beat+who:(other.lower()+"Avatar","rival"+beat+other)
         for beat in BEATS for who,other in OPPONENT.items()}
ROLES = {name:(beat,who,other) for beat in BEATS for who,other in OPPONENT.items()
         for name in ["duel"+beat+who,"rival"+beat+other]}
