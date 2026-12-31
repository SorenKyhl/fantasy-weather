"""Update the marked cast.md inventory using the measured package sizes."""
from pathlib import Path
import subprocess as sp
from catalogue import APP, OUT, WORK, entries

NOTES = {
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


def inventory():
    report = sp.check_output([WORK/"audit",OUT],cwd=APP,text=True)
    measured = {}
    for row in report.splitlines():
        if row.startswith("PASS"):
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
    return "\n".join(lines)


if __name__ == "__main__":
    doc = APP/"docs/cast.md"
    start,stop = "<!-- Studio index -->","<!-- End studio index -->"
    before,after = doc.read_text().split(start)
    doc.write_text(before+start+"\n"+inventory()+"\n"+stop+after.split(stop)[1])
