"""Update the marked cast.md inventory using the measured package sizes."""
import json
import os
import subprocess as sp
from catalogue import APP, OUT, PAIRS, WORK, WEATHER, WEATHER_PAIRS, entries
from signatures import CITIES
from rivalry import BEATS, DUELS, ROLES

NOTES = {
    "titleBeat":"Land the original icon gauge at 0.38 s. The snow cap follows. Hold the complete mark.",
    "titleSet":"Silent title partner. Lift the upper name plate, set the lower word and catch the powder.",
    "revealWeek": "Lift the cup, land and let the snow and handles bounce.",
    "revealSeason": "One full turn, wings flare and the globe coasts to rest.",
    "revealSnow": "A half-roll into the light with trailing ribbons.",
    "revealUpset": "The arrow breaks out of the shield at the top of a leap.",
    "revealLineup": "Fan out the cards, fill seven studs and snap in the check.",
    "showInvite": "Turn from the star to the code face. The stub follows. Place text at rest.",
    "stamp": "Two-handed lift, hard strike and recoil. Pair with stampStrike.",
    "stampStrike": "Silent stamp partner. Matched to the two outer grip pads.",
    "leanClose": "Shorter reach onto the snow cap. Use with gaugeLean.",
    "gaugeLean": "Silent snowGauge partner. The cap presses down under the palm.",
    "spinFront": "Front grip, two turns and a cushioned return. Use with gaugeSpin.",
    "gaugeSpin": "Silent snowGauge partner. The bank stays on the ground.",
    "win": "Full turn and a wink, then hold the hero pose. Pair with crownLift.",
    "crownLift": "Silent partner. The lining settles onto the upturned palm.",
    "puffBurst": "Six short powder arcs. Optional partner on a city drop.",
    "enter": "Tucked drop, closed-eye landing, open wave and wink.",
    "cheerBig": "Final pick. Fists and feet spread at 0.35 s. One landing. The interface owns confetti.",
    "idleBreath": "A light inhale and trailing band. Loop.",
    "thumbsUp": "Sign-in hop, independent thumb and wink.",
    "yourTurn": "Both index fingers point at the player.",
    "pointAtYou": "One finger comes forward as the shoulders turn.",
    "beckon": "A palm opens and curls twice.",
    "pickSmall": "One quiet clap, both mitts meet in front of the chest.",
    "pickGood": "A fist pump, single kick and wink.",
    "pickGreat": "A split kick, open hand, star eyes and paper burst.",
    "loss": "A slump, one rolling tear and a reassuring pat with a wink.",
    "idleLook": "The eyes lead two changes of direction. Loop.",
    "idleStretch": "Staggered overhead stretch, yawn and exhale. Loop.",
    "weatherSnow": "Spots a flake, catches a capful and checks both palms.",
    "weatherRain": "Jumps into a puddle, splashes and shakes dry.",
    "weatherHeat": "Wilts, snaps out the folding fan and sighs with relief.",
    "weatherCold": "Tucks the mitts in, shivers and shakes off the frost.",
    "idleTap": "Lean onto the left foot and tap a syncopated beat. Loop.",
    "lineupNudge": "A sidelong glance, two taps at the empty slot and a wink.",
    "drop": "Fall 1.5 nominal heights, compress to 72% and bounce once. Add powder unless the interface supplies the ring.",
    "lineUp": "One hop. Start the next slot 60 ms later.",
    "sitOut": "Lean, exhale and hold at 85% height.",
    "backIn": "Starts on the exact bench hold, then springs upright.",
    "pickPop": "Anticipation, twist and rebound on selection.",
    "scored": "Quick chest pulse and moving highlight.",
    "idleWobble": "Soft turn on a pedestal. Loop.",
    **{"fillPulse"+s: "First point on a ten-step scale. The case swells to 108% width."
       for s in ("Snow","Cold","Heat","Rain")},
}


for key, (_,idle,score,_) in CITIES.items():
    NOTES["idle"+key] = idle+" Loop."
    NOTES["scored"+key] = score
NOTES["bisonFlurry"] = "Silent snowPuff companion. Two jets at the muzzle and four arcs off the hump."


for key,(_,partner) in DUELS.items():
    beat,left,right = ROLES[key]
    NOTES[key] = f'{left} vs {right}. '+BEATS[beat][1]
    NOTES[partner] = f'{right} on the right. Silent partner for {key}.'

