#!/usr/bin/env python3
"""Compare the original Swift and NDK deformation matrices on the two devices."""
from camera import IOS, ROOT, LAB, run
import argparse
import json
import os
from pathlib import Path
import numpy as np

CLIPS='wave point rain snow heat cheer gauge wait oops dance shuffle welcome landing'.split()
MOVES='welcome lean measure hug snow bump spin peek slip nudge'.split()


def compare(root,names,other):
    a,b=[np.fromfile(root/(name+'.f32'),dtype='<f4') for name in ['swift',other]]
    if a.size!=b.size or not np.isfinite(a).all() or not np.isfinite(b).all():
        raise ValueError(f'Invalid sample values or counts {a.size} vs {b.size}')
    rows=[('model/'+name,121) for name in names]+[('clip/'+key,242) for key in CLIPS]
    rows.extend(('interact/'+key,242 if key=='nudge' else 363) for key in MOVES)
    cursor=0
    gauge=None
    report={}
    for key,count in rows:
        start=cursor
        maximum=0.
        worst=0
        for tick in range(count):
            joints=int(a[cursor])
            prop=int(a[cursor+6])
            if key=='model/snowGauge':gauge=joints
            if not (1<=joints<=60 and joints==b[cursor] and prop==b[cursor+6] and prop in (0,1)):
                raise ValueError(f'Inconsistent rig or prop at {key} sample {tick}')
            end=cursor+20+joints*16+(24+16*gauge if prop else 0)
            peak=float(np.abs(a[cursor:end]-b[cursor:end]).max())
            if peak>maximum:maximum,worst=peak,tick
            cursor=end
        report[key]=dict(samples=count,values=end-start,joints=joints,
                         max_error=maximum,mean_error=float(np.abs(a[start:end]-b[start:end]).mean()),
                         worst_tick=worst)
    if cursor!=a.size:raise ValueError('Expected complete pose streams')
    (root/(other+'-errors.json')).write_text(json.dumps(report,indent=2))
    top=sorted(report.items(),key=lambda row:-row[1]['max_error'])
    print(sum(n for _,n in rows),'poses',cursor,'floats')
    for k,v in top[:6]:print(k,v)
    if top[0][1]['max_error']>.00015:
        raise ValueError('Joint transform or material control mismatch')


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sim')
    parser.add_argument('--android')
    parser.add_argument('--read',action='store_true')
    args=parser.parse_args()
    path=Path(os.environ['GLOBE_MEDIA'])/'rig'
    path.mkdir(parents=True,exist_ok=True)
    tools=Path(os.environ['GLOBE_TOOLS'])
    build=tools/'rig'
    build.mkdir(parents=True,exist_ok=True)
    data=ROOT/'app/assets/cast'
    names=sorted(p.stem for p in data.glob('*.cast'))
    if len(names)!=22:raise ValueError('Expected all 22 packages')
    other='android' if args.android else 'host'
    if not args.read:
        math=build/'GlobeMath.swift'
        math.write_text((IOS/'GlobeMath.swift').read_text().split('#if os(iOS)')[0])
        exe=build/'rig-reference'
        swift=['xcrun','swiftc','-O','-parse-as-library']
        if args.sim:
            sdk=run('xcrun','--sdk','iphonesimulator','--show-sdk-path').decode().strip()
            swift.extend(['-sdk',sdk,'-target','arm64-apple-ios17.0-simulator'])
        files='Mesh Pose Motion Animation Grip Choreography Interaction'.split()
        run(*swift,math,*[IOS/('Cast'+item+'.swift') for item in files],LAB/'rig_trace.swift','-o',exe)
        prefix=['xcrun','simctl','spawn',args.sim] if args.sim else []
        (path/'swift.f32').write_bytes(run(*prefix,exe,data,*names))
        native=tools/('test-'+(args.android or 'host'))/'rig-trace'
        if args.android:
            adb=['adb','-s',args.android]
            if run(*adb,'shell','getprop','ro.kernel.qemu').strip()!=b'1':
                raise ValueError('Choose the dedicated emulator')
            remote='/data/local/tmp/snowfall-tests'
            run(*adb,'shell','mkdir','-p',remote+'/cast')
            run(*adb,'push',native,remote+'/rig-trace')
            run(*adb,'shell','chmod','700',remote+'/rig-trace')
            run(*adb,'push',*[data/(name+'.cast') for name in names],remote+'/cast/')
            stream=run(*adb,'exec-out',remote+'/rig-trace',remote,*names)
        else:
            stream=run(native,data.parent,*names)
        (path/(other+'.f32')).write_bytes(stream)
    compare(path,names,other)


if __name__=='__main__':
    main()
