#!/usr/bin/env python3
"""Verify one unedited motion trace. Optionally draw its zoom and velocity."""
from argparse import ArgumentParser
from collections import defaultdict
from html import escape
from itertools import groupby
from math import exp, expm1, hypot
from pathlib import Path
import csv
import json

from evidence import companion, open_text

def studies(maximum):
    return [
        ("pinchOut", "liftMin", "springMin", "Wide limit", .87, -1),
        ("pinchMiddle", "liftMiddle", "coast", "Free coast", None, 1),
        ("pinchIn", "springMax", "springMax", "Close limit", maximum, 1),
    ]


def require(ok, label):
    if not ok:
        raise ValueError(label)


def analyze(rows, maximum=6.35):
    groups = defaultdict(list)
    for row in rows:
        groups[row['phase']].append(row)
    events = [r for r in rows if r['event']]
    require(len(events) == len(groups), "Missing or duplicated handoff")
    for row in events:
        for field in ('zoom', 'zoom_per_s'):
            require(row['pre_'+field] == row['post_'+field], f"Jump in {field} at {row['event']}")
        for name in ('pan_rate_jump', 'tilt_rate_jump'):
            require(float(row[name]) < 1e-6, f"Jump in {name} at {row['event']}")
    result = {"handoffs": len(events)}
    for phase, lift, end, label, limit, sign in studies(maximum):
        held = groups[phase]
        require(len(held) > 15, f"Too few samples for {label}")
        zooms = [float(r['zoom']) for r in held]
        for a, b in zip(zooms, zooms[1:]):
            require((b-a)*sign > 0, f"Stalled or reversed while fingers moved at {label}")
        release = groups[lift][0]
        require(sign*float(release['pre_zoom_per_s']) > 0, f"Pinch stopped before {label}")
        after = groups[lift] + (groups[end] if end != lift else [])
        rates = [float(r['zoom_per_s'])*sign for r in after]
        data = {
            "movingIntervals": len(zooms)-1,
            "releaseZoom": float(release['pre_zoom']),
            "speedBefore": float(release['pre_zoom_per_s']),
            "speedAfter": float(release['post_zoom_per_s']),
            "settledZoom": float(after[-1]['zoom']),
        }
        if limit is None:
            require(all(a > b >= 0 for a,b in zip(rates,rates[1:])), "Coast lost speed continuity")
            require(data["settledZoom"]-zooms[-1] > .1, "No travel after lift")
        else:
            require((zooms[-1]-limit)*sign > .1, f"No overtravel at {label}")
            require(abs(data["settledZoom"]-limit) < .001, f"Unsettled {label}")
            require(all((float(r['zoom'])-limit)*sign >= -1e-5 for r in after), f"Overshoot at {label}")
            change = next(i for i,v in enumerate(rates) if v < 0)
            require(max(rates[change:]) <= 1e-6, f"Oscillation at {label}")
            require(sum(int(r['limit_feedback']) for r in after) == 1, f"Feedback at {label}")
            data['peakZoom'] = (min if sign < 0 else max)(float(r['zoom']) for r in after)
        result[label] = data
    require(sum(int(r['limit_feedback']) for r in rows) == 2, "Extra haptic")
    for name in ('panCoast','coastNorth'):
        speed = [hypot(float(r['east_rad_s']),float(r['north_rad_s'])) for r in groups[name]]
        require(len(speed)>10 and speed[0]>.01 and all(a>b for a,b in zip(speed,speed[1:])), name)
    # A second check between consecutive rendered frames. A 100× lens
    # has 100× the speed at a given fractional change. Report both errors.
    errors, fractional = [], []
    for a,b in zip(rows,rows[1:]):
        dt = (int(b['camera_us'])-int(a['camera_us']))*1e-6
        require(0 < dt < .05, 'Check frame times')
        change = float(b['zoom'])-float(a['zoom'])
        integral = dt*(float(a['zoom_per_s'])+float(b['zoom_per_s']))/2
        z = float(a['zoom'])
        if maximum > 10 and b['phase'] == 'catch':
            # Lens pickup is exponential braking with a 12.82 ms time
            # constant. A trapezoid undersamples the first 16.7 ms at 60 Hz.
            rate = float(a['zoom_per_s']) / z
            integral = z * expm1(-rate * expm1(-78*dt)/78)
            expected_rate = rate * exp(-78*dt)
            require(abs(change-integral)/z < .00001, 'Catch position')
            require(abs(float(b['zoom_per_s'])/float(b['zoom'])-expected_rate) < .0002,
                    'Catch velocity')
        errors.append(abs(change-integral))
        fractional.append(errors[-1] / z)
    result['maxIntegratedZoomError'] = round(max(errors),7)
    result['maxFractionalError'] = round(max(fractional),7)
    if maximum > 10:
        require(max(fractional)<.0005, "Unexpected position step")
    else:
        require(max(errors)<.01, "Unexpected position step")
    return result


