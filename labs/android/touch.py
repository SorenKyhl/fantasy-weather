"""System-dispatched gestures for the paired lab, restricted to its own view.

System actions are cancel on a verified share sheet and, in emulator-only
recovery tests, backgrounding and bringing back the same study activity.
The thermal test temporarily simulates heat only on an idle, dedicated AVD.
There is no target selection, permission handling, account or network access.
"""
import io
import json
import os
from pathlib import Path
import re
import subprocess as sp
import time

from PIL import Image

# A 650 ms pinch tests the immediate exit. In the animated game, hold
# through the return flight so both systems sample the restored camera at
# finger-up. The exact flight path is compared each tick in duel_motion.py.
PINCHES={'spring':(.75,650),'exit':(.48,650),'pinch':(1.8,650),'limit':(.55,650),
         'hold-exit':(.2,3600)}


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
    if tag == 'thermal-cycle':
        return 'thermal', ()
    if tag in ('pick','pick-again','game-pick'):
        items = next(r['args'] for r in reversed(events) if r['type'] == 'anchors')
        key = 'seattle' if tag == 'game-pick' else 'bangor'
        c = next(c for c in items if c['id'] == key and c['visible'])
        return 'tap', (round(c['x']), round(c['y'] + 5))
    if tag in ('empty','zoom-in'):
        # Open water, well clear of the North American roofs and OS edges.
        return ('double' if tag=='zoom-in' else 'tap'), (201, 626)
    if tag == 'controls':
        return 'tap', (201, 406)
    if tag == 'first-row':
        return 'tap', (201, 520)
    if tag == 'week-chip':
        return 'tap', (201, 78)
    if tag == 'previous-week':
        return 'tap', (201, 161)
    if tag == 'week-outside':
        return 'tap', (201, 430)
    if tag == 'toy':
        return 'tap', (201, 330)
    if tag in ('name-label','score-label','column'):
        return 'tap', {'name-label':(84,630),'score-label':(64,273),'column':(75,438)}[tag]
    if tag == 'inset':
        return 'swipe', (108, 658, 270, 658)
    if tag == 'drag':
        return 'swipe', (108, 320, 270, 320)
    if tag == 'explore':
        return 'swipe', (146, 445, 232, 484)
    if tag == 'elevate':
        return 'swipe', (176, 498, 176, 360)
    if tag in PINCHES:
        return 'pinch', (201,430,70,*PINCHES[tag])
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
            if kind == 'thermal':
                # Same channel barrier and hold. The iOS reference stays
                # nominal. No fake telemetry is sent on either side.
                time.sleep(3.2 if spec["id"]=="thermal-active" else 8)
            elif kind == 'pinch':
                x,y,r,scale,duration = points
                ui('pinch','--duration',duration/1000,'--radius',r,x,y,scale)
            elif kind == 'swipe':
                ui('swipe','--duration',.6,*points)
            elif kind == 'double':
                ui('multi-tap','--count',2,'--pause',.1,'--duration',.04,*points)
            else:
                ui('tap',*points)
            (data/'earth-input.txt').write_text(tag)
        if command[0] == 'shareResult':
            event('chooser',command[1])
            def ready():
                ax=elements()
                # In compact mode only the backdrop can appear in the
                # accessibility tree. Stay with this process and never tap
                # any activity, suggestion, or permission control.
                if not ax or ax[0].get('pid') != pid or ax[0].get('type') != 'Application':
                    return None
                if any(r.get('type') == 'Group' and r.get('AXLabel') == 'dismiss popup'
                       and r['frame']['y'] == 0 for r in ax):
                    return ax
                labels=[r.get('AXLabel') or '' for r in ax]
                if not any('106.9' in label and '104.6' in label for label in labels):
                    return None
                if not any(r.get('AXLabel')=='Copy' and r['frame']['y']>300 for r in ax):
                    return None
                return ax
            try:
                until(ready,'No iOS share sheet for the sample',14)
                time.sleep(1.25)
            finally:
                ctl('io','screenshot',folder/'ios.png',stderr=sp.DEVNULL)
            if not ready():
                raise RuntimeError('Share sheet is no longer visible. No input sent.')
            ui('tap',201,125)


