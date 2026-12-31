#!/usr/bin/env python3
"""Cross-check a City bars report against its accompanying raw frame log."""
import argparse
import csv
import json
from collections import defaultdict
from html import escape
from math import ceil
from pathlib import Path

from evidence import companion, open_text


def require(test, message):
    if not test:
        raise ValueError(message)


def check(path, require_120=False, warm_check=False):
    with open_text(path) as metadata:
        report = json.load(metadata)
    on_device = report['environment'] == 'iOS device'
    with open_text(companion(path)) as file:
        rows = list(csv.DictReader(file))
    require('cityBars' in report['effects'], 'The flag was disabled')
    totals = report['totals']
    require(len(rows) == totals['drawCallbacks'], 'CSV and report differ')
    require(sorted({int(r['hz']) for r in rows}) == totals['requestedHz'], 'Requested rate differs')
    require(sum(bool(r['submitted_us']) for r in rows) == totals['submitted'], 'Commit count differs')
    if on_device:
        require(sum(bool(r['presented_us']) for r in rows) == totals['presented'], 'Display count differs')
    require(report['dateUTC'] and report['drawablePixels'], 'Unknown resolution or date')
    count = report.get('draftCount', 8)
    require(count in (8, 16), 'Unexpected draft size')
    phases = defaultdict(list)
    for r in rows:
        require(r['metric'] in ('rain','snow','temperature'), 'Unknown metric')
        require(r['period'] in ('week','season'), 'Unknown period')
        require(0 <= int(r['on_screen']) <= int(r['instances']) <= count, 'Geometry counters')
        phases[r['phase']].append(r)
    require(max(int(r['on_screen']) for r in rows) == count, 'The whole draft was never in view')
    mode = report['launchMode']
    if warm_check:
        require(mode == 'sustained' and not report.get('coolStartRestSeconds'),
                'Expected a sustained run without the cool-start gate')
    if 'sky_mix' in rows[0]:
        from bar_study import sky_history
        stages = sky_history(report, rows)
        print('Sky input', 'SIMULATED' if report.get('simulatedSkyInput') else 'system',
              report['renderQuality'], ' '.join(f'{t:.3f}s {stage}' for t,stage in stages))
        for row in rows:
            if row['capture']:
                print('Capture', row['capture'], int(row['draw_us'])/1e6, 's',
                      row['thermal'], row['hz'], 'Hz', 'sky', row['sky_width'], '×', row['sky_height'],
                      'ground', row.get('ground_width', row['surface_width']), '×',
                      row.get('ground_height', row['surface_height']))
    if mode in ('bars', 'sustained', 'costs'):
        require(set(phases) == {'draft','approach','snow','season','temperature','totals','return'},
                'An incomplete study')
        require({r['metric'] for r in rows} == {'rain','snow','temperature'}, 'Missing metric')
        require({r['period'] for r in rows} == {'week','season'}, 'Missing period')
        for section in phases.values():
            require(sum(int(r['on_screen']) > 0 for r in section) >= len(section)*.90,
                    'Less than 90% visible in '+section[0]['phase'])
    if mode == 'sustained':
        duration = 60 if warm_check else 300
        require(report['durationSeconds'] == duration, f'Expected a {duration}-second run')
        require(all(not row['omit'] for row in rows), 'A diagnostic omission was recorded')
        require(int(rows[0]['draw_us']) < 100_000 and int(rows[-1]['draw_us']) > duration*1_000_000-100_000,
                'Incomplete time span')
        phases.clear()
        for row in rows:
            phases[str(1+int(row['draw_us'])//60_000_000)].append(row)
        require(list(phases) == list('1' if warm_check else '12345'), 'Missing minute')
        require(sorted({r['thermal'] for r in rows}) == report['thermal'], 'Thermal state differs')
    # FrameSummary.submitFPS uses the draw starts of successful submissions.
    # The simulator has no reliable presentation timestamps.
    time = 'presented_us' if on_device else 'draw_us'
    print(report['dateUTC'], report['environment'], report['system'], report['drawablePixels'],
          report['thermal'], time)
    print('Section      frames   visible   FPS    interval median/p95/max ms    GPU p95/max ms')
    for label, group in [('total',rows), *phases.items()]:
        measured = [r for r in group if r[time] and r['submitted_us']]
        stamps = sorted(int(r[time]) for r in measured)
        gaps = sorted((b-a)/1000 for a,b in zip(stamps,stamps[1:]))
        gpu = sorted(int(r['gpu_us'])/1000 for r in group if r['gpu_us'])
        require(gaps and gpu, 'Missing samples in '+label)
        if label == 'total':
            duplicates = gaps.count(0)
        shown = sum(int(r['on_screen']) > 0 for r in measured)
        fps = 1000000*(len(stamps)-1)/(stamps[-1]-stamps[0])
        source = totals if label == 'total' else report['minutes' if mode == 'sustained' else 'phases'][label]
        require(abs(source['presentFPS' if on_device else 'submitFPS'] - fps) < .001, 'FPS differs')
        intervals = source['presentationIntervalMS' if on_device else 'drawIntervalMS']
        require(len(gaps) == intervals['count'], 'Interval count differs')
        for key, quantile in [('p50', .5), ('p95', .95), ('max', 1)]:
            # Each CSV timestamp has been rounded to the closest microsecond.
            measured_ms = gaps[ceil(quantile*len(gaps))-1]
            require(abs(measured_ms - intervals[key]) < .0015, key+' differs in '+label)
        print(f"{label:12s} {len(stamps):6d} {shown:8d} {fps:7.3f} "
              f"{gaps[(len(gaps)-1)//2]:10.3f} {gaps[ceil(.95*len(gaps))-1]:7.3f} {max(gaps):7.3f} "
              f"{gpu[ceil(.95*len(gpu))-1]:11.3f} {max(gpu):7.3f}")
    print('Skipped',totals['skipped'],'late',totals['submittedAfterTarget'],
          'duplicate timestamps',duplicates,
          'GPU over budget',totals['gpuOverBudget'])
    if require_120:
        require(on_device and mode in ('bars','sustained'), 'Use the City bars device route')
        require(totals['requestedHz'] == [120] and 119 <= totals['presentFPS'] <= 121,
                'Did not sustain 120 Hz')
        require(totals['presented'] == len(rows) and not duplicates and totals['submittedAfterTarget'] == 0,
                'Missing display, duplicate timestamp or late commit')
        require(totals['presentationIntervalMS']['max'] < 1500/120,
                'A display interval exceeded 1.5 frames')
        require(all(int(r['on_screen']) for r in rows), 'No station in frame')
        require(len(rows) >= 119*report['durationSeconds'] and report['durationSeconds'] >= 16,
                'Incomplete recording')
        print('Verified 120 Hz throughout the device route')
    return report, rows


def compare(runs, output):
    """Plot every presentation interval and its frame's GPU time on the same clock."""
    require(len(runs) == 3, 'Supply the earlier launch, revised launch and repeat in order')
    models = {report.get('deviceModel', 'iPhone') for report, _ in runs}
    require(len(models) == 1, 'Select reports from a single device model')
    model = escape(models.pop())
    ink, muted, teal, orange = '#f2f6fc', '#bac9db', '#4ce9d5', '#ffbd76'
    svg = [
        '<svg xmlns="http://www.w3.org/2000/svg" width="760" height="1216" viewBox="0 0 760 1216">',
        f'<title>City bars on {model}. Presentation intervals and Metal GPU time.</title>',
        '<rect width="100%" height="100%" rx="28" fill="#080e18"/>',
        '<g font-family="-apple-system, BlinkMacSystemFont, system-ui, sans-serif" font-variant-numeric="tabular-nums">',
    ]

    def label(x, y, value, size=23, color=muted, weight=470, anchor='start'):
        svg.append(f'<text x="{x}" y="{y}" font-size="{size}" fill="{color}" '
                   f'font-weight="{weight}" text-anchor="{anchor}">{value}</text>')

    def path(points, color, width):
        poly = ' '.join(f'{x:.1f},{y:.2f}' for x, y in points)
        svg.append(f'<polyline points="{poly}" fill="none" stroke="{color}" '
                   f'stroke-width="{width}" stroke-linejoin="round" stroke-linecap="round"/>')

    label(38, 57, f'City bars on {model}', 38, ink, 700)
    label(38, 104, 'Display interval', 26, teal, 650)
    label(311, 104, 'GPU time', 26, orange, 650)
    label(720, 104, 'Milliseconds', 22, anchor='end')
    titles = ['Earlier launch', 'Revised launch', 'Repeat']
    for i, (report, rows) in enumerate(runs):
        require(report['environment'] == 'iOS device' and report['launchMode'] == 'bars'
                and report['durationSeconds'] == 16 and report['drawablePixels'] == ['1179×2556'],
                'Expected a portrait iPhone City bars test')
        require(all(r['presented_us'] and r['gpu_us'] for r in rows), 'Incomplete device times')
        shown = sorted((int(r['presented_us']), int(r['gpu_us'])) for r in rows)
        gap = [(b[0]-a[0])/1000 for a, b in zip(shown, shown[1:])]
        gpu = [us/1000 for _, us in shown]
        require(min(gap) > 0 and max(gap+gpu) < 27, 'Check the display interval scale')
        top = 145 + i*347
        total = report['totals']
        label(38, top+32, titles[i], 31, ink, 650)
        label(720, top+32, f"{total['presentFPS']:.3f} fps", 29, ink, 650, 'end')
        label(38, top+76, f"{len(rows):,} frames   ·   GPU p95 {total['gpuMS']['p95']:.2f} ms")
        label(720, top+76, f"Max gap {max(gap):.3f} ms", anchor='end')
        def y(ms):
            return top+275-ms*6.65
        for tick in [0, 1000/120, 1000/60, 25]:
            label(102, y(tick)+8, f'{tick:.1f}', 22, anchor='end')
            path([(122, y(tick)), (720, y(tick))], '#2a394d', 2)
        for t in range(0,17,4):
            label(122+t*598/16, top+312, f'{t} s', 21, anchor='end' if t==16 else 'middle')
        xs = [122+(t-shown[0][0])*598/16e6 for t, _ in shown]
        path(zip(xs, map(y, gpu)), orange, 1.45)
        path(zip(xs[1:], map(y, gap)), teal, 4)
    svg.append('</g></svg>')
    output.write_text('\n'.join(svg)+'\n')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--require-120', action='store_true',
                        help='fail if the device did not present at 120 Hz throughout')
    parser.add_argument('--plot', type=Path, help='compare three portrait iPhone runs in an SVG')
    parser.add_argument('--timeline', type=Path, help='plot a five-minute device measurement')
    parser.add_argument('--steady', action='store_true', help='check the warm clock policy on a full run')
    parser.add_argument('--warm-check', action='store_true', help='validate a one-minute warm run only')
    parser.add_argument('reports', nargs='+', type=Path)
    args = parser.parse_args()
    if args.warm_check and args.timeline:
        parser.error('The timeline requires five minutes.')
    reports = [check(filename, args.require_120, args.warm_check) for filename in args.reports]
    if args.steady or args.warm_check:
        from bar_study import steady_requests
        for report, rows in reports:
            require(report['launchMode'] == 'sustained', 'Use a sustained route for the steady policy')
            fair = steady_requests(rows)
            print(f'Fair state requested 60 Hz on {fair} draws' if fair else
                  'No fair samples. The warm cap was not exercised.')
    if args.timeline:
        require(len(reports) == 1 and reports[0][0]['launchMode'] == 'sustained',
                'Supply one sustained measurement')
    for report, rows in reports:
        if report['launchMode'] == 'sustained':
            from bar_study import timeline
            timeline(report, rows, args.timeline)
        elif report['launchMode'] == 'costs':
            from bar_study import layer_costs
            layer_costs(rows)
    if args.plot:
        compare(reports, args.plot)