for key,(piece,partner) in WEATHER_PAIRS.items():
    hero = key.endswith("Hero")
    NOTES[key] = {
        "snowDump":"Carry the extra hat, then fling it away in a burst of powder.",
        "rainBurst":"Catch the shower in both mitts and shake dry." if hero else "Buckle under the first drop, then spring clear.",
        "heatShimmer":"Fan away the hot air and grin." if hero else "Wilt and pant in the heat, then stand tall.",
        "coldSnap":"Hug tight, shiver and break out." if hero else "Shudder in the ice, then jump clear.",
    }[piece]
    NOTES[partner] = "Silent partner for "+key+"."

MODELS = {
    "titleGauge":"Two enamel name plates, 15 raised Nunito letters, snow caps and a pair of glints.",
    "snowDump":"Soft white lobes, blue lip and six little flourishes of powder.",
    "rainBurst":"Two twisting sleeves and seven independently bouncing drops.",
    "heatShimmer":"A sunglass sun, pinwheel rays and three curling ribbons of heat.",
    "coldSnap":"Chattering ice cube, four crystal spires and five puffs of rime.",
    "weekTrophy": "Two handles, snow-filled bowl and an enamel star.",
    "seasonTrophy": "Crowned globe on a winged gold and navy plinth.",
    "snowBadge": "Biggest snow. Six-point snow medal with ribbon tails.",
    "upsetBadge": "Biggest upset. Rising bolt and a coral shield.",
    "lineupBadge": "Perfect lineup. Three cards, seven spots and a check.",
    "inviteTicket": "Hinged stub, star reverse and a blank face for the six-character code.",
    "coldGauge": "Fixed low and high sockets, wider cyan column, enamel pointer on the moving level.",
    "stamp": "Brass and teal stamp. Two side grips. See stampModel for its turntable.",
    "crown": "Five peaks, an enamel jewel and a flat lining for the raised palm.",
    "snowPuff": "Six independent puffs, each with a trailing grain.",
}


PORTRAITS = {
    "Bear":"Headphones, soft muzzle, teal mitts and white cuffs.",
    "Bolt":"Storm lobes, springy lightning crest and bright wink.",
    "Cactus":"Fluted cheeks, waving green arms and coral cuffs.",
    "Drop":"Umbrella in one hand, wave with the other.",
    "Penguin":"Two-part bill, scarf and cream-lined flippers.",
    "Snowman":"Articulated coal eyes, carrot and teal gloves.",
    "Sun":"Sunglasses lift to reveal a second set of eye inserts.",
    "Yeti":"Raised brows, icy paws, shaggy crest and tusks.",
}
ACTIONS = {
    "picked":"Half turn, 115% high with arms out at 0.18 s, then land facing front.",
    "arrive":"Pop above the seat and wave, then settle on the rim.",
    "happy":"Eyes curve into crescents or shades tilt, then hold the grin.",
    "smug":"Chin up, side smile and wink or tilt of the glasses.",
    "worried":"A quick look around, hands up and a small frown.",
    "shocked":"An intake of breath, open mouth and raised arms.",
    "sad":"Slump into a held pout with one rolling tear.",
    "taunt":"Two little laughs and a raised mitt, then neutral.",
    "cheer":"Staggered arms, jump, land and settle.",
}
for portrait, description in PORTRAITS.items():
    MODELS[portrait.lower()+"Avatar"] = description
    for action, line in ACTIONS.items():
        NOTES[action+portrait] = line


def budget():
    # Count the actual bundled files. For a rebuild of an existing model,
    # charge the change against the last cast before studio production.
    catalog = sp.check_output(["git","ls-tree","-l","3dbbcb5:app/assets/cast"],cwd=APP.parent,text=True)
    original = {row.split()[-1]:int(row.split()[-2]) for row in catalog.splitlines()}
    current = {f.name:f.stat().st_size for f in OUT.iterdir() if f.is_file() and not f.name.startswith(".")}
    def delta(keys):
        return sum(current.get(k,0)-original.get(k,0) for k in keys)
    names = set(current) | set(original)
    changes = {name:delta([name+".cast",name+".webp"]) for name in MODELS}
    motion = delta(n for n in names if n.startswith("motion-"))
    roster = delta(n for n in names if n.startswith("city"))
    total = sum(current.values())
    net = total-sum(original.values())
    studio = sum(changes.values())+motion
    powder = sum(current[n] for n in ("snowPuff.cast","snowPuff.webp","motion-puffBurst.cue"))
    return dict(baseline=sum(original.values()),models=changes,motion=motion,studio=studio,roster=roster,
                other=net-roster-studio,net=net,total=total,powder=powder)


