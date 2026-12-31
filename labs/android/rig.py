#!/usr/bin/env python3
"""Compare the original Swift and NDK deformation matrices on the two devices."""
from camera import IOS, ROOT, LAB, run, swift_compiler
from cues import RIVAL_AVATARS, RIVAL_BEATS, hits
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
        if name in ('titleBeat','titleSet'):
            times.update(range(0,2*duration+1,2))
        if name.startswith(('duelShake','rivalShake')):
            times.update(range(2*288,2*619+1,2))
        times.update([-10,2*duration+300,4*duration+3])
        for tick in [0,cue['still'],duration,*cue['impacts']]:
            times.update((2*tick-1,2*tick,2*tick+1))
        for model in (cities if cue['rig']=='city' else [cue['rig']]):
            rows.append(dict(model=model,cue=name,times=sorted(times),duration=duration,
                             loop=cue['loop'],still=cue['still'],impacts=cue['impacts']))
    return rows


def rival_plan(book):
    """Exercise both default and explicit bindings, including equal-length wrong beats."""
    commands=[]
    results=[]
    def add(command,result=None):
        commands.append(command)
        results.append(result)

    for left in RIVAL_AVATARS:
        model=left.lower()+'Avatar'
        for beat in RIVAL_BEATS:
            cue='duel'+beat+left
            default=dict(model=model,cue=cue)
            events=[['castHit',hits(book,cue,'rivals',reduced)[0]] for reduced in (False,True)]
            add(default,[cue,model,book[cue]['propCue'],book[cue]['prop'],events])
            for right in RIVAL_AVATARS:
                prop=right.lower()+'Avatar'
                partner='rival'+beat+right
                pair=dict(default,prop=prop,propCue=partner)
                for role in RIVAL_AVATARS:
                    for action in RIVAL_BEATS:
                        track='rival'+action+role
                        result=[cue,model,partner,prop,events] if track==partner else None
                        add(dict(pair,propCue=track),result)
                add(dict(default,prop=prop))
                add(dict(default,propCue=partner))
                add(dict(pair,propCue='duel'+beat+right))
                add(dict(pair,cue='rival'+beat+left))
                add(dict(pair,model='boltAvatar' if model=='bearAvatar' else 'bearAvatar'))
    # Neither valid timing nor exact rig names grant a general override.
    for model,cue in [('mascot','stamp'),('snowGauge','titleBeat'),('cityBuffalo','drop'),
                      ('mascot','bigColdHero'),('bearAvatar','pickedBear')]:
        add(dict(model=model,cue=cue,prop='yetiAvatar',propCue='rivalFlexYeti'))
    return commands,results


def compare_rivals(root,other,plan,expected):
    actual=json.loads((root/(other+'-rivals.json')).read_text())
    if len(actual)!=len(plan):
        raise ValueError('Incomplete rivalry results')
    for command,observed,required in zip(plan,actual,expected):
        if observed!=required:
            raise ValueError(f'Wrong rivalry binding for {command}: {observed} vs {required}')
    rejected=actual.count(None)
    print(other,len(actual)-rejected,'accepted rivalry bindings and',rejected,'rejections')


def check_grips(root,other,points):
    # Each role was sampled independently. Cross them only for the geometry
    # check. The production channel follows the catalog's binding rules.
    left,right=points
    if len(left)!=8 or set(left)!=set(right):
        raise ValueError('Incomplete rivalry hand coverage')
    pairs={}
    for l,a in sorted(left.items()):
        for r,b in sorted(right.items()):
            if a.shape!=(332,3) or b.shape!=a.shape:
                raise ValueError('Missing grip ticks')
            gaps=np.linalg.norm(a-b,axis=1)
            pairs[l+'/'+r]=dict(max_gap=float(gaps.max()),tick=int(gaps.argmax())+288)
    worst=max(pairs,key=lambda k:pairs[k]['max_gap'])
    reach=max(max(p[:,0].max() for p in left.values()),max(-p[:,0].min() for p in right.values()))
    summary=dict(pairs=pairs,maximum=float(pairs[worst]['max_gap']),overreach=float(reach),
                 worst=worst,ticks=[288,619],scope='Independent sampled skins. Frame rate requires a phone.')
    (root/(other+'-grips.json')).write_text(json.dumps(summary,indent=2)+'\n')
    print(other,len(pairs),'grip combinations, worst',worst,pairs[worst],'overreach',float(reach))
    if summary['maximum']>=.0025 or reach>=.0015:
        raise ValueError('Rivalry hand contact outside the Studio limits')


