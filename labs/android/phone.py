#!/usr/bin/env python3
"""Rehearse on the AVD or measure the composed game on an explicitly selected phone."""
import argparse
import base64
from collections import Counter
import csv
import datetime
import gzip
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import subprocess as sp
import time
import zlib

import device_log
import telemetry
from proof import phone_source

APP='com.mcmackmedia.fantasysnowfall'
LAB=APP+'.measurement'
ROUTES=('drag','fly','duel','rows','tabs','idle','lists','win','moment','celebrate')
TOOLS=Path(os.environ.get('GLOBE_TOOLS',Path.home()/'Library/Android/fantasy'))
MEDIA=Path(os.environ.get('GLOBE_MEDIA',Path.home()/'orchestrate/fantasy-weather/media/android'))


def layer_name(listing):
    # Newer SurfaceFlinger output encloses the layer name in RequestedLayerState.
    # The output layer belongs to this instance of Flutter, not the whole display.
    candidates=[]
    for row in listing.splitlines():
        name=row.strip().removeprefix('RequestedLayerState{').split(' parentId=')[0].rstrip('}')
        if LAB+'/'+APP+'.MainActivity' not in name or 'SurfaceView' not in name:
            continue
        if name.startswith(('Bounds for ', 'Background for ')):
            continue
        candidates.append(name)
    blast=[name for name in candidates if '(BLAST)' in name]
    return (blast or candidates)[0] if len(blast or candidates)==1 else None


def presentation_records(output):
    # FrameTracker.dumpStats gives desired, actual and ready. Zero and
    # INT64_MAX are unused or still-pending fences, not a display timestamp.
    lines=output.strip().splitlines()
    if not lines or not lines[0].isdigit():
        raise ValueError('SurfaceFlinger did not supply presentation records')
    period=int(lines[0])
    if period <= 0:
        raise ValueError('Invalid display refresh period')
    records={}
    for line in lines[1:]:
        if not line.strip():
            continue
        desired,present,ready=map(int,line.split())
        if 0 < present < (1<<63)-1:
            records[present]=(desired,present,ready,period)
    return records


def payload(log):
    failed=re.search(r'SNOW_FAILED (\S+)',log)
    if failed:
        raise ValueError('Measurement app reported '+failed[1])
    chunks=re.findall(r'SNOW_DATA (\d+)/(\d+) ([A-Za-z0-9=+/]+)', log)
    if not chunks:
        return None
    total=int(chunks[0][1])
    if len(chunks)<total:
        return None
    if [(int(i),int(n)) for i,n,_ in chunks]!=[(i,total) for i in range(total)]:
        raise ValueError('Truncated or unordered game report')
    packet=base64.b64decode(''.join(data for _,_,data in chunks),validate=True)
    try:
        return json.loads(gzip.decompress(packet))
    except (OSError, EOFError, zlib.error) as error:
        raise ValueError('Truncated or damaged game report') from error


def merge_presentations(records,last,recent):
    if not recent:
        return last
    if last and not last.intersection(recent):
        raise RuntimeError('Presentation history overran during the trace')
    # A refresh-rate switch can change the header between two polls.
    # Preserve the period first observed alongside each timestamp.
    for present,row in recent.items():
        records.setdefault(present,row)
    return set(recent)


def stats(values):
    data=sorted(values)
    def pick(q):
        return round(data[round((len(data)-1)*q)],3)
    return dict(count=len(data),p50=pick(.50),p95=pick(.95),p99=pick(.99),worst=pick(1))


def renderer_info(log):
    # Only metadata emitted by the native renderer in this process. The
    # system's display list can include names of unrelated devices.
    items=re.findall(r'^Vulkan (.+), (\d+)x(\d+), ASTC ([01]), SNORM wind ([01])$',log,re.M)
    sizes=[]
    for _,width,height,_,_ in items:
        pair=[int(width),int(height)]
        if not sizes or sizes[-1]!=pair:
            sizes.append(pair)
    if not items or len({(gpu,astc,wind) for gpu,_,_,astc,wind in items})!=1:
        raise ValueError('Missing or conflicting Vulkan device information')
    gpu,_,_,astc,wind=items[0]
    return dict(gpu=gpu,surfaceSizes=sizes,astc=astc=='1',signedWind=wind=='1')


def check_device_context(actual,device,manifest):
    # Compare with adb and aapt, independent of the Flutter channel. Exact
    # map equality rejects any extra properties, including device IDs.
    expected=dict(platform='android',os_version=device['androidVersion'],
                  device_model=device['model'],app_build=manifest['appBuild'],
                  app_version=manifest['appVersion']+'+'+manifest['appBuild'])
    if actual!=expected or not all(isinstance(s,str) and s for s in expected.values()):
        raise ValueError('Unexpected device context from fantasy_weather/device')