def costs(meshes, motion_bytes):
    audit = budget()
    assert motion_bytes==audit["motion"]
    change = sum(audit["models"].values())
    rows = ["| Model | CST1 bytes | WebP bytes | Net bytes | Triangles | Joints | Design |",
            "|---|---:|---:|---:|---:|---:|---|"]
    for name, note in MODELS.items():
        files = [name+ext for ext in (".cast",".webp")]
        cast, still = [(OUT/f).stat().st_size for f in files]
        diff = audit["models"][name]
        triangles, joints = meshes[name]
        rows.append(f"| `{name}` | {cast:,} | {still:,} | {diff:+,} | {triangles:,} | {joints} | {note} |")
    rows += ["",f"Models and fallbacks change the bundle by **{change:+,} bytes** against `3dbbcb5`. "
             f'Studio adds **{audit["studio"]:,} bytes** including cues and catalog. '
             f'The separate city roster change in `5370fa9` contributes **{audit["roster"]:+,} bytes**.']
    if audit["other"]:
        rows.append(f'Other cast files changed by {audit["other"]:+,} bytes.')
    rows += [f'The full cast directory grew from {audit["baseline"]:,} to **{audit["total"]:,} bytes** '
             f'(**{audit["net"]:+,} bytes**) before store compression. Films, PNGs and Blender files stay outside the app.',
             "", "The studio has passed 3 MB. See the [measured cut options](#two-megabyte-cut-proposal) first. "
             "Keep the snow puff while Buffalo and the live draft use it. Coordinate the catalog "
             "and both readers before removing files.",""]
    small = sum(f.stat().st_size for pt in (28,44) for f in OUT.glob(f"city*-{pt}.webp"))
    for suffix,title,plan in (("Avatar","Portraits","replace the 512 px fallbacks with 384 px after a visual check. "
                              "A trial with the same encoder settings saved 69,796 bytes"),
                              ("city","Cities",f"drop the separate 28 and 44 pt WebPs ({small:,} bytes) only after "
                               "both readers can downsample the 96 pt plates and pass row scrolling checks")):
        count = sum(f.stat().st_size for f in OUT.iterdir() if suffix in f.stem and f.suffix in (".cast",".webp"))
        if count > 3_000_000:
            rows.append(f"{title} already exceed 3 MB in meshes and stills ({count:,} bytes). To trim that set, {plan}.")
    return rows


def draws(meshes, measured, index):
    rows = ["", "#### Paired performances", "",
            "Each pair shares a clock. These totals use the default opponents and sum both cue files and both skinned models, "
            "including geometry temporarily hidden by the choreography. The primary owns the impact.",
            "", "| Primary | Companion | Both cues in bytes | Both models in triangles |",
            "|---|---|---:|---:|"]
    for key,(stem,partner) in PAIRS.items():
        size,low,high = measured[key]
        extra = meshes[stem][0]
        count = f"{low+extra:,}" if low==high else f"{low+extra:,}–{high+extra:,}"
        rows.append(f'| `{key}` | `{stem}` · `{partner}` | {size+measured[partner][0]:,} | {count} |')
    cities = sorted(n for n in meshes if n.startswith("city"))
    from roster import ACTIONS as shared_actions
    shared = sum(measured[k][0] for k in shared_actions)
    rows += ["", "<details>", f"<summary>All {len(cities)} toys with the shared rig</summary>", "",
             f"The seven actions cost {shared:,} bytes once for the roster. Each city adds zero motion files, "
             "zero mesh bytes and zero triangles to use them. The last column includes the optional powder. "
             "See [city objects](city-objects.md) for the underlying models. Each row has its own "
             "`studio/cities/<stem>/` film, contact sheet and seven action folders.", "",
             "| Stem | Existing mesh in triangles | With powder |","|---|---:|---:|"]
    for stem in cities:
        triangles = meshes[stem][0]
        rows.append(f'| `{stem}` | {triangles:,} | {triangles+meshes["snowPuff"][0]:,} |')
    return rows+["","</details>",""]


def addition(stems,keys):
    """A catalog entry replaces the closing brace with a comma and another entry."""
    table = json.loads((OUT/"motion-catalog.json").read_text())
    def size(group,names):
        return sum(len(json.dumps({k:table[group][k]},sort_keys=True,separators=(",",":")).encode())-1
                   for k in names)
    result = dict(skins=sum((OUT/(name+".cast")).stat().st_size for name in stems),
                  stills=sum((OUT/(name+".webp")).stat().st_size for name in stems),
                  cues=sum((OUT/f"motion-{k}.cue").stat().st_size for k in keys),
                  index=size("pieces",stems)+size("cues",keys))
    return dict(**result,total=sum(result.values()))


