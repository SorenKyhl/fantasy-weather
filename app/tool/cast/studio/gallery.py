"""Build a self-contained, offline index of the verified local proof files."""
from pathlib import Path
import hashlib
import json

from review import MEDIA, OUT, FPS, SHOTS, TABLE
from models import TITLES
from inventory import MODELS, NOTES, budget
from boards import MOMENTS
from catalogue import PRIZES, WEATHER, WEATHER_PAIRS
from roster import ACTIONS
from rivalry import ROLES, DUELS

SECTIONS = ["Game feel","Title","Mascot","Avatars","Rivalry","City rig","Signatures","Weather","Cities","Gauges","Props","Rewards"]


def group(rig):
    if rig == "titleGauge": return "Title"
    if rig in WEATHER: return "Weather"
    if rig=="mascot": return "Mascot"
    if rig=="city": return "City rig"
    if rig in TABLE: return "Signatures"
    if rig.endswith("Avatar"): return "Avatars"
    if rig.endswith("Gauge"): return "Gauges"
    if rig in PRIZES: return "Rewards"
    return "Props"


def load(file):
    return json.loads((MEDIA/file).read_text())


def proof(folder):
    rec = load(folder+"/review.json")
    model = rec.get("model","coldGauge")
    caption = model
    label = ""
    info = ""
    if folder=="coldGauge/readings":
        family = "Gauges"
        title = "Cold contrast"
        note = "Compare six real fill levels. At 44 px, the first step now changes 11 pixels instead of six."
        info = "Live fill"
    elif "sharedCues" in rec:
        family = "Cities"
        title,note,_ = TABLE[model]
        label = "All seven actions"
        info = f'{rec["sharedBytes"]:,} shared cue bytes'
    elif "rig" in rec:
        family = group(rec["rig"])
        title = SHOTS[rec["name"]].title
        if rec["name"] in ("titleBeat","titleSet"):
            family = "Title"
            title += " · " + ("Meter" if rec["name"]=="titleBeat" else "Letters")
        if rec["name"] in WEATHER_PAIRS or rec["rig"] in WEATHER:
            family = "Weather"
            title += " · " + ("Mascot" if rec["name"].endswith("Hero") else "Toy")
            if rec["rig"] in WEATHER: title += " partner"
        if rec["name"] in ROLES:
            beat,left,right = ROLES[rec["name"]]
            family = "Rivalry"
            title = f"{left} vs {right} · {title}"
            if rec["name"] not in DUELS: title += " · Right"
        if family == "Avatars": title = TITLES[model]+" · "+title
        note = NOTES[rec["name"]]
        label = f'{rec["seconds"]:g} s'
        if rec["impacts"]: label += f'   ·   Hit {round(rec["hit"],3):g} s'
        elif rec["loop"]: label += "   ·   Loop"
        else: label += "   ·   Silent"
        info = f'{rec["bytes"]:,} cue bytes'
        if "propCue" in rec: caption += " + "+rec["propCue"]
        if folder=="drop": caption += " · Dry landing"
        if folder.startswith("cities/"): title = TABLE[model][0]+" · "+title
    else:
        family = group(model)
        title = TITLES[model]
        note = MODELS[model]
        label = "Turntable"
        info = f'{rec["bytes"]:,} CST1 bytes · {rec["stillBytes"]:,} WebP bytes'
    if "triangles" in rec:
        info += f' · {rec["triangles"]:,} triangles on {model}'
    other = rec.get("propCue", rec.get("pairedWith"))
    if other:
        mate = load(other+"/review.json")
        assert mate["duration"]==rec["duration"]
        combined = mate["triangles"]+rec["triangles"]
        total = mate["bytes"]+rec["bytes"]
        info += f'. Both actors use {combined:,} triangles and {total:,} cue bytes.'
        if "pairedWith" in rec: caption += " with "+mate["model"]
    plates = folder if folder!="coldGauge/readings" else folder+"/010"
    sizes = sorted(int(f.name.split("pt")[0]) for f in (MEDIA/plates).glob("*pt@3x.png"))
    assert 44 in sizes
    return dict(path=folder,title=title,note=note,group=family,tag=label,caption=caption,info=info,
                sizes=sizes,plates=plates,hit=bool(rec.get("impacts")),take="rig" in rec,
                ticks=rec.get("impacts"),partner=other)


