"""Price mutually exclusive cut options from measured files and write the local proposal."""
import hashlib
import json
from pathlib import Path

from inventory import addition, city_costs, weather_costs, duel_costs
from packing_reel import BOOK, DEST, DRAW, FPS, KEYS, OUT, TEST, opponent
from packing_clips import KEEP

TARGET = 2*1024*1024
SHEETS = [f"models-{i}.png" for i in range(1,6)]


def sizes(rows):
    models = rows["models"]
    tracks = rows["tracks"]
    stills = rows["stills"]
    raw = sum(v["bytes"] for v in models)
    cues = sum(v["original"] for v in tracks)
    plates = sum(v["original"] for v in stills)
    catalog = (OUT/"motion-catalog.json").stat().st_size
    total = raw+cues+plates+catalog
    assert total==sum(p.stat().st_size for p in OUT.iterdir())

    def saving(field,filter_by=lambda name:True):
        return sum(v["bytes"]-v[field] for v in models if filter_by(v["name"]))

    def delta(items):
        return sum(v["original"]-v["candidate"] for v in items)

    cities = lambda name:name.startswith("city")
    avatars = lambda name:name.endswith("Avatar")
    compatible = dict(mesh=saving("rounded"),curves=delta(tracks),
                      cityPlates=delta(v for v in stills if cities(v["file"])),
                      otherPlates=delta(v for v in stills if not cities(v["file"])))
    groups = dict(signatures=sum(v[2] for v in city_costs().values()),
                  weather=sum(v["total"] for v in weather_costs().values()),
                  rivalry=sum(v["total"] for v in duel_costs().values()),
                  title=addition(["titleGauge"],["titleBeat","titleSet"])["total"])
    routes = dict(indices=saving("indices"),
                  subset=saving("indices",cities)+saving("indices",avatars),
                  both=saving("both"),cities=saving("both",cities),
                  compatible=sum(compatible.values()),remove=sum(groups.values()))
    return dict(total=total,packages=raw,motion=cues,fallback=plates,index=catalog,
                triangles=sum(m["triangles"] for m in models),vertices=sum(m["vertices"] for m in models),
                inflated=sum(m["clear"] for m in models),target=TARGET,parts=compatible,
                reduced=sum(v["candidate"]<v["original"] for v in tracks),
                groups=groups,options={k:dict(save=n,remaining=total-n,margin=n-TARGET) for k,n in routes.items()})


def files(folder):
    return {f.name:f for f in folder.iterdir() if f.suffix in (".cast",".cue",".webp",".json")
            and (f.suffix!=".json" or f.name=="motion-catalog.json")}


def stamp():
    return {k:hashlib.sha256(f.read_bytes()).hexdigest() for k,f in sorted(files(OUT).items())}


def verify(data):
    assert data["original"]==stamp()
    current = files(OUT)
    assert data["bundleBytes"]==data["addedTriangles"]==0
    assert data["budget"]==sizes(data)
    assert data["budget"]["triangles"]==681615
    assert all(row["save"]>=TARGET for key,row in data["budget"]["options"].items() if key!="remove")
    for group,n,prefix,suffix,field in (("models",100,"",".cast","bytes"),
                                       ("tracks",238,"motion-",".cue","original"),
                                       ("stills",244,"",".webp","original")):
        records = data[group]
        assert len(records)==n
        names = set()
        for row in records:
            name = row["file"] if group=="stills" else prefix+row["name"]+suffix
            assert current[name].stat().st_size==row[field]
            if group=="models":
                assert row["indices"]<row["bytes"] and row["both"]<row["bytes"]
                assert row["rounded"]<row["bytes"] and row["view"]["coveredPixels"]>0
            elif group=="stills":
                assert row["width"] in [84,132,288,512] and row["candidate"]<row["original"]
            else:
                assert row["candidate"]<=row["original"]
                if row["name"] in KEEP:
                    assert row["candidate"]==row["original"]
            names.add(name)
        assert names=={f for f in current if f.endswith(suffix)}
    assert data["exactViews"]==100+int(data["film"]["nb_frames"])
    tris = {r["name"]:r["triangles"] for r in data["models"]}
    for key,row in zip(KEYS,data["chapters"],strict=True):
        cue = BOOK[key]
        assert row["cue"]==key and row["propCue"]==opponent(key)
        assert cue["impacts"]==[row["tick"]] and row["contactFrame"]==(row["tick"]+9)//10
        assert cue["duration"]==(row["end"]-row["start"])*10
        partner = BOOK.get(row["propCue"])
        if partner:
            assert not partner["impacts"] and all(cue[k]==partner[k] for k in ("loop","duration","still"))
        assert row["triangles"]==tris[row["model"]]+(tris[partner["rig"]] if partner else 0)
    for asset in ["cover.png","contact-sheet.png","fallbacks.png","film.mp4",*SHEETS]:
        assert hashlib.sha256((DEST/asset).read_bytes()).hexdigest()==data["captures"][asset]


