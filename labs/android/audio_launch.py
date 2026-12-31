#!/usr/bin/env python3
"""Check the real game's cold launch with another app holding media focus."""
import argparse
from contextlib import contextmanager
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess as sp
import time
import uuid

import device_log
from sample import APP, local_effects

PLAYER = 'dev.snowfall.playback'
PLUGIN = 'xyz.luan.audioplayers.'
OPEN = 'code_cache/feel-open.txt'
REPORT = 'code_cache/feel-launch.json'


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def method_trace(data, control):
    # API 36 streaming ART writes the method table *after* binary records.
    # An empty, truncated, sampled or unrelated trace cannot prove absence.
    _, sep, table = data.rpartition(b'*version\n')
    require(sep and table.endswith(b'*end\n') and b'\ndata-file-overflow=false\n' in table,
            'Missing, truncated or overflowing ART trace')
    rows = table.partition(b'\n*methods\n')[2].decode('utf-8').splitlines()
    methods = {cols[1]+'.'+cols[2] for row in rows if len(cols := row.split('\t')) >= 4}
    markers = {APP+'.MainActivity.configureFlutterEngine', PLUGIN+'AudioplayersPlugin.onAttachedToEngine',
               'io.flutter.embedding.android.FlutterActivity.onFlutterUiDisplayed'}
    require(markers <= methods, 'Missing engine setup, audio registration or first Flutter frame')
    audio = sorted(m for m in methods if m.startswith((
        'android.media.AudioManager', 'android.media.AudioAttributes', 'android.media.AudioFocus',
        'android.media.AudioTrack', 'android.media.SoundPool', 'android.media.MediaPlayer')))
    players = PLUGIN+'player.WrappedPlayer.<init>' in methods
    context = PLUGIN+'AudioplayersPlugin.globalMethodHandler' in methods
    require(not any('requestAudioFocus' in m for m in methods), 'Audio focus request in app trace')
    require(not set(audio).intersection({'android.media.AudioManager.'+name for name in
             ('setMode', 'setSpeakerphoneOn', 'setCommunicationDevice', 'clearCommunicationDevice')}),
            'Changed system mode or communication route')
    if control:
        require(context and players, 'Positive control did not enter the lab audio path')
    else:
        require(not (context or players or audio), f'Audio use before lab entry: {audio}')
    return dict(through=sorted(markers), global_handler=context, players_created=players,
                android_audio_methods=audio, methods_seen=len(methods))


def focus(snapshot):
    header = 'Audio Focus stack entries (last is top of stack):'
    stack, end, _ = snapshot.partition(header)[2].partition('No external focus policy')
    owners = [row for row in stack.splitlines() if 'pack: ' in row]
    require(end and len(owners) == 1 and 'pack: '+PLAYER+' ' in owners[0]
            and 'gain: GAIN ' in owners[0] and 'loss: none' in owners[0],
            'Companion lost exclusive media focus')
    for mode in ('Requested', 'Actual'):
        require(mode+' mode = MODE_NORMAL' in snapshot, mode+' mode changed')
    history = snapshot.partition('Events log: focus commands as seen by MediaFocusControl')[2]
    require('callingPack='+PLAYER+' ' in history, 'Missing focus history')
    # Compare timestamped requests. A transient claim may already be gone
    # from the stack by the time the activity is visible.
    return {line for line in history.splitlines() if 'callingPack='+APP+' ' in line}


def samples(log):
    rows = [line.strip() for line in log.splitlines() if line and not line.startswith('---')]
    require(rows and rows[0] == 'grant 1', 'Companion never gained media focus')
    points = []
    for row in rows[1:]:
        require(row.startswith('sample '), 'Focus callback or playback error: '+row)
        stamp, position, state, underruns, mode = map(int, row.split()[1:])
        require((state, underruns, mode) == (3, 0, 0), 'Track stopped, starved or changed mode')
        if points:
            prev, head = points[-1]
            require(stamp > prev and position > head, 'Playback head stalled')
        points.append([stamp, position])
    require(len(points) >= 4, 'Not enough playback samples')
    return points