def check_tracker(results):
    keys={'early','events','signIn','problem','headers','repeatTap','native'}
    if not isinstance(results,dict) or set(results)!=keys or any(v is not True for v in results.values()):
        raise ValueError('Tracker or problem reporter did not preserve the Android device context')


def check_native(route,envelopes):
    """Check the app's real telemetry sink, downstream of the controller."""
    if not isinstance(envelopes,list):
        raise ValueError('Missing native event stream')
    records=[dict(type='telemetry',args=e) for e in envelopes]
    telemetry.validate(records,{},'android')
    groups={}
    for packet in envelopes:
        name=packet['event'][len(telemetry.PREFIX):]
        groups.setdefault(name,[]).append(packet['properties'])
    if route=='duel':
        duel=groups.get('duel',[])
        if ([e['phase'] for e in duel]!=['enter','settled','exit','cleared'] or
            len({(e['left_id'],e['right_id']) for e in duel})!=1):
            raise ValueError('Duel did not reach the tracker with the same pair through all four phases')
    if route in ('drag','fly'):
        focus=[e for e in groups.get('flight',[]) if e['source']=='focus']
        cities=1 if route=='drag' else 3
        if ([e['phase'] for e in focus]!=['start','finish']*cities or
            len({e['city_id'] for e in focus})!=cities or
            any(a['city_id']!=b['city_id'] for a,b in zip(focus[::2],focus[1::2]))):
            raise ValueError('Missing or mismatched focus events in the tracker')
    if route in ('drag','fly','rows'):
        edges=[e['active'] for e in groups.get('sheet_active',[])]
        if not edges or edges!=[True,False]*(len(edges)//2):
            raise ValueError('Missing, duplicated or unmatched sheet transitions in the tracker')
    if route in ('moment','celebrate'):
        cast=groups.get('cast',[])
        places=[c for c in cast if c['action']=='place' and c['phase']=='start']
        # A pick can be cleared or switch to idle before the take ends.
        # Only decoded placements carry a cue on finish or cancellation.
        played=Counter(c.get('cue') for c in cast
                       if c['action']=='place' and c['phase'] in ('finish','cancel'))
        expected=(Counter(drop=2,pickSmall=1,pickGreat=1) if route=='moment'
                  else Counter(lineUp=8,cheerBig=1))
        if (len(places)!=sum(expected.values()) or played!=expected or
            any(c['phase']=='reject' for c in cast)):
            raise ValueError('Missing, rejected or undecoded native placement in game moment')
    return {key:len(rows) for key,rows in groups.items()}


def check_moments(route,events):
    if not isinstance(events,list) or not all(isinstance(e,dict) for e in events):
        raise ValueError('Missing game moment trace')

    def hit(cue,slot,ms):
        return dict(event='client.moment.hit',cue=cue,slot=slot,index=0,ms=ms,reduced=False)

    if route=='moment':
        # The real pick route plays two stages, with the toy first in each.
        if len(events)!=8:
            raise ValueError('Expected two complete pick moments')
        for offset,cue,ms in [(0,'pickSmall',215),(4,'pickGreat',440)]:
            start,toy,answer,end=events[offset:offset+4]
            if (start!=dict(event='client.moment.started',cue=cue) or
                toy!=hit('drop','toy',220) or answer!=hit(cue,'hero',ms) or
                end.get('event')!='client.moment.finished' or end.get('shown') is not True or
                end.get('how')!='ended' or end.get('hits')!=2):
                raise ValueError(f'Incomplete {cue} or incorrect contact order')
    else:
        # The mascot can hit between any two toys. Require eight distinct
        # city slots, even when they arrive on the same render submission.
        hero=hit('cheerBig','hero',700)
        toys=[e for e in events[1:] if e!=hero]
        if (len(events)!=10 or events[0]!=dict(event='client.moment.started',cue='cheerBig') or
            len(toys)!=8 or any(not isinstance(e.get('slot'),str) or
                               not e['slot'].startswith('toy-') or e!=hit('lineUp',e['slot'],140)
                               for e in toys) or len({e['slot'] for e in toys})!=8):
            raise ValueError('Draft needs one mascot contact and eight distinct city contacts')


def check_route(route,seen):
    # A dropped tap can still produce a perfectly complete timing report.
    # Check what the actual screen and platform view observed.
    tabs=['week','cities','league','week']
    passed={
        'idle':seen.get('tabs')==['week'] and seen.get('cities')==0 and
               seen.get('pairs')==[] and seen.get('sheetMotions')==0,
        'drag':seen.get('cities')==1 and seen.get('sheetMotions',0)>=4,
        'fly':seen.get('cities')==3 and seen.get('sheetMotions',0)>=6,
        'rows':seen.get('detents')==['short','tall','short','tall','full'],
        'duel':seen.get('pairs')==['settled','cleared'],
        'tabs':seen.get('tabs')==tabs,
        'lists':seen.get('tabs')==tabs and seen.get('scrolled')==['cities','league'],
        'win':seen.get('results')==2,
        'moment':seen.get('tabs')==['week'],
        'celebrate':seen.get('tabs')==['week'],
    }
    if not passed.get(route):
        raise ValueError(f'Scripted {route} did not reach its targets. Check frames.json observed events.')
    if route in ('moment','celebrate'):
        check_moments(route,seen.get('moments'))


def finish(root,run,route,records,emulator):
    report=run['report']
    native=report.get('globe')
    if (not native or report.get('route')!=route or not report.get('scripted') or
        report.get('flutter',{}).get('frames',-1)<(0 if route=='idle' else 1) or native['durationSeconds']!=16 or
        native['warmupSeconds']!=1.5 or not native.get('manual') or
        not native['totals']['submitted']):
        raise ValueError('Missing route or native measurement')
    if ('emulator' in native['environment'].lower())!=emulator:
        raise ValueError('App and adb disagree about device class')
    check_route(route,run.get('observed',{}))
    counts=check_native(route,run.get('nativeEvents'))
    # Dart starts the native probe at the start of measure(). Use the same
    # monotonic time base, and bound analysis to the requested 16 s window.
    start=run['clockStartUs']*1000+1_500_000_000
    end=start+16_000_000_000
    if not records or run['clockEndUs']*1000<end-100_000_000:
        raise ValueError('Incomplete measurement')
    if not (min(records)<start<end<=max(records)+500_000_000):
        raise ValueError('Incomplete presentation trace or incompatible device clock')
    times=[n for n in sorted(records) if start<=n<end]
    if len(times)<2:
        raise ValueError('No displayed frames in the measurement window')
    with (root/'surface.csv').open('w',newline='') as f:
        out=csv.writer(f)
        out.writerow(['desiredNs','actualNs','readyNs','observedRefreshPeriodNs'])
        out.writerows(records[n] for n in times)
    summary={'route':route,'emulator':emulator,'source':phone_source(),'targetsVerified':True,
             'nativeEventCounts':counts}
    if emulator:
        summary['scope']='Route and collection checks only. Frame rate requires a phone.'
    else:
        gaps=[(b-a)/1e6 for a,b in zip(times,times[1:])]
        summary.update(scope='Composed Flutter surface including the globe and overlays',
                       durationSeconds=16,displayedFrames=len(times),
                       displayedFramesPerSecond=len(times)/16,intervalMS=stats(gaps),
                       displayPeriodsNs=sorted({records[n][3] for n in times}))
    (root/'summary.json').write_text(json.dumps(summary,indent=2))
    return summary


class Device:
    def __init__(self,serial,emulator):
        self.tools=['adb','-s',serial]
        self.emulator=emulator
        if self.call('get-state').strip()!='device':
            raise RuntimeError('A connected, already authorized test device is required')
        virtual=(self.prop('ro.kernel.qemu')=='1' or self.prop('ro.boot.qemu')=='1'
                 or self.prop('ro.hardware') in ('ranchu','goldfish')
                 or serial.startswith('emulator-'))
        if emulator!=virtual:
            raise RuntimeError('Device class does not match the requested test')
        if 'arm64-v8a' not in self.prop('ro.product.cpu.abilist'):
            raise RuntimeError('The lab release is built for arm64')
        self.info={'model':self.prop('ro.product.model'), 'api':self.prop('ro.build.version.sdk'),
                   'androidVersion':self.prop('ro.build.version.release'), 'emulator':emulator,
                   'screen':re.findall(r'(\d+x\d+)',self.call('shell','wm','size')),
                   'density':re.findall(r'density: (\d+)',self.call('shell','wm','density'))}

    def call(self,*args):
        return sp.check_output([*self.tools,*map(str,args)],text=True,timeout=30,errors='replace')

    def prop(self,key):
        return self.call('shell','getprop',key).strip()

    def process(self):
        status=sp.run([*self.tools,'shell','pidof',LAB],capture_output=True,text=True,timeout=5)
        if status.returncode==1 and not status.stdout.strip() and not status.stderr.strip():
            return None
        status.check_returncode()
        return int(status.stdout)

    def condition(self):
        battery=self.call('shell','dumpsys','battery')
        thermal=self.call('shell','dumpsys','thermalservice')
        return dict(battery=dict(re.findall(r'^\s*(level|temperature|status): (\d+)\s*$',battery,re.M)),
                    thermal=re.findall(r'Thermal Status: (\d+)',thermal),
                    brightness=self.call('shell','settings','get','system','screen_brightness').strip(),
                    brightnessMode=self.call('shell','settings','get','system','screen_brightness_mode').strip(),
                    powerSave=self.call('shell','settings','get','global','low_power').strip())

    def install(self,apk):
        if self.process() is not None:
            raise RuntimeError('An earlier measurement is still running')
        # Read the actual manifest. Never reinstall or replace a game build.
        aapt=Path(os.environ['ANDROID_HOME'])/'build-tools/36.0.0/aapt'
        manifest=sp.check_output([aapt,'dump','badging',apk],text=True)
        if not manifest.startswith("package: name='"+LAB+"' ") or 'application-debuggable' in manifest:
            raise RuntimeError('Expected the isolated, non-debuggable measurement APK')
        version=re.search(r"versionCode='(\d+)' versionName='([^']+)'",manifest.splitlines()[0])
        if not version:
            raise RuntimeError('Missing APK build information')
        if 'Success' not in self.call('install','-r',apk):
            raise RuntimeError('The device did not install the measurement app')
        return dict(appVersion=version[2],appBuild=version[1])

    def run(self,root,route,info):
        if self.process() is not None:
            raise RuntimeError('A previous measurement is still active')
        root.mkdir(parents=True,exist_ok=False)
        before=self.condition()
        since=device_log.before_launch(self.call)
        self.call('shell','am','start','-W','-n',LAB+'/'+APP+'.MainActivity')
        pid=self.process()
        if not pid:
            raise RuntimeError('Measurement app did not start')
        (root/'pid').write_text(str(pid))
        records={}
        deadline=time.monotonic()+65
        layer=None
        last=None
        ready=False
        data=None
        while time.monotonic()<deadline:
            tick=time.monotonic()
            # Only read this PID. Never clear logcat or a surface history.
            log=device_log.read(self.call,pid,since,'-v','raw','-s','flutter:I','Snowfall:I','AndroidRuntime:E')
            if 'FATAL EXCEPTION' in log or 'Unhandled Exception' in log or 'VUID-' in log:
                raise RuntimeError('Application or renderer error in route')
            ready=ready or f'SNOW_READY {route} {pid}' in log
            if ready and not layer:
                layer=layer_name(self.call('shell','dumpsys','SurfaceFlinger','--list'))
            if layer:
                recent=presentation_records(self.call('shell','dumpsys','SurfaceFlinger',
                                                       '--latency',shlex.quote(layer)))
                last=merge_presentations(records,last,recent)
            data=payload(log)
            if data:
                break
            if self.process()!=pid:
                raise RuntimeError('Measurement app exited without a report')
            time.sleep(max(0,.32-(time.monotonic()-tick)))
        if not ready or not data:
            raise RuntimeError('Timed out awaiting the local release measurement')
        (root/'frames.json').write_text(json.dumps(data,indent=2))
        (root/'device.json').write_text(json.dumps(dict(**self.info,**info,renderer=renderer_info(log),
              before=before,after=self.condition(),surface=layer),indent=2))
        until=time.monotonic()+10
        while self.process()==pid and time.monotonic()<until:
            time.sleep(.25)
        if self.process() is not None:
            raise RuntimeError('The test app did not exit')
        check_device_context(data.get('device'),self.info,info)
        check_tracker(data.get('contextChecks'))
        return finish(root,data,route,records,self.emulator)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    mode=parser.add_mutually_exclusive_group(required=True)
    mode.add_argument('--phone',metavar='SERIAL',help='Only for a supplied, authorized Android test phone')
    mode.add_argument('--emulator',metavar='SERIAL',help='Collector rehearsal only')
    parser.add_argument('--route',choices=ROUTES,required=True)
    parser.add_argument('--repetitions',type=int,choices=range(1,11))
    args=parser.parse_args()
    route=args.route
    count=args.repetitions or (1 if args.emulator else 3)
    model='rehearsal' if args.emulator else 'phone'
    stamp=datetime.datetime.now().strftime('%Y%m%d-%H%M%S')
    base=MEDIA/model/route/stamp
    apk=TOOLS/'routes'/(route+'.apk')
    seal=apk.with_suffix('.source')
    digest=hashlib.sha256(apk.read_bytes()).hexdigest() if apk.exists() else None
    if not digest or not seal.exists() or seal.read_text().split()!=[phone_source(),digest]:
        parser.error(f'Build this revision first with bash labs/android/build-phone.sh {route}')
    device=Device(args.emulator or args.phone,bool(args.emulator))
    info={'apkSHA256':digest,**device.install(apk)}
    print('Local results',base,flush=True)
    for i in range(count):
        result=device.run(base/str(i+1),route,info)
        print(json.dumps(result),flush=True)


if __name__=='__main__':
    main()
