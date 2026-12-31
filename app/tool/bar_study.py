"""Diagnostics for check-bars.py. No device identifiers or external dependencies."""
from collections import defaultdict
from html import escape
from itertools import groupby
from math import ceil
from statistics import median


def layer_costs(rows):
    """Bracket each omitted effect with nearby all-on samples at the same rate."""
    groups = defaultdict(list)
    noise = []
    for i, row in enumerate(rows[1:-1], 1):
        name = row['omit']
        if not name:
            continue
        before, after = rows[i-1], rows[i+1]
        if before['omit'] or after['omit']:
            raise ValueError("Adjacent omissions have no full reference")
        trio = before, row, after
        if (not all(r['gpu_us'] for r in trio)
                or any(len({r[key] for r in trio}) > 1 for key in
                       ['hz', 'thermal', 'low_power', 'phase', 'metric', 'period'])
                or int(after['draw_us'])-int(before['draw_us']) > 3_000_000/int(row['hz'])):
            continue
        a, test, b = (int(r['gpu_us']) / 1000 for r in trio)
        base = (a+b)/2
        saving = base-test
        groups[name].append((base, saving, 100*saving/base))
        if name == 'control':
            noise.append(abs(saving))
    if not noise or len(groups) < 2:
        raise ValueError("Missing paired full-control samples")
    print("Omitted       pairs  base ms   delta ms    delta %   middle 50% of deltas (ms)")
    results = {}
    for name, pairs in groups.items():
        base, savings, pct = zip(*pairs)
        ordered = sorted(savings)
        q1, q3 = (ordered[ceil(len(ordered)*q)-1] for q in (.25, .75))
        results[name] = (len(pairs), median(base), median(savings), median(pct), q1, q3)
    for name in sorted(results, key=lambda k: results[k][2], reverse=True):
        n, base, delta, pct, q1, q3 = results[name]
        print(f"{name:12} {n:6} {base:8.3f} {delta:10.3f} {pct:9.2f}   {q1:8.3f} to {q3:7.3f}")
    print(f"Median absolute control error {median(noise):.3f} ms. Positive delta is GPU time saved.")
    return results


def series(rows, key):
    return [(int(next(run)['draw_us'])/1e6, value)
            for value, run in groupby(rows, key=lambda row: row[key])]


def steady_requests(rows):
    """Validate sustained requests separately from physical presentation timing."""
    fair = 0
    last_limited = None
    for row in rows:
        t = int(row['draw_us'])/1e6
        hz = int(row['hz'])
        heat = row['thermal']
        limited = heat != 'nominal' or row['low_power'] == '1'
        if limited:
            last_limited = t
        allowed = (30,) if heat == 'critical' else (60,) if limited else (60, 120)
        if hz not in allowed or (limited and row['gpu_boost'] != '0'):
            raise ValueError(f'Unexpected clock at {t:.3f}s under {heat}, {hz} Hz')
        if hz == 120 and last_limited is not None and t-last_limited < 30-1e-6:
            raise ValueError(f'Early return to 120 Hz at {t:.3f}s')
        if heat == 'fair':
            fair += 1
    return fair


def slow_cadence(stamps):
    """First of eight consecutive display intervals slower than 80 Hz."""
    gaps = [b-a for a, b in zip(stamps, stamps[1:])]
    for i in range(len(gaps)-7):
        # The measured 80 Hz tick on the iPhone 15 Pro is 12,502–12,503 µs.
        if min(gaps[i:i+8]) > 12510:
            return stamps[i+1]/1e6


def lowest_rate(stamps, seconds):
    """Lowest presentation count per second over complete sliding windows."""
    end = 0
    minimum = None
    for i, stamp in enumerate(stamps):
        limit = stamp + seconds * 1_000_000
        if limit > stamps[-1]:
            break
        while end < len(stamps) and stamps[end] <= limit:
            end += 1
        # The frame at the left edge has just presented.
        value = (end-i-1)/seconds, stamp/1e6
        if minimum is None or value < minimum:
            minimum = value
    return minimum