def read_trial():
    data = json.loads((TEST/"captures.json").read_text())
    data.update(stills=json.loads((TEST/"stills.json").read_text()),
                tracks=json.loads((TEST/"motion.json").read_text()),
                original=stamp(),exactViews=len(data["models"])+int(data["film"]["nb_frames"]),
                bundleBytes=0,addedTriangles=0)
    data["budget"] = sizes(data)
    data["captures"] = {f.name:hashlib.sha256(f.read_bytes()).hexdigest()
                        for f in DEST.iterdir() if f.suffix in (".mp4",".png")}
    current,restored,trial = map(files,(OUT,TEST,DRAW))
    assert current.keys()==restored.keys()==trial.keys()
    for key,src in current.items():
        assert src.read_bytes()==restored[key].read_bytes(),key
    assert sum(f.stat().st_size for f in trial.values())==data["budget"]["options"]["compatible"]["remaining"]
    for row in data["models"]:
        assert trial[row["name"]+".cast"].stat().st_size==row["rounded"]
    for row in [*data["stills"],*data["tracks"]]:
        file = row["file"] if "file" in row else BOOK[row["name"]]["file"]
        assert trial[file].stat().st_size==row["candidate"]
    verify(data)
    return data


def metrics(rows):
    return sum(r["error"] for r in rows)/(3*sum(r["coveredPixels"] for r in rows)),max(r["peak"] for r in rows)


# Alternatives overlap. Only the four components inside "compatible" add together.
OPTIONS = {
    "indices": ("Index deltas · all models",
                "Recommended. One short running sum restores the triangle indices. Both native loaders must recognize the new storage first."),
    "subset": ("Index deltas · cities and avatars",
               "Roll out the same change to the 72 cities and eight avatars. The other 20 packages stay identical. Both loaders still need the new reader."),
    "both": ("Indices and vertices · all models",
             "Maximum saving. Also separate the vertex bytes by channel and significance. Needs reassembly, more scratch memory and two new loaders."),
    "cities": ("Indices and vertices · cities only",
               "Restrict the full transform to 72 toys. The same loader complexity applies for a smaller saving."),
    "compatible": ("Keep the present readers",
                   "Refit 162 motions, reduce mesh precision and re-encode 244 stills. Existing readers can parse the files. Check edges, grips and color on both phones first."),
    "remove": ("Retire all four round 2 sets",
               "Reject. This loses city signatures, weather rewards, avatar duels and the title. It clears 2 MB by decimal count but misses 2 MiB. Would also require removing references."),
}


