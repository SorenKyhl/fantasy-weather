#!/usr/bin/env python3
"""Feed the Metal and Vulkan pacing policies the same synthetic costs and movement."""
import argparse
import json
import os
from pathlib import Path

import numpy as np

from camera import IOS, LAB, native_trace, run, swift_compiler


FIELDS='request active pressure tier compact fading sky ground viewport'.split()


def script():
    # Each row represents one callback. Times and GPU costs are inputs,
    # independent of how fast the simulator or emulator happens to execute.
    tick=0
    def segment(count,*,moving=1,sheet=0,heat=0,save=0,maximum=120,mode='automatic',
                week=0,lens=1,zoom=None,duel=0,ms=4,hz=0):
        nonlocal tick
        for _ in range(count):
            yield f'{tick/120:.9f} {moving} {sheet} {heat} {save} {maximum} {mode} {week} {lens} {zoom or lens} {duel} {ms} {hz}\n'
            tick+=1
    # Cold windows, lingering pressure, sky and ground trials, cool down.
    yield from segment(112,ms=8)
    yield from segment(320,ms=11)
    yield from segment(540,ms=7)
    yield from segment(140,moving=0)
    yield from segment(130,moving=0,sheet=1,heat=1)
    yield from segment(640,heat=2,ms=8.5)
    yield from segment(1000,heat=2,ms=13)
    yield from segment(63,heat=2,ms=12.5)
    yield from segment(1,heat=2,ms=12.5)
    yield from segment(260,heat=2,ms=11)
    yield from segment(80,heat=3)
    yield from segment(100,heat=4)
    yield from segment(160,heat=6,moving=0)
    yield from segment(5600)
    # Late completions, quality reversals, lens thresholds, duel zoom.
    yield from segment(160,ms=18,hz=60)
    yield from segment(34,mode='efficient')
    yield from segment(16,mode='full')
    yield from segment(126,mode='efficient')
    for zoom in (5.9,6.3,6.5,7,6.9,6.4,1):
        yield from segment(74,week=1,lens=zoom)
        yield from segment(90,week=1,lens=zoom,moving=0)
    for zoom in (8,19,4):
        yield from segment(78,week=1,lens=4,zoom=zoom,duel=1)
    yield from segment(126,save=1)
    yield from segment(130,save=1,moving=0)
    yield from segment(196,maximum=60)
    yield from segment(86,maximum=90)
    yield from segment(180,ms=0)
    # A short thermal edge must restart the entire cool interval. Exercise
    # duty changes, stale GPU work, missed submissions and broken sequences.
    yield from segment(2900)
    yield from segment(1,heat=1)
    yield from segment(3460)
    yield from segment(64,ms=7.5)
    yield from segment(48,ms=7.501)
    yield from segment(80)
    yield from segment(1,ms=-1)
    yield from segment(80)
    yield from segment(40,ms=0)
    yield from segment(72)
    yield from segment(128,hz=120)
    yield from segment(144)
    # Fixed lighting exposes the complete 4, 12, 36 and 60 second backoff.
    for seconds in (4,12,36,60):
        yield from segment(270,mode='full',ms=11)
        yield from segment(120*seconds,mode='full',ms=7.5)
    yield from segment(400,mode='full',ms=6)
    yield from segment(270,mode='full',ms=11)
    yield from segment(550,mode='full',ms=7.5)


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--sim')
    ap.add_argument('--android')
    base=Path(os.environ.get('GLOBE_MEDIA',Path.home()/'orchestrate/fantasy-weather/media/android'))
    ap.add_argument('--out',type=Path,default=base/'pacing')
    args=ap.parse_args()
    out=args.out.resolve()
    out.mkdir(exist_ok=True,parents=True)
    inputs=out/'inputs.txt'
    rows=list(script())
    inputs.write_text(''.join(rows))
    math=out/'GlobeMath.swift'
    math.write_text((IOS/math.name).read_text().split('#if os(iOS)')[0])
    ref=out/'pacing-reference'
    run(*swift_compiler(args.sim),math,IOS/'FramePacing.swift',LAB/'pacing_trace.swift','-o',ref)
    command=['xcrun','simctl','spawn',args.sim,ref] if args.sim else [ref]
    replay=native_trace(out,args.android,'pacing',LAB/'pacing_trace.cpp')
    other='android' if args.android else 'host'
    swift=out/'swift.csv'
    cpp=out/(other+'.csv')
    swift.write_bytes(run(*command,inputs))
    cpp.write_bytes(replay(inputs))
    a,b=[np.loadtxt(p,delimiter=',') for p in (swift,cpp)]
    if a.shape!=b.shape or a.shape!=(len(rows),len(FIELDS)) or not np.isfinite([a,b]).all():
        raise ValueError('Invalid pacing trace length or values')
    if set(a[:,0])!={15,20,30,60,120} or set(a[:,3])!={0,1,2} or any(len(set(c))<2 for c in a.T):
        raise ValueError('Trace omitted an expected decision')
    errors=np.abs(a-b)
    failed=np.where((errors[:,:6]>0).any(axis=1)|(errors[:,6:]>1e-6).any(axis=1))[0]
    report=dict(callbacks=len(rows),mismatches=len(failed),worst=dict(zip(FIELDS,errors.max(axis=0))),
                scope='Synthetic decisions only. Frame rate requires a real Android phone.')
    (out/(other+'.json')).write_text(json.dumps(report,indent=2)+'\n')
    print(report)
    if len(failed):
        i=failed[0]
        raise ValueError(f'First difference on line {i+1}, {rows[i].strip()}\nSwift {a[i]}\nC++ {b[i]}')


if __name__=='__main__':
    main()
