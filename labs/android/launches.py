#!/usr/bin/env python3
"""Repeat a cold start of the sample game and compare the first settled sheet."""
import argparse
import json
from pathlib import Path
import subprocess as sp
import sys

from PIL import Image, ImageDraw

from checks import need, values
from parity import MEDIA, ROOT, fixtures, same_fixture, verify_pair


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sim')
    parser.add_argument('--android')
    parser.add_argument('--count', type=int, default=10)
    parser.add_argument('--read', action='store_true')
    args = parser.parse_args()
    if not (args.read or (args.sim and args.android)) or not 1 <= args.count <= 30:
        parser.error('Choose both devices or --read, and 1 to 30 launches')
    root = MEDIA/'validation/first-layout'
    spec = next(case for case in fixtures() if case['id']=='week')
    summary = []
    seen = {'ios': set(), 'android': set()}
    cols = min(args.count, 2)
    sheet = Image.new('RGB', (cols*560, ((args.count+cols-1)//cols)*678), '#10151b')
    draw = ImageDraw.Draw(sheet)
    for i in range(args.count):
        path = root/f'launch-{i+1:02}'
        if not args.read:
            sp.run([sys.executable, ROOT/'labs/android/parity.py', '--only', 'week', '--out', path,
                    '--android', args.android, '--sim', args.sim], check=True)
        case = path/'target/week'
        need(same_fixture(spec, json.loads((case/'spec.json').read_text())), 'Stale cold launch')
        diff = json.loads((case/'android-diff.json').read_text())
        verify_pair(case, spec, diff)
        record = dict(run=i+1, anchors=diff['anchorMaxPoints'], mae=diff['whole']['mae'])
        for name in seen:
            pid = int((case/(name+'.pid')).read_text())
            need(pid not in seen[name], 'Expected a fresh process')
            seen[name].add(pid)
            log = json.loads((case/(name+'.json')).read_text())
            need(len(values(log['events'],'anchors')[0])==16, 'Missing roster')
            height, = values(log['events'],'weekHeight')
            record[name] = dict(pid=pid, sheetHeight=height)
        summary.append(record)
        x, y = (i%cols)*560, (i//cols)*678
        draw.text((x+8, y+5), f"Launch {i+1}   ·   Metal {record['ios']['sheetHeight']:g} pt"
                  f"   /   Vulkan {record['android']['sheetHeight']:g} pt", fill='#57e3d6', font_size=17)
        with Image.open(case/'android-pair.png') as pair:
            sheet.paste(pair.resize((558,644), Image.Resampling.LANCZOS), (x, y+30))
    (root/'launches.json').write_text(json.dumps(summary, indent=2))
    sheet.save(root/'launches.png')
    print(f'{len(summary)} paired cold launches with five rows and both full rosters in {root}')


if __name__ == '__main__':
    main()
