#!/usr/bin/env python3
"""Cross-check a City bars report against its accompanying raw frame log."""
import argparse
import csv
import json
from collections import defaultdict
from math import ceil
from pathlib import Path


def require(test, message):
    if not test:
        raise ValueError(message)


def check(path, require_120=False):
    report = json.loads(path.read_text())
    on_device = report['environment'] == 'iOS device'
    data = path.with_name('frames.csv') if path.name == 'metrics.json' else path.with_suffix('.csv')
    with data.open() as file:
        rows = list(csv.DictReader(file))
    require('cityBars' in report['effects'], 'The flag was disabled')
    totals = report['totals']
    require(len(rows) == totals['drawCallbacks'], 'CSV and report differ')
    require(sorted({int(r['hz']) for r in rows}) == totals['requestedHz'], 'Requested rate differs')
    require(sum(bool(r['submitted_us']) for r in rows) == totals['submitted'], 'Commit count differs')
    if on_device:
        require(sum(bool(r['presented_us']) for r in rows) == totals['presented'], 'Display count differs')
    require(report['dateUTC'] and report['drawablePixels'], 'Unknown resolution or date')
    phases = defaultdict(list)
    for r in rows:
        require(r['metric'] in ('rain','snow','temperature'), 'Unknown metric')
        require(r['period'] in ('week','season'), 'Unknown period')
        require(0 <= int(r['on_screen']) <= int(r['instances']) <= 8, 'Geometry counters')
        phases[r['phase']].append(r)
    require(max(int(r['on_screen']) for r in rows) == 8, 'The whole draft was never in view')
    if report['launchMode'] == 'bars':
        require(set(phases) == {'draft','approach','snow','season','temperature','totals','return'},
                'An incomplete study')
        require({r['metric'] for r in rows} == {'rain','snow','temperature'}, 'Missing metric')
        require({r['period'] for r in rows} == {'week','season'}, 'Missing period')
        for section in phases.values():
            require(sum(int(r['on_screen']) > 0 for r in section) >= len(section)*.90,
                    'Less than 90% visible in '+section[0]['phase'])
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
        source = totals if label == 'total' else report['phases'][label]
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
        require(on_device and report['launchMode'] == 'bars', 'Use the City bars device route')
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


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--require-120', action='store_true',
                        help='fail if the device did not present at 120 Hz throughout')
    parser.add_argument('reports', nargs='+', type=Path)
    args = parser.parse_args()
    for filename in args.reports:
        check(filename, args.require_120)
