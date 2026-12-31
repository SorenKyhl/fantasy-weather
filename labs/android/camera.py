#!/usr/bin/env python3
"""Compare display-tick camera traces, including both asymptotes and interruptions."""
import argparse
import json
import math
import os
from pathlib import Path
import subprocess as sp
import numpy as np
from PIL import Image,ImageDraw,ImageFont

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


def swift_compiler(sim):
    # Select the simulator sysroot for both Swift and its Clang linker.
    args=['xcrun']
    if sim:
        args+=['--sdk','iphonesimulator']
    args+=['swiftc','-O','-parse-as-library']
    if sim:
        args+=['-target','arm64-apple-ios17.0-simulator']
    return args


def swift(out, sim):
    # The Swift files also define UIKit-only types below the math structs.
    # Select the complete original structs verbatim, without their app glue.
    for name,marker in [('GlobeMath','#if os(iOS)'),('GlobeNavigation','struct CityAnchor')]:
        code=(IOS/(name+'.swift')).read_text().split(marker)[0]
        (out/(name+'.swift')).write_text(code)
    args=swift_compiler(sim)
    exe=out/'camera-reference'
    run(*args,out/'GlobeMath.swift',out/'GlobeNavigation.swift',IOS/'GlobeCamera.swift',
        LAB/'camera_trace.swift','-o',exe)
    if sim: return ['xcrun','simctl','spawn',sim,exe]
    return [exe]


def draw_curves(path,other,a,b,*,heading,axes,ticks,highlight,highlight_note,
                dots,dot_note,exponential=None):
    # The wider Swift line remains visible under the C++ trace even at a perfect match.
    im=Image.new('RGB',(1120,1770),'#070e17')
    draw=ImageDraw.Draw(im)
    white,teal,muted,gold='#f5f8ff','#35e8d4','#acbfd3','#ffcc86'
    def label(x,y,text,size,fill=white,anchor='lm',bold=False):
        face='Nunito' if bold else 'Inter'
        font=ImageFont.truetype(str(ROOT/f'app/assets/fonts/{face}.ttf'),size)
        font.set_variation_by_axes([900 if bold else 550])
        draw.text((x,y),text,font=font,fill=fill,anchor=anchor)
    def horizontal(t):
        return 145+921*t/ticks[-1]
    hz=round((len(a)-1)/ticks[-1])
    label(43,59,heading,58,bold=True)
    label(1072,57,f'{hz} Hz input  ·  {len(b):,} samples',29,muted,'rm')
    for x,name,color,width in [(48,'iOS Swift',white,10),
                                (318,'Android C++' if other=='android' else 'Host C++',teal,5)]:
        draw.line((x,135,x+52,135),fill=color,width=width)
        label(x+70,134,name,30)
    label(1072,134,'Peak absolute difference',27,muted,'rm')
    for i,(col,name,scale,suffix) in enumerate(axes):
        y=202+i*227
        low,high=a[:,col].min(),a[:,col].max()
        def units(v):
            return np.exp(v) if col==exponential else v*scale
        error=np.abs(units(a[:,col])-units(b[:,col])).max()
        label(44,y,name,38,bold=True)
        label(1070,y,f'{error:.3g}{suffix}',29,muted,'rm')
        top,bottom=y+47,y+173
        for time in ticks:
            x=horizontal(time)
            draw.line((x,top,x,bottom),fill='#233242',width=2)
        for v,height in ((low,bottom),(high,top)):
            val=units(v)
            label(126,height,f'{val:.2f}{suffix}' if 0<abs(val)<1 else f'{val:.1f}{suffix}',
                  25,muted,'rm')
            draw.line((145,height,1066,height),fill='#253241',width=2)
        draw.rectangle((horizontal(highlight[0]),top,horizontal(highlight[1]),bottom),fill='#76553b')
        for data,stroke,width in [(a,white,10),(b,teal,5)]:
            points=[(horizontal(t),bottom-(bottom-top)*(v-low)/max(high-low,1e-6))
                    for t,v in data[:,[0,col]]]
            draw.line(points,fill=stroke,width=width,joint='curve')
        if col==dots[0]:
            for t,v in b[dots[1]][:,[0,col]]:
                x=horizontal(t)
                z=bottom-(bottom-top)*(v-low)/(high-low)
                draw.ellipse((x-10,z-10,x+10,z+10),fill=gold)
    for t in ticks:
        label(horizontal(t),1558,f'{t} s',26,muted,'mm')
    draw.ellipse((44,1610,64,1630),fill=gold)
    label(85,1620,dot_note,30)
    draw.rectangle((48,1660,60,1691),fill='#b38660')
    label(85,1676,highlight_note,30)
    label(44,1730,'Scripted input tests camera behavior. Frame rate needs a phone.',26,muted)
    im.save(path/(other+'-curves.png'))


