#!/usr/bin/env python3
"""Cross-check a City bars report against its accompanying raw frame log."""
import csv
import json
import sys
from collections import defaultdict
from math import ceil
from pathlib import Path


def require(test, message):
    if not test:
        raise ValueError(message)


def check(path):
    report = json.loads(path.read_text())
    on_device = report['environment'] == 'iOS device'
    data = path.with_name('frames.csv') if path.name == 'metrics.json' else path.with_suffix('.csv')
    with data.open() as file:
        rows = list(csv.DictReader(file))
    require('cityBars' in report['effects'], 'The flag was disabled')
    totals = report['totals']
    require(len(rows) == totals['drawCallbacks'], 'CSV and report differ')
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
    time = 'presented_us' if on_device else 'submitted_us'
    print(report['dateUTC'], report['environment'], report['system'], report['drawablePixels'],
          report['thermal'], time)
    print('Section      frames   visible   FPS    interval median/p95/max ms    GPU p95/max ms')
    for label, group in [('total',rows), *phases.items()]:
        stamps = sorted(int(r[time]) for r in group if r[time])
        gaps = sorted((b-a)/1000 for a,b in zip(stamps,stamps[1:]))
        gpu = sorted(int(r['gpu_us'])/1000 for r in group if r['gpu_us'])
        shown = sum(int(r['on_screen']) > 0 for r in group)
        fps = 1000000*(len(stamps)-1)/(stamps[-1]-stamps[0])
        source = totals if label == 'total' else report['phases'][label]
        require(abs(source['presentFPS' if on_device else 'submitFPS'] - fps) < .005, 'FPS differs')
        print(f"{label:12s} {len(stamps):6d} {shown:8d} {fps:7.3f} "
              f"{gaps[(len(gaps)-1)//2]:10.3f} {gaps[ceil(.95*len(gaps))-1]:7.3f} {max(gaps):7.3f} "
              f"{gpu[ceil(.95*len(gpu))-1]:11.3f} {max(gpu):7.3f}")
    print('Skipped',totals['skipped'],'late',totals['submittedAfterTarget'],
          'GPU over budget',totals['gpuOverBudget'])


if __name__ == '__main__':
    for filename in sys.argv[1:]:
        check(Path(filename))
