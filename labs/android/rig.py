#!/usr/bin/env python3
"""Compare the original Swift and NDK deformation matrices on the two devices."""
from camera import IOS, ROOT, LAB, run, swift_compiler
from parity import cast_models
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
    rows=[('model/'+name,182 if name.startswith('city') else 121) for name in names]
    rows.extend(('clip/'+key,242) for key in CLIPS)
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


def cue_schedule(data):
    catalog=json.loads((data/'motion-catalog.json').read_text())
    cities=sorted(f.stem for f in data.glob('city*.cast'))
    rows=[]
    for name, cue in sorted(catalog['cues'].items()):
        # Include every authored impact, half a tick on both sides, held
        # poses, end clamping and a second cycle of every looping take.
        duration=cue['duration']
        times=set(range(0,2*duration,20))
        times.update([-10,2*duration+300,4*duration+3])
        for tick in [0,cue['still'],duration,*cue['impacts']]:
            times.update((2*tick-1,2*tick,2*tick+1))
        for model in (cities if cue['rig']=='city' else [cue['rig']]):
            rows.append(dict(model=model,cue=name,times=sorted(times),duration=duration,
                             loop=cue['loop'],still=cue['still'],impacts=cue['impacts']))
    return rows


def compare_cues(root,cases,other):
    reference,native=[np.fromfile(root/(name+'.f32'),dtype='<f4') for name in ['swift',other]]
    if (reference.size!=native.size or not np.isfinite(reference).all() or
            not np.isfinite(native).all()):
        raise ValueError('Invalid cue stream lengths or non-finite values')
    cursor=0
    report={}
    total=0
    for case in cases:
        key=case['model']+'/'+case['cue']
        count=len(case['times'])+2
        if cursor>=reference.size:
            raise ValueError(f'No sample for {key}')
        bones=int(reference[cursor])
        if not 1<=bones<=60:
            raise ValueError('Unexpected cue joint count')
        width=20+16*bones
        end=cursor+count*width
        a,b=(stream[cursor:end].reshape(count,width) for stream in (reference,native))
        for matrix in (a,b):
            if not np.all(matrix[:,0]==bones) or not np.all(matrix[:,6]==0):
                raise ValueError(f'Rig drift or unexpected legacy prop on {key}')
            if not np.all(matrix[-2:,4]==0) or not np.array_equal(matrix[-1],matrix[-2]):
                raise ValueError(f'Light or animation in reduced pose for {key}')
        error=np.abs(a-b)
        sample=int(error.max(axis=1).argmax())
        report[key]=dict(samples=count,joints=bones,max_error=float(error.max()),
                         mean_error=float(error.mean()),worst_sample=sample,
                         worst_tick=case['times'][sample]/2 if sample<count-2 else 'reduced')
        total+=count
        cursor=end
    if cursor!=reference.size or len(report)!=len(cases):
        raise ValueError('Unexpected cue samples or duplicate case')
    (root/(other+'-errors.json')).write_text(json.dumps(report,indent=2))
    worst=max(report,key=lambda k:report[k]['max_error'])
    print(len(cases),'cue/rig pairs',total,'poses',cursor,'values')
    print(worst,report[worst])
    if report[worst]['max_error']>.00015:
        raise ValueError('Cue deformation or material disagreement')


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
    names=sorted(cast_models())
    cues=path/'cues'
    cues.mkdir(exist_ok=True)
    cases=cue_schedule(data)
    plan=cues/'cases.json'
    other='android' if args.android else 'host'
    if not args.read:
        math=build/'GlobeMath.swift'
        math.write_text((IOS/'GlobeMath.swift').read_text().split('#if os(iOS)')[0])
        exe=build/'rig-reference'
        swift=swift_compiler(args.sim)
        files='Mesh Pose Motion Animation Grip Choreography Interaction'.split()
        run(*swift,math,*[IOS/('Cast'+item+'.swift') for item in files],
            ROOT/'app/tool/cast/studio/Take.swift',LAB/'rig_trace.swift','-o',exe)
        prefix=['xcrun','simctl','spawn',args.sim] if args.sim else []
        (path/'swift.f32').write_bytes(run(*prefix,exe,data,*names))
        plan.write_text(json.dumps(cases))
        (cues/'swift.f32').write_bytes(run(*prefix,exe,data,'--cues',plan))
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
            run(*adb,'push',data/'motion-catalog.json',*sorted(data.glob('motion-*.cue')),remote+'/cast/')
            run(*adb,'push',plan,remote+'/cases.json')
            stream=run(*adb,'exec-out',remote+'/rig-trace',remote,*names)
            cue_stream=run(*adb,'exec-out',remote+'/rig-trace',remote,'--cues',remote+'/cases.json')
        else:
            stream=run(native,data.parent,*names)
            cue_stream=run(native,data.parent,'--cues',plan)
        (path/(other+'.f32')).write_bytes(stream)
        (cues/(other+'.f32')).write_bytes(cue_stream)
    if cases!=json.loads(plan.read_text()):
        raise ValueError('Stale cue schedule')
    compare(path,names,other)
    compare_cues(cues,cases,other)


if __name__=='__main__':
    main()