def read_traces(path,other,columns,times):
    """Require both implementations to cover the input clock tick for tick."""
    times=np.asarray(times)
    if len(times)<2 or not np.isfinite(times).all() or np.any(np.diff(times)<=0):
        raise ValueError('Invalid scripted display clock')
    traces=[]
    for key in ('swift',other):
        samples=np.loadtxt(path/(key+'.csv'),delimiter=',')
        if samples.shape!=(len(times),len(columns)) or not np.isfinite(samples).all():
            raise ValueError(f'Missing or invalid {key} samples')
        if np.max(np.abs(samples[:,0]-times))>1e-9:
            raise ValueError(f'{key} samples differ from the scripted display clock')
        traces.append(samples)
    return traces


def compare(path, other):
    times=np.loadtxt(path/'gestures.txt',usecols=0,ndmin=1)
    a,b=read_traces(path,other,COLS,times)
    delta=np.abs(a-b)
    metrics=dict(zip(COLS,delta.max(axis=0).tolist()))
    taps=np.flatnonzero(b[:,13])
    metrics.update(samples=len(a),min_zoom=float(np.exp(b[:,3].min())),max_zoom=float(np.exp(b[:,3].max())),
                   taps=len(taps),haptic_ticks=taps.tolist())
    if not (.5<metrics['min_zoom']<.87 and 100<metrics['max_zoom']<155 and
            len(taps)==2 and np.all(b[taps,13]==1) and b[taps[0],3]>math.log(100)
            and b[taps[1],3]<math.log(.87)):
        raise ValueError('Elastic extremes or limit haptics missing')
    if np.max(delta[:,[1,2,3,5,6,7,8,9]])>2e-4 or metrics['tilt']>.01 or metrics['tap']!=0 or delta[:,10:13].max()>.01:
        raise ValueError('Camera curves diverge')
    print(other,metrics,flush=True)
    (path/(other+'-errors.json')).write_text(json.dumps(metrics,indent=2)+'\n')
    draw_curves(path,other,a,b,heading='Globe camera',ticks=(0,5,10,15,20,23),
                axes=[(1,'Yaw',180/math.pi,'°'),(2,'Latitude',180/math.pi,'°'),
                      (3,'Zoom  ·  log scale',1,'×'),(4,'Tilt',1,'°'),
                      (5,'Horizontal offset',100,'%'),(6,'Vertical offset',100,'%')],
                dots=(3,b[:,13]>0),dot_note='Both zoom limits request haptics on the same ticks.',
                exponential=3,highlight=(15,15.2),
                highlight_note='Reduce Motion is on for the flight at 15.1 seconds.')


def native_trace(out, android, name, *sources):
    """Compile the same C++ as the app and run a text trace on a dedicated AVD or host."""
    exe=out/(name+'-cpp')
    compiler=['clang++']
    if android:
        adb=['adb','-s',android]
        if run(*adb,'shell','getprop','ro.kernel.qemu').strip()!=b'1':
            raise ValueError('Choose the dedicated emulator')
        compiler=[Path(os.environ['ANDROID_HOME'])/'ndk/28.2.13676358/toolchains/llvm/prebuilt/darwin-x86_64/bin/aarch64-linux-android28-clang++','-static-libstdc++']
    run(*compiler,'-std=c++20','-O2','-ffp-contract=off','-I',CPP,*sources,'-o',exe)
    if not android:
        return lambda script:run(exe,script)
    remote='/data/local/tmp/fantasy-'+name
    run(*adb,'push',exe,remote)
    run(*adb,'shell','chmod','755',remote)
    def replay(script):
        run(*adb,'push',script,remote+'.txt')
        return run(*adb,'exec-out',remote,remote+'.txt')
    return replay


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--sim')
    ap.add_argument('--android')
    ap.add_argument('--out',type=Path,default=Path.home()/'orchestrate/fantasy-weather/media/android/camera')
    args=ap.parse_args()
    out=args.out.resolve()
    out.mkdir(exist_ok=True,parents=True)
    ref=swift(out,args.sim)
    replay=native_trace(out,args.android,'camera',CPP/'camera.cpp',LAB/'camera_trace.cpp')
    other='android' if args.android else 'host'
    for hz in (60,120):
        p=out/str(hz)
        p.mkdir(exist_ok=True)
        script=p/'gestures.txt'
        script.write_text(''.join(gestures(hz)))
        (p/'swift.csv').write_bytes(run(*ref,script))
        (p/(other+'.csv')).write_bytes(replay(script))
        compare(p,other)


if __name__=='__main__':
    main()
