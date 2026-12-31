"""Update the marked cast.md inventory using the measured package sizes."""
import os
import subprocess as sp
from catalogue import APP, OUT, WORK, entries

NOTES = {
    "stamp": "Two-handed lift, hard strike and recoil. Pair with stampStrike.",
    "stampStrike": "Silent stamp partner. Matched to the two outer grip pads.",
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
    "stamp": "Brass and teal stamp. Two side grips. See stampModel for its turntable.",
    "crown": "Five peaks, an enamel jewel and a flat lining for the raised palm.",
    "snowPuff": "Six independent puffs, each with a trailing grain.",
}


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
    for suffix,title,plan in (("Avatar","Portraits","keep all eight characters and test 384 px fallback art first"),
                              ("city","Cities","keep the playable models and test smaller fallback art for the 96 pt cards")):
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