def uikit_limits(rows, maximum=6.35):
    """Read only the pinch sequences from drive-touch.py's limits route."""
    require(rows and all(r['phase'] == 'touch' for r in rows), 'Use a UIKit gesture trace')
    segments = [list(g) for n, g in groupby(rows, key=lambda r: r['fingers']) if n == '2']
    require(len(segments) == (5 if maximum > 10 else 3), 'Incomplete GLOBE_GESTURES=limits')
    intervals = []
    extrema = []
    for i, segment in enumerate(segments):
        direction = -1 if i == 0 else 1
        # Finger contact can precede the first UIKit movement. Include the
        # interval into that movement and every draw up to release.
        start = next((i for i, r in enumerate(segment) if r['input_us']), None)
        require(start is not None, 'No movement after contact')
        values = [float(r['zoom']) for r in segment[max(start-1, 0):]]
        require(len(values) > 15, 'Incomplete pinch')
        require(all((b-a)*direction > 0 for a,b in zip(values,values[1:])),
                'Stalled or reversed after UIKit motion started')
        intervals.append(len(values)-1)
        extrema.append(values[-1])
    require(extrema[0] < .87 < extrema[-2] < maximum < extrema[-1], 'Missing overtravel')
    impacts = [float(r['zoom']) for r in rows if r['limit_feedback'] == '1']
    require(len(impacts) == 2 and impacts[0] < .87 and impacts[1] > maximum, 'Limit impacts')
    for row in rows:
        if not row['event']:
            continue
        for field in ('zoom','zoom_per_s'):
            require(row['pre_'+field] == row['post_'+field], 'Jump at contact or release')
        for field in ('pan_rate_jump','tilt_rate_jump'):
            require(float(row[field]) < 1e-6, 'Speed changed at contact or release')
    moves = [r for r in rows if r['input_us']]
    require(all(r['submitted_us'] for r in moves), 'Movement had no commit')
    delays = [(int(r['submitted_us'])-int(r['input_us']))/1000 for r in moves]
    return dict(movingIntervals=intervals, zoomBeforeLift=extrema, limitImpacts=impacts,
                motionSamples=len(moves), worstReceiptToCommitMS=max(delays))


