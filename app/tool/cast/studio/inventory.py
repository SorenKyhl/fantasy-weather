"""Update the marked cast.md inventory using the measured package sizes."""
import os
import subprocess as sp
from catalogue import APP, OUT, WORK, entries

NOTES = {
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
    "puffBurst": "Six short powder arcs. Optional partner for standalone drop only.",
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
    "drop": "Fall 1.5 nominal heights, compress to 72% and bounce once. The interface owns the dust ring.",
    "lineUp": "One hop. Start the next slot 60 ms later.",
    "sitOut": "Lean, exhale and hold at 85% height.",
    "backIn": "Starts on the exact bench hold, then springs upright.",
    "pickPop": "Anticipation, twist and rebound on selection.",
    "scored": "Quick chest pulse and moving highlight.",
    "idleWobble": "Soft turn on a pedestal. Loop.",
    **{"fillPulse"+s: "First point on a ten-step scale. The case swells to 108% width."
       for s in ("Snow","Cold","Heat","Rain")},
}


MODELS = {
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


def costs(meshes, motion_bytes):
    # Count the actual bundled files. For a rebuild of an existing model,
    # charge the change against the last cast before studio production.
    catalog = sp.check_output(["git","ls-tree","-l","3dbbcb5:app/assets/cast"],cwd=APP.parent,text=True)
    original = {row.split()[-1]:int(row.split()[-2]) for row in catalog.splitlines()}
    change = 0
    rows = ["| Model | CST1 bytes | WebP bytes | Net bytes | Triangles | Joints | Design |",
            "|---|---:|---:|---:|---:|---:|---|"]
    for name, note in MODELS.items():
        files = [name+ext for ext in (".cast",".webp")]
        cast, still = [(OUT/f).stat().st_size for f in files]
        diff = cast+still-sum(original.get(f,0) for f in files)
        change += diff
        triangles, joints = meshes[name]
        rows.append(f"| `{name}` | {cast:,} | {still:,} | {diff:+,} | {triangles:,} | {joints} | {note} |")
    size = sum(f.stat().st_size for f in OUT.iterdir() if f.is_file() and not f.name.startswith("."))
    rows += ["",f"Models and fallbacks change the bundle by **{change:+,} bytes** against `3dbbcb5`. "
             f"Studio adds **{change+motion_bytes:,} bytes** including cues and catalog. "
             f"The full cast directory is **{size:,} bytes** before store compression. "
             "Films, large PNGs and Blender files stay outside the app."]
    small = sum(f.stat().st_size for pt in (28,44) for f in OUT.glob(f"city*-{pt}.webp"))
    for suffix,title,plan in (("Avatar","Portraits","replace the 512 px fallbacks with 384 px after a visual check. "
                              "A trial with the same encoder settings saved 69,796 bytes"),
                              ("city","Cities",f"drop the separate 28 and 44 pt WebPs ({small:,} bytes) only after "
                               "both readers can downsample the 96 pt plates and pass row scrolling checks")):
        count = sum(f.stat().st_size for f in OUT.iterdir() if suffix in f.stem and f.suffix in (".cast",".webp"))
        if count > 3_000_000:
            rows.append(f"{title} already exceed 3 MB ({count:,} bytes). To trim that set, {plan}.")
    return rows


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
             'Each city gesture shares one file across all 72 toys.',
             '', '| Cue | Rig | Seconds | Hit (s) | Cue bytes | Triangles | Pose |',
             '|---|---|---:|---:|---:|---:|---|']
    for item in index:
        key = item["name"]
        cost,low,high = measured[key]
        triangles = f"{low:,}" if low==high else f"{low:,}–{high:,}"
        hits = ", ".join(f"{k/600:.4g}" for k in item["impacts"]) or "—"
        lines.append(f'| `{key}` | `{item["rig"]}` | {item["seconds"]:g} | {hits} | '
                     f'{cost:,} | {triangles} | {NOTES[key]} |')
    return "\n".join(costs(meshes,total+overhead)+[""]+lines)


if __name__ == "__main__":
    doc = APP/"docs/cast.md"
    start,stop = "<!-- Studio index -->","<!-- End studio index -->"
    before,after = doc.read_text().split(start)
    doc.write_text(before+start+"\n"+inventory()+"\n"+stop+after.split(stop)[1])