def duel_costs():
    return {key:addition([], [key,mate]) for key,(_,mate) in DUELS.items()}


def weather_costs():
    return {name:addition([name],[k for key,(piece,mate) in WEATHER_PAIRS.items()
                                  if piece==name for k in (key,mate)]) for name in WEATHER}


def city_costs():
    # The catalog contains sorted, comma-separated entries. Attribute each
    # additional comma to the new key. No envelope is charged twice.
    data = json.loads((OUT/"motion-catalog.json").read_text())["cues"]
    costs = {}
    for city in CITIES:
        actions = ["idle"+city, "scored"+city]
        if city=="Buffalo": actions.append("bisonFlurry")
        raw = sum((OUT/f"motion-{k}.cue").stat().st_size for k in actions)
        table = sum(len(json.dumps({k:data[k]},sort_keys=True,separators=(",",":")).encode())-1 for k in actions)
        costs[city] = [raw,table,raw+table]
    assert sum(v[2] for v in costs.values())<=1_000_000, "Ask before exceeding the city limit"
    return costs


def signatures(meshes):
    costs = city_costs()
    core = sum(v[2] for v in list(costs.values())[:17])
    total = sum(v[2] for v in costs.values())
    rows = ["", "#### Signature motion costs", "",
            f"The two sample teams plus Cheyenne use **{core:,} bytes** for 17 toys. "
            f"Boston and Houston from the wider pool add **{total-core:,} bytes**, "
            f"giving **{total:,} bytes** including their catalog entries. No meshes or stills change. "
            "These bytes are included in the motion totals above. Buffalo includes the silent flurry. "
            "The last column is the draw at the score, with both meshes where applicable.",
            "", "| Toy | Cue bytes | Catalog bytes | Added bytes | Triangles |", "|---|---:|---:|---:|---:|"]
    for city,(raw,table,size) in costs.items():
        count = meshes["city"+city][0]+(meshes["snowPuff"][0] if city=="Buffalo" else 0)
        rows.append(f"| {CITIES[city][0]} | {raw:,} | {table:,} | {size:,} | {count:,} |")
    return rows+[""]


def inventory():
    report = sp.check_output([WORK/"audit",OUT],cwd=APP,text=True,env=dict(os.environ,CAST_INVENTORY="1"))
    measured, meshes = {}, {}
    for row in report.splitlines():
        if row.startswith("CST1"):
            _,name,triangles,joints = row.split("\t")
            meshes[name] = int(triangles),int(joints)
            continue
        if "\t" not in row:
            print(row)
            continue
        name,rig,cost,least,most,count,drift = row.split("\t")
        measured[name] = int(cost),int(least),int(most)
    index = entries()
    assert {c["name"] for c in index} == set(measured)
    total = sum(m[0] for m in measured.values())
    overhead = (OUT/"motion-catalog.json").stat().st_size
    lines = [f'The {len(measured)} motion files use **{total:,} bytes**. The catalog adds **{overhead:,} bytes**. '
             'A motion adds zero triangles. The triangle column counts the skinned model. '
             'The rig named `city` covers all 72 toys. A full city stem selects one specific toy.',
             '', '| Cue | Rig | Seconds | Hit (s) | Cue bytes | Triangles | Pose |',
             '|---|---|---:|---:|---:|---:|---|']
    for item in index:
        key = item["name"]
        cost,low,high = measured[key]
        triangles = f"{low:,}" if low==high else f"{low:,}–{high:,}"
        hits = ", ".join(f"{k/600:.4g}" for k in item["impacts"]) or "—"
        lines.append(f'| `{key}` | `{item["rig"]}` | {item["seconds"]:g} | {hits} | '
                     f'{cost:,} | {triangles} | {NOTES[key]} |')
    return "\n".join(costs(meshes,total+overhead)+[""]+lines+draws(meshes,measured,index)+signatures(meshes))


if __name__ == "__main__":
    doc = APP/"docs/cast.md"
    start,stop = "<!-- Studio index -->","<!-- End studio index -->"
    before,after = doc.read_text().split(start)
    doc.write_text(before+start+"\n"+inventory()+"\n"+stop+after.split(stop)[1])