def sky_history(report, rows):
    """Check the actual framebuffer sizes and measured blend for each draw."""
    if 'sky_mix' not in rows[0]:
        return []
    if report.get('simulatedSkyInput') and report["environment"] == 'iOS device':
        raise ValueError("Unexpected quality rehearsal on hardware")
    sizes, stages = set(), []
    for row in rows:
        if not row['submitted_us'] and not row['sky_mix']:
            continue
        target = (int(row['surface_width']), int(row['surface_height']))
        air = (int(row['sky_width']), int(row['sky_height']))
        sizes.add(target)
        weight = float(row['sky_mix'])
        if not 0 <= weight <= 1:
            raise ValueError("Sky blend outside [0,1]")
        if weight == 0 and air != target:
            raise ValueError("Missing native sky")
        if weight > 0 and any(abs(a-b*2/3) > 1 for a, b in zip(air, target)):
            raise ValueError("Unexpected 2× sky extent")
        if row['quality'] != report['renderQuality']:
            raise ValueError("Unexpected manual quality change")
        if row['capture'] in ('before', 'after') and weight != int(row['capture']=='after'):
            raise ValueError("Snapshot taken during the blend")
        stage = 'full' if weight == 0 else ('efficient' if weight == 1 else 'fade')
        if 'ground_mix' in row:
            ground = float(row['ground_mix'])
            extent = (int(row['ground_width']), int(row['ground_height']))
            if not 0 <= ground <= 1 or (ground > 0 and weight != 1):
                raise ValueError("Unexpected ground blend or overlapping fades")
            if extent != (air if ground else target):
                raise ValueError("Unexpected ground extent")
            if float(row['quality_zoom']) >= 11 and ground != 0:
                raise ValueError("Reduced surface at close range")
            if row['capture'] in ('ground-before', 'ground-after'):
                if weight != 1 or ground != int(row['capture'] == 'ground-after'):
                    raise ValueError("Ground capture missed the endpoint")
            if ground:
                stage = 'landscape' if ground == 1 else 'ground fade'
        if not stages or stages[-1][1] != stage:
            stages.append((int(row['draw_us'])/1e6, stage))
    if len(sizes) != 1 or not stages:
        raise ValueError("The surface extent changed or the quality trace is missing")
    captures = [r['capture'] for r in rows if r['capture']]
    pairs = (['before', 'after'], ['ground-before', 'ground-after'])
    if captures and captures not in (*pairs, pairs[0]+pairs[1]):
        raise ValueError("Incomplete or out-of-order quality capture pair")
    if ['globe-sky-'+c+'.jpg' for c in captures] != report.get('skyCaptures', []):
        raise ValueError("Exported files do not match the recorded frames")
    return stages


