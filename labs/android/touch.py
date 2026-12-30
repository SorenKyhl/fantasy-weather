"""System-dispatched gestures for the paired lab, restricted to its own view.

The only system UI action allowed here is cancel on a verified share sheet.
There is no target selection, permission handling, account or network access.
"""
import json
import os
from pathlib import Path
import re
import time

from PIL import Image
import io


def checkpoint(read, reply, until, kind, tag):
    def events():
        result = [json.loads(line) for line in read().splitlines() if line.startswith('{')]
        end = next((i for i, r in enumerate(result) if r.get('type') == kind and r.get('args') == tag), None)
        if end is not None:
            return result[:end+1]
        if failed := reply():
            if 'error' in failed:
                raise RuntimeError(failed['error'])
        return None
    return until(events, f'No {kind} for {tag}', 33)


def gesture(tag, events):
    # Canonical points on the 402 x 874 layout, independent of the platform.
    if tag in ('pick','game-pick'):
        items = next(r['args'] for r in reversed(events) if r['type'] == 'anchors')
        key = 'seattle' if tag == 'game-pick' else 'bangor'
        c = next(c for c in items if c['id'] == key and c['visible'])
        return 'tap', (round(c['x']), round(c['y'] + 5))
    if tag == 'controls':
        return 'tap', (201, 406)
    if tag == 'inset':
        return 'swipe', (108, 658, 270, 658)
    if tag == 'drag':
        return 'swipe', (108, 320, 270, 320)
    if tag == 'explore':
        return 'swipe', (146, 445, 232, 484)
    if tag == 'elevate':
        return 'swipe', (176, 498, 176, 360)
    if tag in ('spring', 'exit', 'pinch'):
        return 'pinch', (201, 430, 70, {'spring': .75, 'exit': .48, 'pinch': 1.8}[tag])
    raise ValueError('Unsupported test gesture: ' + tag)


def ios_actions(spec, folder, sim, pid, data, ctl, run, until):
    socket = Path(os.environ['GLOBE_TOOLS'])/'idb.sock'
    def ui(action, *args):
        return run('idb', '--companion', socket, 'ui', action, '--udid', sim, *args)
    def elements():
        ax = json.loads(ui('describe-all', '--json'))
        if not isinstance(ax, list) or any(r.get('type') in ('Alert','SystemDialog') for r in ax):
            raise RuntimeError('Unexpected simulator UI. No input sent.')
        return ax
    def event(kind, tag):
        def output():
            p = data/'earth-result.json'
            return json.loads(p.read_text()) if p.exists() else None
        return checkpoint(lambda:(data/'earth-events.jsonl').read_text(), output, until, kind, tag)
    for command in spec['commands']:
        if command[0] == 'touch':
            tag = command[1]
            trace = event('awaitInput', tag)
            kind, points = gesture(tag, trace)
            ax = elements()
            if not ax or ax[0].get('pid') != pid or ax[0].get('type') != 'Application':
                raise RuntimeError('Study not in foreground. No input sent.')
            if kind == 'pinch':
                x,y,r,scale = points
                ui('pinch','--duration',.65,'--radius',r,x,y,scale)
            elif kind == 'swipe':
                ui('swipe','--duration',.6,*points)
            else:
                ui('tap',*points)
            (data/'earth-input.txt').write_text(tag)
        if command[0] == 'shareResult':
            event('chooser',command[1])
            time.sleep(1.4)
            ctl('io','screenshot',folder/'ios.png',stderr=-3)
            ax = elements()
            close = [r for r in ax if r.get('AXLabel') == 'Close' and r.get('type') == 'Button']
            labels = [r.get('AXLabel') or '' for r in ax]
            if (len(close) != 1 or
                    not any('Fantasy Snowfall' in label or label == 'Copy' for label in labels)):
                raise RuntimeError('Verify the iOS share sheet. No input sent.')
            frame = close[0]['frame']
            x = round(frame['x']+frame['width']/2)
            y = round(frame['y']+frame['height']/2)
            if not 320 <= x <= 396 or not 35 <= y <= 810:
                raise RuntimeError('Unexpected share sheet button bounds. No input sent.')
            ui('tap',x,y)


def android_actions(spec, folder, app, adb, local, until):
    def event(kind, tag):
        def output():
            raw = local('cat','code_cache/earth-result.json')
            return json.loads(raw) if raw.startswith(b'{') else None
        return checkpoint(lambda:local('cat','code_cache/earth-events.jsonl').decode(),
                          output, until, kind, tag)
    def focused():
        windows = adb('shell','dumpsys','window').decode()
        focus = re.findall(r'mCurrentFocus=Window\{[^\n}]*? u\d+ (\S+?)\}',windows)
        return focus[0] if len(focus)==1 else ''
    for command in spec['commands']:
        if command[0] == 'touch':
            tag = command[1]
            trace = event('awaitInput',tag)
            kind,points = gesture(tag,trace)
            if focused() not in (app+'/'+app+'.MainActivity', app+'/.MainActivity'):
                raise RuntimeError('Study not in foreground. No input sent.')
            if kind == 'pinch':
                x,y,r,scale = points
                adb('shell','CLASSPATH=/data/local/tmp/snowfall-tests/gesture.jar',
                    'app_process','/system/bin','Pinch',3*x,3*y,3*r,scale,650)
            else:
                duration = (600,) if kind == 'swipe' else ()
                adb('shell','input',kind,*(3*v for v in points),*duration)
            adb('shell','-T','run-as',app,'sh','-c',"'cat > code_cache/earth-input.txt'",
                input=tag.encode())
        if command[0] == 'shareResult':
            event('chooser',command[1])
            time.sleep(1.4)
            png = adb('exec-out','screencap','-p')
            Image.open(io.BytesIO(png)).verify()
            (folder/'android.png').write_bytes(png)
            current = focused()
            if (current.split('/')[0] not in ('android','com.android.intentresolver') or
                    not current.endswith('ChooserActivity')):
                raise RuntimeError('Verify Android share sheet. No input sent.')
            adb('shell','input','keyevent','BACK')