class Launch:
    def __init__(self, serial, case, out):
        require(re.fullmatch(r'emulator-\d+', serial), 'Supply an emulator serial')
        self.serial, self.out = serial, out
        self.play = case == 'play'
        self.control = self.play or case == 'open'
        self.profile = self.control or case == 'debug'
        require(self.shell('getprop', 'ro.kernel.qemu') == '1'
                and self.shell('getprop', 'ro.build.version.sdk') == '36', 'Use an API 36 AVD')

    def adb(self, *args, check=True):
        return sp.run(['adb', '-s', self.serial, *args], check=check, capture_output=True,
                      timeout=90).stdout

    def shell(self, *args, **kwargs):
        return self.adb('shell', *args, **kwargs).decode().strip()

    def pid(self, package):
        return self.shell('pidof', package, check=False)

    @contextmanager
    def start(self, package, activity, *args):
        require(not self.pid(package), 'Refusing to replace an existing process')
        launch = self.shell('am', 'start', '-W', *args, '-n', package+'/.'+activity)
        pid = self.pid(package)
        require(re.fullmatch(r'[1-9]\d*', pid), 'Expected one process')
        saved = self.out/(activity+'.pid')
        saved.write_text(pid+'\n')
        try:
            require('LaunchState: COLD' in launch and 'Status: ok' in launch, 'Not a cold start')
            yield pid
            require(self.pid(package) == pid, 'Process changed during the recording')
        finally:
            if self.pid(package) == pid == saved.read_text().strip():
                # A release app denies run-as. Only use the dedicated AOSP emulator.
                owner = ('run-as', package) if package == PLAYER or self.profile else ('su', '0')
                self.shell(*owner, 'kill', '-TERM', pid)

    @contextmanager
    def lab(self):
        if self.profile:
            self.shell('run-as', APP, 'sh', '-c',
                       f"'test ! -e {OPEN} && test ! -e code_cache/feel-globe.txt'")
        if not self.control:
            yield
            return
        # The app's ordinary capture door reads this file, then writes a
        # report for the launch scene. Preserve any prior report on the AVD.
        order = 'moment:launch' if self.play else 'menu'
        backup = REPORT+'.'+uuid.uuid4().hex
        self.shell('run-as', APP, 'sh', '-c', f"'set -C; echo {order} > {OPEN}'")
        try:
            if self.play:
                self.shell('run-as', APP, 'sh', '-c', f"'test ! -e {REPORT} || mv {REPORT} {backup}'")
            try:
                yield
            finally:
                if self.play:
                    self.shell('run-as', APP, 'sh', '-c',
                               f"'rm -f {REPORT} && (test ! -e {backup} || mv {backup} {REPORT})'")
        finally:
            self.shell('run-as', APP, 'rm', OPEN)

    def run(self, apk):
        require(not any(self.pid(pkg) for pkg in (APP, APP+'.measurement', PLAYER)),
                'Leave existing apps alone. Use an idle AVD.')
        badging = Path(os.environ['ANDROID_HOME'])/'build-tools/36.0.0/aapt'
        info = sp.check_output([badging, 'dump', 'badging', apk], text=True)
        require(info.startswith(f"package: name='{APP}'") and
                ('application-debuggable' in info) == self.profile, 'Wrong package or variant')
        self.out.mkdir(parents=True, exist_ok=True)
        (self.out/'summary.json').unlink(missing_ok=True)
        self.adb('install', '-r', Path(os.environ['GLOBE_TOOLS'])/'playback/playback.apk')
        self.adb('install', '-r', apk)
        since = device_log.before_launch(self.adb)
        with self.lab(), self.start(PLAYER, 'Playback') as player:
            def progress():
                return samples(device_log.read(self.adb, player, since, '-v', 'raw',
                                               'SnowfallPlayback:I', '*:S').decode())
            time.sleep(2)
            pre = progress()
            before = focus(self.shell('dumpsys', 'audio'))
            remote = '/data/local/tmp/snowfall-'+uuid.uuid4().hex+'.trace'
            args = ['--start-profiler', remote, '--streaming', '--clock-type', 'wall'] if self.profile else []
            trace = effects = None
            try:
                with self.start(APP, 'MainActivity', *args) as game:
                    time.sleep(7 if self.play else 4)
                    if self.profile:
                        require(self.pid(APP) == game, 'Lost trace process')
                        self.shell('am', 'profile', 'stop', game)
                        trace = method_trace(self.adb('exec-out', 'cat', remote), self.control)
                    windows = self.shell('dumpsys', 'window')
                    current = re.findall(r'mCurrentFocus=Window\{[^\n}]*? u\d+ (\S+?)\}', windows)
                    require(current in ([APP+'/.MainActivity'], [APP+'/'+APP+'.MainActivity']),
                            'Game is not foreground')
                    (self.out/'screen.png').write_bytes(self.adb('exec-out', 'screencap', '-p'))
                    snapshot = self.shell('dumpsys', 'audio')
                    require(not focus(snapshot) - before, 'Game requested focus')
                    if self.play:
                        report = json.loads(self.shell('run-as', APP, 'cat', REPORT))
                        count = len(report['sounds'])
                        require(report['moment'] == 'launch' and report['sound_problem'] is None
                                and 0 < count == report['sounds_started'] == report['sounds_completed'],
                                'Incomplete sound playback')
                        effects = local_effects(snapshot, game, game_attributes=True)
                        effects.update(loaded=report['sounds_loaded'], completed=count)
                    post = progress()
                    require(post[:len(pre)] == pre and len(post) >= len(pre)+12,
                            'Recording did not span launch')
            finally:
                if self.profile:
                    self.shell('rm', '-f', remote)

        return dict(apk_sha256=hashlib.sha256(apk.read_bytes()).hexdigest(), trace=trace, effects=effects,
                    media_focus_held=True, game_focus_requests=0, focus_callbacks=0,
                    audio_mode='normal', underruns=0, sample_rate_hz=48000,
                    pre_launch_frames=pre[-1][1], elapsed_ms_and_frames=post)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--android', required=True)
    parser.add_argument('--case', required=True, choices=['debug', 'open', 'play', 'release', 'lookdev'])
    parser.add_argument('--apk', required=True, type=Path)
    args = parser.parse_args()
    out = Path(os.environ['GLOBE_MEDIA'])/'validation/audio-launch'/args.case
    result = Launch(args.android, args.case, out).run(args.apk)
    (out/'summary.json').write_text(json.dumps(dict(case=args.case, **result), indent=2)+'\n')
    print(args.case, result['pre_launch_frames'], '->', result['elapsed_ms_and_frames'][-1][1],
          'frames, no callbacks or underruns.', out)


if __name__ == '__main__':
    main()