def timeline(report, rows, output):
    thermal = series(rows, 'thermal')
    rates = series(rows, 'hz')
    for key in ['thermal', 'hz', 'low_power', 'gpu_boost']:
        changes = series(rows, key)
        print(key, ' '.join(f"{t:.3f}s {value}" for t, value in changes))
    first = next((t for t, rate in rates if int(rate) <= 60), None)
    print('First request ≤60 Hz', 'none' if first is None else f"{first:.3f}s (minute {int(first//60)+1})")
    if report['environment'] != 'iOS device':
        if output:
            raise ValueError("A physical device is required for the display timeline")
        return
    stamps = sorted(int(r['presented_us']) for r in rows if r['presented_us'])
    slow = slow_cadence(stamps)
    print('First eight display gaps over 12.510 ms', 'none' if slow is None else f"{slow:.3f}s")
    print('Display gaps over 16.680 ms', sum(b-a > 16680 for a, b in zip(stamps, stamps[1:])))
    for seconds in (1, 5):
        worst = lowest_rate(stamps, seconds)
        if worst:
            print(f"Lowest {seconds}s rate {worst[0]:.1f} fps starting at {worst[1]:.3f}s")
    print("State before warm-up", report['thermalBeforeWarmup'])
    if not output:
        return
    gpu = defaultdict(list)
    screen = defaultdict(list)
    for row in rows:
        if row['gpu_us']:
            gpu[int(row['draw_us'])//1_000_000].append(int(row['gpu_us'])/1000)
    for a, b in zip(stamps, stamps[1:]):
        screen[min(299,b//1_000_000)].append((b-a)/1000)
    if len(screen) != 300 or len(gpu) != 300:
        raise ValueError("Gap of at least one full second. Inspect raw timestamps.")
    columns = [(median(screen[i]), max(screen[i]), sorted(gpu[i])[ceil(.95*len(gpu[i]))-1])
               for i in range(300)]
    draw_timeline(output, report, slow, thermal, rates, columns, sky_history(report, rows))


def request_label(rates):
    for i, (time, hz) in enumerate(rates):
        if int(hz) <= 60:
            if i == 0:
                return f"{hz} Hz requested from the start"
            return f"First {hz} Hz request at {time:.2f} s · minute {int(time//60)+1}"
    if len(rates) == 1:
        return f"{rates[0][1]} Hz requested throughout"
    return "Requested rate stayed above 60 Hz"


def draw_timeline(output, report, slow, thermal, rates, columns, sky):
    ink, muted, rule = '#f5f8fd', '#a8b9cc', '#25384c'
    teal, gold, blue = '#16d5c0', '#ffae7a', '#87b4ff'
    colors = dict(nominal=teal, fair=gold, serious='#ff7868', critical='#ee577b')
    total = report['totals']
    statement = request_label(rates)
    svg = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 800 1120" width="800" height="1120">',
           f'<title>{escape(statement)}</title>',
           '<rect width="800" height="1120" rx="30" fill="#081523"/>',
           '<g font-family="-apple-system,BlinkMacSystemFont,Helvetica,Arial,sans-serif" '
           'style="font-variant-numeric:tabular-nums">']

    def text(x, y, words, color=muted, size=24, weight=400, anchor='start'):
        svg.append(f'<text x="{x:.2f}" y="{y:.2f}" text-anchor="{anchor}" fill="{color}" '
                   f'font-size="{size}" font-weight="{weight}">{escape(str(words))}</text>')

    def line(points, color, width=2):
        path = ' '.join(f'{x:.2f},{y:.2f}' for x,y in points)
        svg.append(f'<polyline points="{path}" stroke="{color}" stroke-width="{width}" '
                   'stroke-linejoin="round" stroke-linecap="round" fill="none"/>')

    def x(sec):
        return 104+sec*(652/300)

    quality = "  /  2×" if "efficient" in report.get("effects", []) else ""
    if sky:
        quality = '  /  ' + report["renderQuality"].upper()
    text(40, 50, f"{report['deviceModel']}  /  CITY BARS  /  FIVE MINUTES{quality}", teal, 23, 650)
    text(40, 107, statement, ink, 37, 650)
    text(40, 151, f"{total['presented']:,} presentations   ·   {total['presentFPS']:.2f} fps overall", ink, 27)
    timing = total["presentationIntervalMS"]
    detail = (f"Display p95 {timing['p95']:.3f} ms   ·   Longest {timing['max']:.3f} ms"
              if slow is None else f"First eight gaps over 12.51 ms at {slow:.2f} s")
    text(40, 190, detail)
    text(40, 257, 'Thermal state', ink, 28, 650)
    legend = 756
    for state in reversed(list(dict.fromkeys(value for _, value in thermal))):
        text(legend, 257, state.capitalize(), colors.get(state, muted), 24, 600, 'end')
        legend -= len(state)*15+24
    for i, (start, state) in enumerate(thermal):
        end = thermal[i+1][0] if i+1 < len(thermal) else 300
        svg.append(f'<rect x="{x(start):.2f}" y="281" width="{x(end)-x(start):.2f}" height="20" '
                   f'fill="{colors.get(state, muted)}"/>')
    if sky:
        first = next((t for t, state in sky if state in ('efficient', 'ground fade', 'landscape')), None)
        land = next((t for t, state in sky if state == 'landscape'), None)
        note = "Full sky throughout" if first is None else f"2× sky from {first:.2f} s"
        if land is not None:
            note += f"   ·   2× ground from {land:.2f} s"
        text(40, 326, note, blue, 21, 600)
        for i, (start, state) in enumerate(sky):
            if state == 'full':
                continue
            end = sky[i+1][0] if i+1 < len(sky) else 300
            color = {'landscape': teal, 'efficient': blue}.get(state, muted)
            line([(x(start),308), (x(end),308)], color, 4)
    text(40, 367, "Requested refresh rate", ink, 28, 650)
    text(756, 359, "Hz", blue, 26, 600, 'end')
    def rate_y(rate):
        return 534-1.24*float(rate)
    for rate in ((120, 80, 60, 30) if any(hz == "80" for _, hz in rates) else (120, 60, 30)):
        text(86, rate_y(rate)+7, rate, muted, 20, 500, 'end')
        line([(x(0), rate_y(rate)), (x(300), rate_y(rate))], rule)
    steps = [(x(t), rate_y(hz)) for i, (start, hz) in enumerate(rates)
             for t in [start, rates[i+1][0] if i+1 < len(rates) else 300]]
    line(steps, blue, 5)
    text(40, 562, "Display intervals", ink, 28, 650)
    text(756, 562, "ms", ink, 26, 600, 'end')
    text(40, 601, "Median", teal, 23, 600)
    text(166, 601, "Longest", gold, 23, 600)
    text(756, 601, "One point per second", anchor='end')
    peak = max(max(c) for c in columns)
    ticks = max(3, ceil(peak/8.334))

    def chart(base, height, curves):
        def y(value):
            return base-height*value/(ticks*8.334)
        stride = ceil(ticks/4)
        for i in range(0,ticks+1,stride):
            level = i*8.334
            text(86,y(level)+7,f'{level:.1f}', size=22, anchor='end')
            line([(x(0), y(level)),(x(300), y(level))], rule)
        for i in range(6):
            line([(x(i*60),base-height),(x(i*60),base)],rule,1)
        for column, color, width in curves:
            line([(x(i+0.5), y(c[column])) for i,c in enumerate(columns)], color, width)

    chart(787,146,[(1,gold,4),(0,teal,4)])
    text(40, 857, "GPU time", ink, 28, 650)
    text(756, 857, "95th percentile per second · ms", blue, 23, 600, 'end')
    chart(1026,133,[(2,blue,4)])
    for i in range(6):
        text(x(60*i),1079,f"{i} min", size=22, anchor='middle')
    svg.append('</g></svg>')
    output.write_text('\n'.join(svg)+'\n')