def plot(rows, report, output, model, maximum=6.35):
    width, height = 760, 1640
    svg = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">',
        '<title>Zoom and speed through both limits and the free coast</title>',
        '<rect width="100%" height="100%" rx="28" fill="#080e18"/>',
        '<g font-family="-apple-system, BlinkMacSystemFont, system-ui, sans-serif" font-variant-numeric="tabular-nums">',
    ]
    def text(x,y,s,size=22,color='#b9c6d6',weight=450,anchor='start'):
        svg.append(f'<text x="{x}" y="{y}" font-size="{size}" font-weight="{weight}" text-anchor="{anchor}" fill="{color}">{s}</text>')
    def line(x,y,x2,y2,c,dash=''):
        d = f' stroke-dasharray="{dash}"' if dash else ''
        svg.append(f'<path d="M{x} {y} L{x2} {y2}" fill="none" stroke="{c}" stroke-width="1.6"{d}/>')
    green, orange, white = '#4ce9d5','#ffbd76','#f2f6fc'
    text(38,56,"Pinch and release",39,white,720)
    text(719,56,escape(model),23,anchor='end')
    text(38,97,"Zoom  ×",23,green,650)
    text(191,97,"Speed  ×/s",23,orange,650)
    text(719,97,"Time from lift",21,anchor='end')
    left, right = 141,720
    def x(t):
        return left+(t+.5)/1.5*(right-left)
    for i,(_, lift,_,title,edge,_) in enumerate(studies(maximum)):
        h = 132+i*482
        info = report[title]
        label = title if edge is None else f"{title}  ·  {edge:.2f}×"
        line(38,h,right,h,'#29394a')
        text(38,h+47,label,31,white,650)
        t0 = int(next(r['camera_us'] for r in rows if r['event']==lift))
        # The contact changes before the first post-lift frame advances.
        previous = max(int(r['camera_us']) for r in rows if int(r['camera_us']) < t0)
        window = [((int(r['camera_us'])-previous)/1e6,r) for r in rows
                  if -500001 <= int(r['camera_us'])-previous <= 1000001]
        text(38,h+86,f"Speed at lift   {info['speedBefore']:+.3f}  →  {info['speedAfter']:+.3f} ×/s",23)
        for j, (field,col) in enumerate([('zoom', green), ('zoom_per_s',orange)]):
            top = h+116+146*j
            values=[float(r[field]) for t,r in window]
            mark = edge if j==0 else 0
            extent = values if mark is None else values+[mark]
            a,b=min(extent),max(extent)
            gap = max(.01,(b-a)*.06)
            def y(v):
                return top+116*(b+gap-v)/(b-a+2*gap)
            for value in (a,b):
                text(122,y(value)+7,f"{value:.2f}",21,col,560,'end')
                line(left,y(value),right,y(value),'#1c2a39')
            if mark is not None:
                line(left,y(mark),right,y(mark),'#687a8f','6 6')
            points=" ".join(f"{x(t):.2f},{y(float(r[field])):.2f}" for t,r in window)
            svg.append(f'<polyline points="{points}" fill="none" stroke="{col}" stroke-width="4" stroke-linejoin="round" stroke-linecap="round"/>')
            mid=float(next(r[field] for t,r in window if t==0))
            svg.append(f'<circle cx="{x(0)}" cy="{y(mid)}" r="6" fill="{col}"/>')
        line(x(0),h+109,x(0),h+392,'#d9e3ed','3 6')
        for value,label in ((-.5,"−0.5 s"),(0,"Lift"),(.5,"+0.5 s"),(1,"+1 s")):
            text(x(value),h+425,label,21,white if value==0 else '#91a8bd',520,'end' if value==1 else 'middle')
    text(38,height-29,"Each curve uses the recorded frames, without smoothing.",20)
    output.write_text('\n'.join(svg+['</g></svg>'])+'\n')


if __name__ == '__main__':
    parser = ArgumentParser(description=__doc__)
    parser.add_argument('csv', type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--plot', type=Path)
    mode.add_argument('--uikit-limits', action='store_true', help='check drive-touch.py limits gestures')
    args=parser.parse_args()
    with open_text(args.csv) as raw:
        rows=list(csv.DictReader(raw))
    try:
        with open_text(companion(args.csv)) as metadata:
            info = json.load(metadata)
    except FileNotFoundError:
        info = {}
    maximum = info.get('maximumZoom', 6.35)  # older traces
    report = uikit_limits(rows, maximum) if args.uikit_limits else analyze(rows, maximum)
    if args.plot:
        plot(rows, report, args.plot, info.get('deviceModel', info.get('environment', '')), maximum)
    print(json.dumps(report,indent=2))
