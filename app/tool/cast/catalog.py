"""One explicit build catalog. Never treat a requested model as a path."""
import json
from pathlib import Path
import sys

import meter_guides
import avatar_guides
import island_guides

GROUPS = {
    "gauges": meter_guides,
    "avatars": avatar_guides,
    "islands": island_guides,
}


def entries(key):
    if key == "mascot":
        return {"mascot": "m_wave"}
    out = {}
    for group, builder in GROUPS.items():
        for name, (source, _) in builder.SOURCES.items():
            if key in (name, group, "all"):
                out[name] = source
    if key == "all":
        out = {"mascot": "m_wave", **out}
    if not out:
        raise ValueError(f"Unknown cast member or group {key!r}")
    return out


def build_guide(name, art, target):
    for module in GROUPS.values():
        if name in module.SOURCES:
            card = module.make(Path(art), name)
            card.save(Path(target))
            if hasattr(card,"fallback"):
                card.fallback(Path(target)/(name+"-still.png"))
            print(f"{name} · {card.art} · {len(card.layers)} measurements")
            return
    raise ValueError("The mascot has its own multi-pose guide")


if __name__ == "__main__":
    try:
        action, model, *args = sys.argv[1:]
        chosen = entries(model)
        if action == "list":
            print(*chosen)
        elif model not in chosen:
            raise ValueError("Supply a single model name")
        elif action == "source":
            print(chosen[model])
        elif action == "guide":
            build_guide(model, *args)
        elif action == "camera":
            guide = json.loads((Path(args[0]) / (model+".json")).read_text())
            notes = guide["notes"]
            print(chosen[model], *guide["camera"], notes.get("pitch", 0),
                  notes.get("fill", 1), notes.get("yaw", 0), notes.get("ground",""))
        else:
            raise ValueError("Unknown catalog operation")
    except ValueError as error:
        sys.exit(str(error))
