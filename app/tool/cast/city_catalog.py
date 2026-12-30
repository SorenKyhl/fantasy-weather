"""Registry in the same stable order as globeCities. A name is never a path."""
import re
from city_toy import Toy
import city_league
import city_pool_a
import city_pool_b
import city_pool_c
import city_pool_d

GROUPS = [city_league, city_pool_a, city_pool_b, city_pool_c, city_pool_d]


def slug(city):
    return re.sub(r'[^a-z0-9]+', '-', city.lower())


def actor(city):
    return 'city' + ''.join(x.capitalize() for x in slug(city).split('-'))


TABLE = {actor(city): (city, motif, module) for module in GROUPS for city, motif in module.OBJECTS.items()}


def names(group):
    if group in ('cities', 'league'):
        return list(TABLE)[:16 if group == 'league' else None]
    if group not in TABLE:
        raise ValueError("Unknown city object")
    return [group]


def model(name):
    city, _, module = TABLE[name]
    toy = Toy()
    getattr(module, slug(city).replace('-', '_'))(toy)
    return toy.settle()


def sync():
    """Write the two typed catalogs and the human-readable motif inventory."""
    from pathlib import Path
    app = Path(__file__).resolve().parents[2]
    def section(file, start, end, text):
        target = app/file
        s = target.read_text()
        assert s.count(start) == s.count(end) == 1
        target.write_text(s[:s.index(start)+len(start)]+'\n'+text+'\n'+s[s.index(end):])
    rows = [f"  {name}('{slug(city)}')," for name, (city, _, _) in TABLE.items()]
    rows[-1] = rows[-1][:-1]+';\n'
    section("lib/globe/cast.dart", "  // City models", "  // End city models", '\n'.join(rows))
    keys = list(TABLE)
    lines = ["    case "+", ".join(keys[i:i+4]) for i in range(0, len(keys), 4)]
    section("ios/Runner/CastAnchor.swift", "    // City models", "    // End city models", '\n'.join(lines))
    lines = []
    for i, (name, (city, motif, _)) in enumerate(TABLE.items()):
        status = "D1 reference" if i < 8 else "proposal"
        lines.append(f"| {city} | `{slug(city)}` | {motif} | {status} |")
    section("docs/city-objects.md", "|---|---|---|---|", "<!-- End city list -->", '\n'.join(lines))


if __name__ == "__main__":
    import sys
    if sys.argv[1:] == ["--sync"]:
        sync()
    else:
        print(*names(sys.argv[1]))