def thermal_cycle(adb, check_focus, read_status, until, active=False):
    def status():
        state = adb('shell','dumpsys','thermalservice').decode().splitlines()
        return 'IsStatusOverride: false' in state and 'Thermal Status: 0' in state
    if adb('shell','getprop','ro.kernel.qemu').strip()!=b'1' or not status():
        raise RuntimeError('Thermal rehearsal needs a nominal emulator without overrides')
    check_focus()
    try:
        # Leave a full callback interval even on the polling fallback.
        # LIGHT and MODERATE together must produce only one transition.
        # The moving test takes a short critical excursion. Restore nominal
        # on receipt of the real thermal callback before the still fallback
        # has idled the display. A missed short edge fails this rehearsal.
        levels=((1,1),(4,3),(0,0)) if active else ((1,1),(2,1),(3,2),(4,3),(0,0))
        for raw,expected in levels:
            check_focus()
            adb('shell','cmd','thermalservice','override-status',str(raw))
            if not (active and raw==4):
                time.sleep(1.6)
            until(lambda:read_status()==expected,'Missing thermal class '+str(expected),3)
    finally:
        adb('shell','cmd','thermalservice','reset')
        until(status,'Emulator did not return to nominal thermal control',5)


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
    def check_focus():
        if focused() not in (app+'/'+app+'.MainActivity',app+'/.MainActivity'):
            raise RuntimeError('Study not in foreground. No input sent.')
    def foreground(tag):
        # Drive only the lab's own emulator, after the native failure event.
        # Waiting on the actual event avoids racing a slow device rebuild.
        if adb('shell','getprop','ro.kernel.qemu').strip()!=b'1' or spec['group']!='retry':
            raise RuntimeError('Emulator recovery study only')
        if tag=='return-foreground':
            def failed():
                records=local('cat','code_cache/earth-events.jsonl').decode().splitlines()
                return any(json.loads(row).get('type')=='telemetry' and
                           json.loads(row)['args']['event']=='client.globe.renderer_failed'
                           for row in records if row.startswith('{'))
            until(failed,'No renderer failure before resume',24)
        pid=(folder/'android.pid').read_text().strip().encode()
        check_focus()
        adb('shell','input','keyevent','HOME')
        until(lambda:focused().split('/')[0]=='com.android.launcher3','No emulator launcher',6)
        time.sleep(2.7) # Longer than the watchdog interval, with no visible surface.
        if focused().split('/')[0]!='com.android.launcher3':
            raise RuntimeError('Unexpected foreground window. Study stopped.')
        adb('shell','am','start','-W','--activity-single-top','-n',app+'/.MainActivity',
            '--ez','earth.study','true')
        check_focus()
        if adb('shell','pidof',app).strip()!=pid:
            raise RuntimeError('Process restarted during the foreground retry')
    for command in spec['commands']:
        if command[0] == 'touch':
            tag = command[1]
            trace = event('awaitInput',tag)
            if tag in ('return-foreground','pause-resume'):
                kind='lifecycle'
            else:
                kind,points = gesture(tag,trace)
            check_focus()
            if kind == 'lifecycle':
                foreground(tag)
            elif kind == 'thermal':
                if spec['group']!='tracking' or spec['id'] not in ('thermal-cycle','thermal-active'):
                    raise RuntimeError('Thermal override outside the study')
                def latest():
                    for row in reversed(local('cat','code_cache/earth-events.jsonl').decode().splitlines()):
                        if row.startswith('{'):
                            packet=json.loads(row)
                            if (packet.get('type')=='telemetry' and
                                    packet['args']['event']=='client.globe.thermal_changed'):
                                return packet['args']['properties']['to']
                thermal_cycle(adb,check_focus,latest,until,spec["id"]=="thermal-active")
            elif kind == 'pinch':
                x,y,r,scale,duration = points
                args = f'{3*x} {3*y} {3*r} {scale} {duration}'.encode()
                adb('shell','-T','run-as',app,'sh','-c',"'cat > code_cache/earth-pinch.txt'",
                    input=args)
                until(lambda:local('cat','code_cache/earth-pinch-result.txt')==args,
                      'Two-pointer input did not complete',6)
            elif kind == 'double':
                adb('shell','input','tap',*(3*v for v in points))
                check_focus()
                adb('shell','input','tap',*(3*v for v in points))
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
                    not current.endswith(('.ChooserActivity','.ChooserActivityLauncher'))):
                raise RuntimeError('Verify Android share sheet. No input sent.')
            adb('shell','input','keyevent','BACK')
