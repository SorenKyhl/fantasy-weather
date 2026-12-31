#!/usr/bin/env python3
"""Compare every duel tick using the app's Swift and C++ camera paths."""
import argparse
import json
import math
import os
from pathlib import Path

import numpy as np

from camera import CPP, IOS, LAB, draw_curves, native_trace, read_traces, run, swift_compiler
from parity import MEDIA, catalog, fixtures

COLUMNS = ('t nx ny nz rx ry rz elevation distance roll x y eyeX eyeY eyeZ '
           'leftHeight rightHeight leftCut rightCut alpha pulse guide labels dots fade '
           'bars event exit settled resistant coasting returning').split()


def script(hz):
    # Reuse the exact requests that also have paired full-resolution captures.
    pairs={}
    for spec in fixtures():
        key=spec['id']
        if key in ('lake','pacific','team','day-gain','rain-aid','tie'):
            data=next(c[1] for c in spec['commands'] if c[0]=='focusPair')
            pairs[key]=dict(data,animate=key!='tie')
    ticks=[dict(t=i/hz) for i in range(16*hz+1)]
    def at(t,**operation):
        ticks[round(t*hz)].update(operation)
    def stroke(t,duration,path,cancel=False):
        n=round(duration*hz)
        for i in range(n+1):
            x,y,span,count,angle=path(i/n)
            at(t+i/hz,touch=[x,y,span,count,angle,False])
        at(t+(n+1)/hz,touch=[x,y,0,0,0,cancel])

    at(0,pair='pacific')
    at(.22,pair='lake')              # interrupt mid-flight
    at(2.1,pair='team')              # stationary handoff of labels
    stroke(3.8,.42,lambda u:(201,640-505*u,0,1,0))
    stroke(5.1,.38,lambda u:(196,200+478*u,0,1,0),cancel=True)
    # The segment pulses above both cities. Reverse finger ordering once.
    stroke(6.5,.45,lambda u:(204,429,103+72*u,2,.53*u+(math.pi if u>.5 else 0)))
    at(7.8,size=[360,800])
    at(8.2,size=[402,874])
    stroke(8.6,.44,lambda u:(202,430,160-84*u,2,-.08*u))
    at(10.3,pair='day-gain')
    at(12.1,back=True)
    at(13.6,pair='rain-aid',reduced=True)
    at(14.2,back=True,reduced=True)
    at(14.9,pair='tie')
    at(15.25,back=True)
    return dict(cities=catalog(),pairs=pairs,ticks=ticks)


def reference(out, simulator):
    # Only the data types above the UIKit and weather layers are required.
    parts=[('GlobeMath','#if os(iOS)'),('TouchSurface','final class TouchSurface:'),
           ('GlobeNavigation','struct CityAnchor'),('CityWeather','struct WeatherStudy')]
    sources=[]
    for name,boundary in parts:
        source=(IOS/(name+'.swift')).read_text()
        if boundary not in source:
            raise ValueError(f'Update Swift source boundary for {name}')
        trimmed=out/(name+'.swift')
        trimmed.write_text(source.split(boundary,1)[0])
        sources.append(trimmed)
    sources.extend(IOS/(name+'.swift') for name in
                   ('BarWeek','GlobeCamera','CityBars','DuelCamera','DuelSession','DuelLabels','DuelFlight'))
    exe=out/'duel-swift'
    run(*swift_compiler(simulator),*sources,LAB/'duel_trace.swift','-o',exe)
    return ['xcrun','simctl','spawn',simulator,exe] if simulator else [exe]


def compare(path,other):
    ticks=json.loads((path/'input.json').read_text())['ticks']
    times=np.array([tick['t'] for tick in ticks])
    a,b=read_traces(path,other,COLUMNS,times)
    errors=np.abs(a-b)
    worst=dict(zip(COLUMNS,errors.max(axis=0).tolist()))
    flags=COLUMNS.index('bars')
    if not np.array_equal(a[:,flags:],b[:,flags:]):
        raise ValueError('Duel event or state differs on a display tick')
    if errors[:,1:flags].max()>2e-4:
        name=max(worst,key=worst.get)
        index=int(errors[:,COLUMNS.index(name)].argmax())
        raise ValueError(f'Duel {name} diverged at tick {index} by {worst[name]}')
    def col(name):
        return b[:,COLUMNS.index(name)]
    event=col('event')
    changed=event!=0
    dismissal=np.flatnonzero(col('exit'))
    if (event[changed].tolist()!=[1,1,-1,1,-1,1,-1,1,-1] or len(dismissal)!=1 or
            not 8.6<times[dismissal[0]]<9.1 or col('returning')[dismissal[0]]!=1 or
            not col('resistant').any() or not col('coasting').any() or
            np.count_nonzero(col('fade')==-1)!=2 or col('fade').max()<.9 or
            col('roll').max()<.04 or col('roll').min()>-.02 or
            col('alpha').max()!=1 or np.ptp(col('pulse'))<1.9 or col('guide').max()!=1):
        raise ValueError('Missing duel flight, resistance, dismissal, pulse or fade')
    events=[dict(tick=int(i),seconds=float(b[i,0]),state='settled' if event[i]>0 else 'cleared')
            for i in np.flatnonzero(changed)]
    report=dict(samples=len(a),max_error=worst,events=events,
                pinch_exit=int(dismissal[0]),
                scope='Scripted motion only. Frame rate requires a phone.')
    (path/(other+'-errors.json')).write_text(json.dumps(report,indent=2)+'\n')
    print(other,path.name,len(a),'ticks',len(events),'events, max error',max(worst.values()))
    draw_curves(path,other,a,b,heading='Duel camera',ticks=(0,4,8,12,16),
                axes=[(8,'Distance in Earth radii',1,''),(7,'Elevation',180/math.pi,'°'),
                      (9,'Roll',180/math.pi,'°'),(19,'Segment opacity',100,'%'),
                      (20,'Segment pulse',1,''),(22,'Label opacity',100,'%')],
                dots=(8,changed),dot_note='Pairs settle and clear on the same ticks.',
                highlight=(13.6,14.43),highlight_note='Reduce Motion fades the new view in and back out.')


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--sim')
    ap.add_argument('--android')
    ap.add_argument('--out',type=Path,default=MEDIA/'duel-motion')
    args=ap.parse_args()
    out=args.out.resolve()
    out.mkdir(parents=True,exist_ok=True)
    ref=reference(out,args.sim)
    deps=Path(os.environ.get('GLOBE_DEPS',Path.home()/'Library/Android/fantasy/deps'))
    flags=['-I',deps/'json-3.12.0/single_include']
    if not args.android:
        flags+=['-I/opt/homebrew/include']
    files=[CPP/(name+'.cpp') for name in ('camera','cities','layout','duel')]
    replay=native_trace(out,args.android,'duel',*flags,*files,LAB/'duel_trace.cpp')
    other='android' if args.android else 'host'
    for hz in (60,120):
        path=out/str(hz)
        path.mkdir(exist_ok=True)
        data=path/'input.json'
        data.write_text(json.dumps(script(hz),allow_nan=False))
        (path/'swift.csv').write_bytes(run(*ref,data))
        (path/(other+'.csv')).write_bytes(replay(data))
        compare(path,other)


if __name__=='__main__':
    main()
