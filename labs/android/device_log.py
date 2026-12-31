"""Scope Android log reads to one process lifetime without clearing logcat."""
import re


def text(value):
    return (value.decode() if isinstance(value,bytes) else value).strip()


def before_launch(adb):
    # Android recycles PIDs. Capture the device's own wall clock immediately
    # before starting the app. A decimal point distinguishes time from a
    # line count in logcat -T.
    stamp=text(adb('shell','date','+%s.%N'))
    if not re.fullmatch(r'\d{9,}\.\d{1,9}',stamp):
        raise ValueError('Missing Android log timestamp')
    return stamp


def running_since(adb,pid):
    # The ordinary sample verifier attaches to an already running process.
    # ps rounds elapsed time down to seconds, so include the start second.
    now=int(before_launch(adb).split('.')[0])
    age=text(adb('shell','ps','-p',str(pid),'-o','ELAPSED='))
    match=re.fullmatch(r'(?:(\d+)-)?(?:(\d+):)?(\d+):(\d+)',age)
    if not match:
        raise ValueError('Missing Android process age')
    days,hours,minutes,seconds=[int(v or 0) for v in match.groups()]
    start=now-86400*days-3600*hours-60*minutes-seconds-1
    return f'{start}.000000000'


def read(adb,pid,since,*options):
    return adb('logcat','-d','-T',since,'--pid='+str(pid),*options)
