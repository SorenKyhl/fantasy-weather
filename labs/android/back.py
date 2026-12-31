#!/usr/bin/env python3
"""Exercise the real Flutter PopScope on a dedicated arm64 AOSP emulator."""
import argparse
from contextlib import contextmanager
from io import BytesIO
import json
import os
from pathlib import Path
import re
import signal
import subprocess as sp
import time

from PIL import Image, ImageDraw, ImageFont

import device_log
from proof import APP, back_source

PACKAGE='com.mcmackmedia.fantasysnowfall.backstudy'
ACTIVITY=PACKAGE+'/com.mcmackmedia.fantasysnowfall.MainActivity'
GESTURES='com.android.internal.systemui.navbar.gestural'
PAGES=('rules','welcome','lobby','draft')


def check(ok,message):
    if not ok:
        raise ValueError(message)


def tap_events(rows):
    return [json.loads(line.removeprefix('BACK_TAP ')) for line in rows if line.startswith('BACK_TAP ')]


def verify(page,rows,cancel=False):
    taps=tap_events(rows)
    stages=[s.split()[-1] for s in rows if s.startswith('BACK_STAGE ')]
    paused='BACK_LIFECYCLE paused' in rows
    if cancel:
        check(not taps and not stages and not paused,'Cancelled swipe triggered an action')
        return
    step=page=='rules'
    expected=dict(page=page,control='system.back',closed='step' if step else 'app')
    check(taps==[expected],f'Unexpected Back on {page}: {taps}')
    check(stages==(['welcome'] if step else []),'Wrong page after Back')
    check(paused!=step,'Expected only the root task to leave the foreground')
    if paused:
        first=next(i for i,s in enumerate(rows) if s.startswith('BACK_TAP '))
        check(first<rows.index('BACK_LIFECYCLE paused'),'Late Back event')


def until(read,reason,seconds=10):
    end=time.monotonic()+seconds
    while time.monotonic()<end:
        value=read()
        if value:
            return value
        time.sleep(.12)
    raise TimeoutError(reason)


