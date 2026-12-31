#!/usr/bin/env python3
"""Compare display-tick camera traces, including both asymptotes and interruptions."""
import argparse
import json
import math
import os
from pathlib import Path
import subprocess as sp
import numpy as np
from PIL import Image,ImageDraw

ROOT=Path(__file__).resolve().parents[2]
IOS=ROOT/'app/ios/Runner'
CPP=ROOT/'app/android/app/src/main/cpp'
LAB=Path(__file__).resolve().parent
COLS='t yaw north logZoom tilt x y eyeX eyeY eyeZ yawSpeed northSpeed zoomSpeed tap'.split()


def gestures(hz):
    actions={}
    def put(t, op, *args):
        actions[round(t*hz)] = (op,*args,*(0 for _ in range(4-len(args))))
    def pinch(t,duration,ratio,x,y):
        put(t,'begin')
        count=round(duration*hz)
        for j in range(1,count+1):
            put(t+j/hz,'pinch',x,y,ratio**(1/count))
        put(t+(count+1)/hz,'end')
    put(.1,'begin')
    last=201,437
    for i in range(1,hz//2+1):
        p=201+85*math.sin(i*math.pi/hz),437-53*i/hz
        put(.1+i/hz,'pan',*last,*p)
        last=p
    put(.65,'end')
    pinch(1.25,.55,3.1,211,452)
    put(2.2,'double',192,432)
    put(2.58,'fly',34,-116,18)
    put(3.63,'tilt',0)
    put(4.2,'tilt',1)
    pinch(4.75,.8,35,201,437)
    pinch(7.6,1,1/550,201,437)
    put(10.5,'home')
    put(11.6,'offset',.03,-.11)
    put(12.1,'focus',42.9489,-78.7367,5.8)
    put(13.05,'resize',393,852)
    put(13.2,'offset',0,0)
    put(13.35,'back')
    put(14.3,'begin')
    for j in range(1,hz//5+1):
        put(14.3+j/hz,'pan',180,450,180-240/hz,450+120/hz)
    put(14.55,'cancel')
    put(15,'reduce',1)
    put(15.1,'fly',-20,179,2.2)
    put(15.2,'reduce',0)
    put(15.3,'fly',-21,-179,2.35)
    put(16.35,'rotation',1)
    for i in range(hz*23+1):
        yield ' '.join(map(str,[i/hz,*actions.get(i,('step',0,0,0,0))]))+'\n'


def run(*args,**kw):
    return sp.check_output([str(a) for a in args],**kw)


def swift(out, sim):
    # The Swift files also define UIKit-only types below the math structs.
    # Select the complete original structs verbatim, without their app glue.
    for name,marker in [('GlobeMath','#if os(iOS)'),('GlobeNavigation','struct CityAnchor')]:
        code=(IOS/(name+'.swift')).read_text().split(marker)[0]
        (out/(name+'.swift')).write_text(code)
    args=['xcrun','swiftc','-O','-parse-as-library']
    if sim:
        sdk=run('xcrun','--sdk','iphonesimulator','--show-sdk-path').decode().strip()
        args+=['-sdk',sdk,'-target','arm64-apple-ios17.0-simulator']
    exe=out/'camera-reference'
    run(*args,out/'GlobeMath.swift',out/'GlobeNavigation.swift',IOS/'GlobeCamera.swift',
        LAB/'camera_trace.swift','-o',exe)
    if sim: return ['xcrun','simctl','spawn',sim,exe]
    return [exe]


def compare(path, other):
    a,b=[np.loadtxt(path/(key+'.csv'),delimiter=',') for key in ('swift',other)]
    if a.shape!=b.shape or not np.isfinite(a+b).all(): raise ValueError('Trace length or value mismatch')
    delta=np.abs(a-b)
    metrics=dict(zip(COLS,delta.max(axis=0).tolist()))
    metrics.update(samples=len(a),min_zoom=float(np.exp(b[:,3].min())),max_zoom=float(np.exp(b[:,3].max())),
                   taps=int(b[:,13].sum()))
    print(other,metrics,flush=True)
    (path/(other+'-errors.json')).write_text(json.dumps(metrics,indent=2))
    im=Image.new('RGB',(1200,710),'#07101a')
    draw=ImageDraw.Draw(im)
    draw.text((20,12),'iOS Swift / '+other+' C++     |     23 s scripted camera',font_size=21,fill='white')
    for j,(col,label) in enumerate([(1,'Yaw (rad)'),(2,'Latitude (rad)'),(3,'Log zoom'),(4,'Tilt (°)'),(6,'Y shift')]):
        y=55+j*130
        draw.text((18,y),f'{label}    max error {metrics[COLS[col]]:.6g}',fill='#bdccdd',font_size=15)
        lo,hi=np.min(a[:,col]),np.max(a[:,col])
        for data,stroke,width in [(a,'#f3f7ff',4),(b,'#00ceb8',2)]:
            points=[(20+1160*t/23,y+113-86*(v-lo)/max(hi-lo,1e-6)) for t,v in data[:,[0,col]]]
            draw.line(points,fill=stroke,width=width)
    im.save(path/(other+'-curves.png'))
    if not (.5<metrics['min_zoom']<.87 and 100<metrics['max_zoom']<155 and metrics['taps']==2):
        raise ValueError('Elastic extremes or haptic count missing')
    if np.max(delta[:,[1,2,3,5,6,7,8,9]])>2e-4 or metrics['tilt']>.01 or metrics['tap']!=0 or delta[:,10:13].max()>.01:
        raise ValueError('Camera curves diverge')


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--sim')
    ap.add_argument('--android')
    ap.add_argument('--out',type=Path,default=Path.home()/'orchestrate/fantasy-weather/media/android/camera')
    args=ap.parse_args()
    out=args.out.resolve()
    out.mkdir(exist_ok=True,parents=True)
    ref=swift(out,args.sim)
    exe=out/'camera-cpp'
    other='android' if args.android else 'host'
    compiler=['clang++']
    if args.android:
        adb=['adb','-s',args.android]
        if run(*adb,'shell','getprop','ro.kernel.qemu').strip()!=b'1':
            raise ValueError('Choose the dedicated emulator')
        compiler=[Path(os.environ['ANDROID_HOME'])/'ndk/28.2.13676358/toolchains/llvm/prebuilt/darwin-x86_64/bin/aarch64-linux-android28-clang++','-static-libstdc++']
    run(*compiler,'-std=c++20','-O2','-ffp-contract=off','-I',CPP,CPP/'camera.cpp',LAB/'camera_trace.cpp','-o',exe)
    if args.android:
        remote='/data/local/tmp/fantasy-camera'
        run(*adb,'push',exe,remote)
        run(*adb,'shell','chmod','755',remote)
    for hz in (60,120):
        p=out/str(hz)
        p.mkdir(exist_ok=True)
        script=p/'gestures.txt'
        script.write_text(''.join(gestures(hz)))
        (p/'swift.csv').write_bytes(run(*ref,script))
        if args.android:
            run(*adb,'push',script,remote+'.txt')
            raw=run(*adb,'exec-out',remote,remote+'.txt')
        else:
            raw=run(exe,script)
        (p/(other+'.csv')).write_bytes(raw)
        compare(p,other)


if __name__=='__main__':
    main()