def publish(data):
    costs = data["budget"]
    routes,parts,groups = costs["options"],costs["parts"],costs["groups"]
    assert OPTIONS.keys()==routes.keys()
    choice = routes["indices"]
    err,peak = metrics(data["chapters"])
    still,bright = metrics(data["stills"])
    worst = max(data["stills"],key=lambda r:r["foregroundMAE"])
    count = int(data["film"]["nb_frames"])
    mess = f"""# How to take 2 MB out of Fantasy Snowfall

**Keep every character and beat.** Change only how the triangle indices are stored. The trial saved **{choice["save"]:,} bytes** and would leave **{choice["remaining"]:,}**. No files removed or replaced in the app. No reader, catalog or channel change has shipped as part of this study.

[Interactive comparison](index.html) · [Film](film.mp4) · [Contacts](contact-sheet.png) · [Fallbacks](fallbacks.png) · [Per-file measurements and hashes](review.json)

## Baseline and alternatives

The title build, 27a9c36, contains **{costs["total"]:,} B** before store compression. The 100 models use {costs["packages"]:,} B, 238 tracks {costs["motion"]:,} B, 244 WebPs {costs["fallback"]:,} B and the v1 catalog {costs["index"]:,} B. The empty placeholder adds zero. The entire library contains {costs["triangles"]:,} triangles and {costs["vertices"]:,} vertices. Nothing here adds app bytes or triangles. Local store art and review media never count toward these numbers.

Each row stands alone. The options overlap. A positive margin clears 2 MiB ({TARGET:,} B), the stricter interpretation of 2 MB. Sizes include the scratch headers after compression. They exclude future decoder code. Actual store download sizes require a release build.

| Decision | Bytes saved | Remaining | Margin over 2 MiB | Tradeoff |
|---|---:|---:|---:|---|
"""
    for k,(label,note) in OPTIONS.items():
        item = routes[k]
        mess += f'| {label} | {item["save"]:,} | {item["remaining"]:,} | {item["margin"]:+,} | {note} |\n'
    mess += f"""
## What the lossless test proves

The first two routes replace each little-endian 16-bit index by its difference from the preceding index, starting at zero and wrapping modulo 65,536. A 12-byte test header sits inside LZFSE. The next two routes also difference the 12 little-endian 32-bit words per vertex by column and split each column into four byte planes. The full prefix is 20 bytes. Both transforms are storage experiments. Only the recovered standard CST1 files enter the renderer.

All {costs["inflated"]:,} expanded bytes came back exactly in both runs. Recompressing the restored index trial reproduced all 100 original packages. No vertex order, UV, normal, texture, skin, joint or triangle changes. This saves disk space. The same meshes still draw and occupy GPU memory.

**Before adoption** the orchestrator would need to approve the format. Globe and Android should agree on a versioned wrapper, ship dual readers first and keep current CST1 support. Bound sizes before allocation. Cross-check spans against the GLB views, counts, strides and index ranges. Reject malformed data, unknown versions, truncation and overflow. Restore on the asset worker. Verify deterministic rebuilds and old/new interoperability on both platforms. Check peak scratch, cold launch, first cast frame, hot replay, missed frames, Reduce Motion and actual release sizes. Keep the original writer available for rollback.

## Fallback if the readers stay fixed

Only these four parts of the current-reader option add together.

| Part | Bytes saved | Cost |
|---|---:|---|
| 100 mesh streams | {parts["mesh"]:,} | Round eligible position and UV components to 1/8192 and normals to 1/16384. Keep extrema, narrow edges, avatar mittens and the mascot, stamp, crown and snow gauge positions. |
| {costs["reduced"]} smaller cue streams | {parts["curves"]:,} | Refit from source with the existing error bounds. Keep all contact, duration and Reduce Motion ticks. Keep the original entrance, drop and puff, great pick, big cheer and both close gauge pairs. |
| 216 city WebPs | {parts["cityPlates"]:,} | Re-encode from source at Q76. Preserve the 28, 44 and 96 pt crops at 3×. |
| 28 other WebPs | {parts["otherPlates"]:,} | Re-encode at Q80. Keep the full 512 px plates. |

No nondegenerate triangle flipped or collapsed. The trial passed the offline rig checks. Pinning avatar mitten positions preserved the original maximum handshake gap of 0.000132 model units across 64 pairings. Fitting the close gauge curves had moved a palm outside the contact tolerance, so those four original tracks stay. Check texture seams, thin strokes, grading and any shimmer on device. This route changes pixels and has only {routes["compatible"]["margin"]:,} B of margin.

Decoded alpha matched every original fallback pixel. Compared over navy, the absolute color change averaged {still:.3f} per visible channel on the 0–255 scale and peaked at {bright}. The largest image mean was {worst["foregroundMAE"]:.3f} on {worst["file"]}. The fallback sheet shows the three highest means at each size.

## Reading the captures

The upper pair in the {count/FPS:.1f} s silent film compares shipped against restored. All **{data["exactViews"]:,} raw RGBA comparisons** matched before video encoding, including 100 individual views and {count:,} action frames. The lower left uses the smaller current-reader trial. The last panel is the absolute difference between that trial and today’s composite multiplied by eight and clipped to 255. Black means zero difference in the raw panel. H.264 can introduce its own small changes.

Across the 12 actions the alternative averaged {err:.3f} per visible RGB channel over the union of both silhouettes, with individual changes as high as {peak}. Small means can hide shifted edges. The grip and camera checks cover more poses than the film. The Bear and Yeti override and the mirrored Drop matchup use the existing tracks on one clock with feedback on the left. All images here are offline Mac renders.

**Model pages**    """+" · ".join(f"[{1+20*i}–{20*(i+1)}]({p})" for i,p in enumerate(SHEETS))
    mess += """

| Primary | Companion | First frame | Contact tick | Both meshes in triangles | Trial mean | Peak |
|---|---|---:|---:|---:|---:|---:|
"""
    for row in data["chapters"]:
        mess += (f'| {row["cue"]} | {row["propCue"] or "—"} | {row["start"]} | {row["tick"]} | '
                 f'{row["triangles"]:,} | {row["foregroundMAE"]:.3f} | {row["peak"]} |\n')
    mess += f"""
## Why keep the content

Removing just the title saves {groups["title"]:,} B. Signatures save {groups["signatures"]:,}, weather {groups["weather"]:,} and rivalry {groups["rivalry"]:,}, including each set’s catalog entries. All four together save {routes["remove"]["save"]:,} B, still {-routes["remove"]["margin"]:,} short of 2 MiB. Keep the requested gameplay, optical sizes and accessibility poses. No deletion was performed.
"""
    (DEST/"index.md").write_text(mess)
    source = Path(__file__).with_name("packing.html").read_text()
    payload = dict(options=OPTIONS,budget=costs,pages=SHEETS,frames=count,exact=data["exactViews"])
    assert source.count("@@RESULTS@@")==1
    (DEST/"index.html").write_text(source.replace("@@RESULTS@@",json.dumps(payload)))
    (DEST/"review.json").write_text(json.dumps(data,sort_keys=True,indent=2)+"\n")
    print("Original",costs["total"],"saved",routes["indices"]["save"],"bytes",data["exactViews"],"matches")


if __name__=="__main__":
    publish(read_trial())