class Study:
    def __init__(self,serial):
        check(re.fullmatch(r'emulator-\d+',serial),'Emulator serial required')
        self.serial=serial
        check(self.shell('getprop','ro.kernel.qemu')=='1','Use a dedicated emulator')
        self.home=Path(os.environ['GLOBE_MEDIA'])/'back'/serial
        self.build=back_source()

    def adb(self,*args,required=True):
        return sp.run(['adb','-s',self.serial,*args],capture_output=True,check=required,timeout=20).stdout

    def shell(self,*args,**options):
        return self.adb('shell',*args,**options).decode().strip()

    def current(self):
        return self.shell('pidof',PACKAGE,required=False)

    def focus(self):
        window=self.shell('dumpsys','window')
        found=re.findall(r'mCurrentFocus=Window\{[^\n}]*? u\d+ (\S+?)\}',window)
        return found[0] if len(found)==1 else ''

    def focused(self):
        check(self.focus()==ACTIVITY,'Study lost focus. No input sent.')

    def mode(self):
        return self.shell('cmd','overlay','lookup','android','android:integer/config_navBarInteractionMode')

    @contextmanager
    def gesture_mode(self):
        # Only change the disabled stock AOSP overlay on a 3-button AVD.
        # Restore the original setting even when verification fails.
        check(self.mode()=='0' and '[ ] '+GESTURES in self.shell('cmd','overlay','list').splitlines(),
              'Expected the default AOSP three-button layout')
        try:
            self.shell('cmd','overlay','enable','--user','current',GESTURES)
            until(lambda:self.mode()=='2','Could not switch to gesture navigation')
            yield
        finally:
            self.shell('cmd','overlay','disable','--user','current',GESTURES)
            until(lambda:self.mode()=='0','Could not restore three-button mode')

    def run(self,page,method):
        folder=self.home/(page+'-'+method)
        folder.mkdir(exist_ok=True,parents=True)
        check(not self.current(),'An existing Back study is running')
        def launch():
            self.shell('am','start','-W','-a','android.intent.action.MAIN',
                       '-c','android.intent.category.LAUNCHER','-n',ACTIVITY,'--es','route','/'+page)
            saved=until(self.current,'No Back study PID')
            check(saved.isdecimal(),'Expected one app process')
            return saved
        since=device_log.before_launch(self.adb)
        pid=launch()
        (folder/'pid').write_text(pid)
        resumed=None

        def record():
            log=device_log.read(self.adb,pid,since,'-v','raw','-s','flutter:I','AndroidRuntime:E').decode(errors='replace')
            rows=[s for s in log.splitlines() if s.startswith('BACK_')]
            (folder/'events.log').write_text('\n'.join(rows)+'\n')
            check(not re.search(r'EXCEPTION|Unhandled Exception|FATAL|MissingPluginException',log),
                  'Study reported a Flutter or Android error')
            return rows

        def capture(name):
            self.focused()
            png=self.adb('exec-out','screencap','-p')
            self.focused()
            with Image.open(BytesIO(png)) as frame:
                frame.verify()
            (folder/(name+'.png')).write_bytes(png)
            return frame.size

        try:
            until(lambda:f'BACK_READY {page} {pid} {self.build}' in record(),'Expected current lab build',20)
            time.sleep(.65)
            width,height=capture('initial')
            self.focused()
            if method=='edge':
                y=height//2
                self.shell('; '.join(f'input motionevent {event} {x} {y}' for event,x in [
                    ('DOWN',1),('MOVE',width//16),('MOVE',width//8),('CANCEL',width//8)]))
                time.sleep(.75)
                verify(page,record(),cancel=True)
                capture('cancel')
                self.focused()
                self.shell('input','swipe','1',str(y),str(width*3//5),str(y),'340')
            else:
                self.shell('input','keyevent','KEYCODE_BACK')
            time.sleep(1)
            if page=='rules':
                capture('after')
            else:
                until(lambda:self.focus().startswith('com.android.launcher3/'),'Expected Android launcher')
            rows=record()
            if page!='rules':
                resumed=launch()
                (folder/'resumed.pid').write_text(resumed)
                time.sleep(1.1)
                capture('resumed')
                # Reopening the task must not deliver another Back event.
                check(tap_events(record())==tap_events(rows),'Back repeated on resume')
            return rows
        finally:
            current=self.current()
            if current and current in (pid,resumed):
                owner=self.shell('run-as',PACKAGE,'cat',f'/proc/{current}/cmdline',required=False)
                if owner.split('\0')[0]==PACKAGE:
                    self.shell('run-as',PACKAGE,'kill','-TERM',current)
                    until(lambda:not self.current(),'Waiting for saved Back PID to exit')

    def sheet(self,results):
        size=215
        font=ImageFont.truetype(str(APP/'assets/fonts/Nunito.ttf'),17)
        out=Image.new('RGB',(4*(size+12)+12,546*len(results)//4),'#0b141d')
        canvas=ImageDraw.Draw(out)
        for i,key in enumerate(results):
            x,y=12+(i%4)*(size+12),10+(i//4)*546
            canvas.text((x,y),key.replace('-', '   ·   ').title(),font=font,fill='#ffffff')
            with Image.open(self.home/key/'initial.png') as frame:
                frame.thumbnail((size,480))
                out.paste(frame,(x,y+30))
            canvas.text((x,y+510),'Back to '+('welcome' if key.startswith('rules') else 'launcher'),
                        font=font,fill='#3BE6D2')
        out.save(self.home/'back-sheet.png')


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--android',required=True)
    parser.add_argument('--gestures',action='store_true',help='Also enable and restore AOSP gesture navigation')
    args=parser.parse_args()
    def interrupt(*_):
        raise KeyboardInterrupt
    signal.signal(signal.SIGTERM,interrupt)
    study=Study(args.android)
    check(study.mode()=='0','Expected a three-button emulator')
    study.home.mkdir(exist_ok=True,parents=True)
    proof=study.home/'checked.json'
    proof.unlink(missing_ok=True)
    results={}
    failures=[]
    def collect(method):
        for page in PAGES:
            key=page+'-'+method
            rows=study.run(page,method)
            try:
                verify(page,rows)
                results[key]=tap_events(rows)[0]
                print(key,results[key],flush=True)
            except ValueError as error:
                failures.append(f'{key}: {error}')
    collect('button')
    if args.gestures:
        with study.gesture_mode():
            collect('edge')
    check(not failures,'\n'.join(failures))
    study.sheet(results)
    proof.write_text(json.dumps(dict(source=study.build,events=results,mode=study.mode()),indent=2))


if __name__=='__main__':
    main()
