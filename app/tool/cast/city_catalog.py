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


def alphabetic():
    """A to Z on a narrow phone. Keep the master sheet in roster order."""
    return sorted(TABLE, key=lambda actor: TABLE[actor][0])


def phone_index():
    # Mirror the pairs of four rendered by review_cities.py.
    from html import escape
    ids = alphabetic()
    entries = []
    for first in range(0, len(ids), 8):
        group = [escape(TABLE[actor][0]) for actor in ids[first:first+8]]
        entries.extend([
            '      <details>',
            f'        <summary>{group[0]} <span>to</span> {group[-1]}</summary>',
            '        <div class="city-rows">',
        ])
        for row in range(0, len(group), 4):
            label = ", ".join(group[row:row+4])
            slot = (first+row)//4+1
            entries.append(f'          <img loading="lazy" src="/cast/city-objects/rows/{slot:02d}.png" '
                           f'width="840" height="1836" alt="{label} at 96, 44 and 28 points">')
        entries.extend(['        </div>', '      </details>'])
    return '\n'.join(entries)


def sync():
    """Sync the typed catalogs, motif inventory and phone review index."""
    from pathlib import Path
    app = Path(__file__).resolve().parents[2]
    def section(file, start, end, text):
        target = app/file
        s = target.read_text()
        assert s.count(start) == s.count(end) == 1
        updated = s[:s.index(start)+len(start)]+'\n'+text+'\n'+s[s.index(end):]
        if updated != s:
            target.write_text(updated)
    section("tool/preview.html", "      <!-- City sizes -->", "      <!-- End city sizes -->", phone_index())
    rows = [f"  {name}('{slug(city)}')," for name, (city, _, _) in TABLE.items()]
    rows[-1] = rows[-1][:-1]+';\n'
    section("lib/globe/cast.dart", "  // City models", "  // End city models", '\n'.join(rows))
    keys = list(TABLE)
    lines = ["    case "+", ".join(keys[i:i+4]) for i in range(0, len(keys), 4)]
    section("ios/Runner/CastAnchor.swift", "    // City models", "    // End city models", '\n'.join(lines))
    lines = []
    for i, (name, (city, motif, _)) in enumerate(TABLE.items()):
        status = "D1 reference" if i < 8 else "accepted"
        lines.append(f"| {city} | `{slug(city)}` | {motif} | {status} |")
    section("docs/city-objects.md", "|---|---|---|---|", "<!-- End city list -->", '\n'.join(lines))


if __name__ == "__main__":
    import sys
    if sys.argv[1:] == ["--sync"]:
        sync()
    else:
        print(*names(sys.argv[1]))