def compare_cues(root,cases,other):
    reference,native=[np.fromfile(root/(name+'.f32'),dtype='<f4') for name in ['swift',other]]
    if (reference.size!=native.size or not np.isfinite(reference).all() or
            not np.isfinite(native).all()):
        raise ValueError('Invalid cue stream lengths or non-finite values')
    cursor=0
    report={}
    total=0
    hands=[({},{}),({},{})]
    for case in cases:
        key=case['model']+'/'+case['cue']
        count=len(case['times'])+2
        if cursor>=reference.size:
            raise ValueError(f'No sample for {key}')
        bones=int(reference[cursor])
        if not 1<=bones<=60:
            raise ValueError('Unexpected cue joint count')
        shake=case['cue'].startswith(('duelShake','rivalShake'))
        width=20+16*bones+(4 if shake else 0)
        end=cursor+count*width
        a,b=(stream[cursor:end].reshape(count,width) for stream in (reference,native))
        for side,matrix in enumerate((a,b)):
            if case['cue'] in ('titleBeat','titleSet'):
                # The reader's reduced still must equal the held pose,
                # including the material channels and zero light.
                held=matrix[case['times'].index(2*case['duration'])]
                if not np.array_equal(held,matrix[-1]):
                    raise ValueError(f'Title still differs from the final pose on {key}')
            if shake:
                ticks=np.array(case['times'])
                hold=(ticks>=576)&(ticks<=1238)&(ticks%2==0)
                hand=matrix[:-2,-4:][hold]
                if not np.array_equal(ticks[hold],np.arange(576,1239,2)) or not np.allclose(hand[:,3],1):
                    raise ValueError(f'Missing grip vertices on {key}')
                role=int(case['cue'].startswith('rival'))
                hands[side][role][case['model']]=hand[:,:3]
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
    if any(name['cue'].startswith(('duelShake','rivalShake')) for name in cases):
        check_grips(root,'swift',hands[0])
        check_grips(root,other,hands[1])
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
    parser.add_argument('--sanitize',action='store_true',
                        help='Also run the host binary from tests.sh sanitize on this exact Swift schedule')
    args=parser.parse_args()
    path=Path(os.environ['GLOBE_MEDIA'])/'rig'
    path.mkdir(parents=True,exist_ok=True)
    tools=Path(os.environ['GLOBE_TOOLS'])
    build=tools/'rig'
    build.mkdir(parents=True,exist_ok=True)
    data=ROOT/'app/assets/cast'
    # Include catalog companions even before Dart exposes their standalone
    # enum values. Each package must be physically present on both devices.
    pieces=json.loads((data/'motion-catalog.json').read_text())['pieces']
    names=sorted(set(cast_models())|set(pieces))
    cues=path/'cues'
    cues.mkdir(exist_ok=True)
    cases=cue_schedule(data)
    plan=cues/'cases.json'
    requests,expected=rival_plan(json.loads((data/'motion-catalog.json').read_text())['cues'])
    rivals=cues/'rivals.json'
    other='android' if args.android else 'host'
    if not args.read:
        math=build/'GlobeMath.swift'
        math.write_text((IOS/'GlobeMath.swift').read_text().split('#if os(iOS)')[0])
        # Reuse the original skin weights and support calculation without
        # compiling Contacts.swift's separate command-line entry point.
        contact=build/'Sample.swift'
        original=(ROOT/'app/tool/cast/Contacts.swift').read_text()
        sample=original[original.index('struct Sample {'):original.index('struct Clearance {')]
        contact.write_text('import Foundation\nimport simd\n'+sample)
        exe=build/'rig-reference'
        swift=swift_compiler(args.sim)
        files='Mesh Pose Motion Animation Grip Choreography Interaction'.split()
        run(*swift,math,contact,*[IOS/('Cast'+item+'.swift') for item in files],
            ROOT/'app/tool/cast/studio/Take.swift',LAB/'rig_trace.swift','-o',exe)
        prefix=['xcrun','simctl','spawn',args.sim] if args.sim else []
        (path/'swift.f32').write_bytes(run(*prefix,exe,data,*names))
        plan.write_text(json.dumps(cases))
        rivals.write_text(json.dumps(requests))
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
            run(*adb,'push',rivals,remote+'/rivals.json')
            bindings=run(*adb,'exec-out',remote+'/rig-trace',remote,'--rivals',remote+'/rivals.json')
            stream=run(*adb,'exec-out',remote+'/rig-trace',remote,*names)
            cue_stream=run(*adb,'exec-out',remote+'/rig-trace',remote,'--cues',remote+'/cases.json')
        else:
            bindings=run(native,data.parent,'--rivals',rivals)
            stream=run(native,data.parent,*names)
            cue_stream=run(native,data.parent,'--cues',plan)
        (path/(other+'.f32')).write_bytes(stream)
        (cues/(other+'.f32')).write_bytes(cue_stream)
        (cues/(other+'-rivals.json')).write_bytes(bindings)
    if cases!=json.loads(plan.read_text()) or requests!=json.loads(rivals.read_text()):
        raise ValueError('Stale cue schedule')
    compare_rivals(cues,other,requests,expected)
    compare(path,names,other)
    compare_cues(cues,cases,other)
    if args.sanitize:
        binary=tools/'sanitize/rig-trace'
        env=dict(os.environ,UBSAN_OPTIONS='print_stacktrace=1:halt_on_error=1')
        (cues/'sanitized-rivals.json').write_bytes(run(binary,data.parent,'--rivals',rivals,env=env))
        compare_rivals(cues,'sanitized',requests,expected)
        (cues/'sanitized.f32').write_bytes(run(binary,data.parent,'--cues',plan,env=env))
        compare_cues(cues,cases,'sanitized')


if __name__=='__main__':
    main()