def timecode(n):
    seconds = int(n/FPS)
    return f"{seconds//60}:{seconds%60:02d}"


def index():
    report = load("verified.json")
    sizes = budget()
    assert set(report["assets"])=={f.name for f in OUT.iterdir() if f.suffix in (".cast",".cue",".webp",".json")}
    for file,digest in report["assets"].items():
        assert hashlib.sha256((OUT/file).read_bytes()).hexdigest()==digest,file
    library = [proof(row["name"]) for row in report["films"]]
    chapters = load("chapters.json")["chapters"]
    sections = {}
    lines = [
        "# Fantasy Snowfall · Cast studio","",
        "[Review the cast offline](index.html) · [12 moments](game-feel.mp4) · [Full reel](film.mp4)",
        "","The paired shots show the earlier clip or neutral pose on the left and the new motion on the right. "
        "The isolated prop appears on the left of paired prop studies. Grid shots use the new motion on all models. "
        "The seat rim in the join shot is an example mask. The game can draw its own ring or use the paired snow puff.",
        "","[12 poses](contact-sheet.png) · [Portraits](portraits.png) · [Rewards](collection.png) · "
        "[Live fill](coldGauge/readings/film.mp4) · [Invite code fitting](inviteTicket/code-fit.png)",
        "","[72 toys](cities/contact-sheet.png) · [All seven actions](cities/all.mp4) · "
        "[Eight slots 60 ms apart](lineUp/eight.mp4) · [Verified inventory](verified.json)","",
        "[Onboarding clearances](framing/index.md) · [Camera comparison](framing/film.mp4) · "
        "[Three strengths](pickClock/film.mp4) · [Two clocks](pickClock/review.json)","",
        "[Reward fit](reward-fit/index.md) · [Three widths](reward-fit/film.mp4) · "
        "[Wide letters](reward-fit/type.png)","",
        f'Studio adds {sizes["studio"]:,} bytes. The separate roster change adds {sizes["roster"]:,} bytes. '
        f'The full cast now uses {sizes["total"]:,} bytes before store compression. Review files stay outside the bundle.',"",
        "These are silent 60 fps Mac Metal reviews. A shot marked ½× was sampled at 120 Hz. "
        "Use the exact ticks in the catalog for feedback. Some impacts fall between movie frames. "
        "Phone frame pacing, touch and haptics still need hardware verification.","",
    ]
    native = (MEDIA/"simulator/captures.json").exists()
    lab = (MEDIA/"lab/review.json").exists()
    rewards = (MEDIA/"lab-rewards/review.json").exists()
    reels = report.get("overview",{}).get("reels",{})
    flow = "flow/film.mp4" in reels
    stages = "stage-fit/film.mp4" in reels
    specials = []
    for key,title,cover,style,description in [
        ("cut","Size study","cover","lab",
         "Today and the lossless test match above. Compare the smaller files for the current readers below. The last view amplifies the color difference 8×."),
        ("store","Store drafts","cover","portrait",
         "Silent local pitch with six staged shots. Every poster uses a frame of this cut. The app ships none of the store artwork."),
        ("title","Title beat","lockup","lab",
         "The icon gauge lands at 380 ms. Its snow cap follows at 640 ms. Only the landing sends a hit. The sky, trees and falling snow are for this pitch."),
        ("rivalry","Rivalry","Shake","lab",
         "Both players share one clock. Each row follows one matchup through the stare, both outcomes and a close finish."),
        ("weather","Weather rewards","Snow","lab",
         "One actor on each side. Both react to the same storm. The clock lights up once, on the primary cue."),
        ("signatures","City signatures","Buffalo","lab",
         "Shared movement on the left and the signature on the right. Both score takes start together. The clock lights on the signature hit."),
    ]:
        path = key+"/film.mp4"
        if path in reels:
            length = round(reels[path]/FPS)
            duration = "0:01.5" if key=="title" else f"{length//60}:{length%60:02}"
            specials.append([title,duration,path,key+"/"+cover+".png",description,style])
            lines.extend([f"[{title}]({path}) · [Contact sheet]({key}/contact-sheet.png) · "
                          f"[Notes and sizes]({key}/index.md)",""])
    if flow:
        lines.extend(["[Eight simulator moments beside Metal](flow/film.mp4) · [Captured pairs](flow/contact-sheet.png) · "
                      "[Recording windows](flow/index.md). The launch uses seven 5 fps pictures and a separate still.",""])
    if stages:
        lines.extend(["[Draft widths](stage-fit/film.mp4) · [Widest pose](stage-fit/contact-sheet.png) · "
                      "[Actor clearances](stage-fit/index.md). The right side uses 7cedf90. [Title clearance](stage-fit/headroom.png).",""])
    platforms = {}
    if "platforms" in report:
        matches = load("platforms/review.json")["poses"]
        assert len(matches)==report["platforms"]["poses"]
        for name,row in matches.items():
            for take in row["primaryAndCompanion"]:
                platforms[take] = row["shotFile"]
            if row["model"] in TABLE:
                platforms["cities/"+row["model"]+"/"+name] = row["shotFile"]
        lines.extend([f'[{len(matches)} matched studio, iOS and Android poses](platforms/index.md) · '
                      '[Selected captures](platforms/contact-sheet.png) · [Playback checks](platforms/review.json)',""])
    if lab:
        lines.extend(["[12 Flutter scenes beside Metal](lab/film.mp4) · [Contact sheet](lab/contact-sheet.png) · "
                      "[Cue starts with hitstop](lab/index.md). The panels have independent clocks.",""])
    if rewards:
        lines.extend(["[Four reward scenes beside Metal](lab-rewards/film.mp4) · [Contact sheet](lab-rewards/contact-sheet.png) · "
                      "[Starts and hits](lab-rewards/index.md). Each whoosh marks a start.",""])
    if native:
        lines.extend(["[Mac and iOS simulator pairs](simulator/contact-sheet.png) · "
                      "[Clock and capture details](simulator/captures.json). "
                      "The right images are crops from the globe lane. The cameras and lighting differ.",""])
    lines += ["## Reel","","| Time | Chapter |","|---|---|"]
    for chapter in chapters:
        section = chapter["section"]
        sections.setdefault(section,chapter["start"])
        start = chapter["start"]/FPS
        lines.append(f'| [{timecode(chapter["start"])}](film.mp4#t={start:.4f}) | {section} · {chapter["title"]} |')
    lines += ["","## Library","","The gallery exposes all seven actions for each city. "
               "For example, the [Cheyenne landing](cities/cityCheyenne/drop/contact-sheet.png) uses the optional powder. "
               "Each named folder includes the review data, transparent sizes, film and contact sheet.",""]
    for section in SECTIONS[1:]:
        lines += [f"### {section}","","| Item | Playback | Captures |","|---|---|"]
        for r in library:
            d = r["path"]
            if r["group"]!=section or d.startswith("cities/") and d.count("/")==2: continue
            lines.append(f'| {r["title"]} | [{d.split("/")[-1]}]({d}/film.mp4) | '
                         f'[Sheet]({d}/contact-sheet.png) · [Pair]({d}/phone.png) · [Data]({d}/review.json) |')
        lines.append("")
    (MEDIA/"index.md").write_text("\n".join(lines))
    data = dict(report={**report["summary"],**report.get("total",{})},budget=sizes,
                library=library,sections=SECTIONS,native=native,lab=lab,rewards=rewards,platforms=platforms,
                flow=flow,stages=stages,specials=specials,parts=[[title,frame/FPS,timecode(frame)] for title,frame in sections.items()],
                chapters=[[timecode(t["start"])+" · "+t["title"],t["start"]/FPS] for t in chapters],
                actions=ACTIONS,moments=MOMENTS,fps=FPS)
    template = Path(__file__).with_name("gallery.html").read_text()
    dump = json.dumps(data,ensure_ascii=False,separators=(",",":")).replace("<","\\u003c")
    (MEDIA/"index.html").write_text(template.replace("/*LIBRARY*/",dump))
    print(len(library),"proofs indexed under",MEDIA)


if __name__=="__main__":
    index()
