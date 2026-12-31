#!/usr/bin/env python3
"""Break only private copies of the resolved Android plugin and expect build failures."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess as sp
import tempfile
from zipfile import ZipFile

from backends import TOOLS, OUT, offline_project
from sample import media_only


def probe(folder):
    android = offline_project(folder)
    manifest = folder/'.flutter-plugins-dependencies'
    metadata = json.loads(manifest.read_text())
    plugin, = (p for p in metadata['plugins']['android'] if p['name'] == 'audioplayers_android')
    original = Path(plugin['path'])
    local = folder/'plugin'
    local.mkdir()
    shutil.copyfile(original/'pubspec.yaml', local/'pubspec.yaml')
    shutil.copytree(original/'android', local/'android',
                    ignore=shutil.ignore_patterns('build', '.gradle', '.kotlin', 'local.properties'))
    plugin['path'] = str(local)+'/'
    manifest.write_text(json.dumps(metadata))

    def build(case, expected=None):
        result = sp.run(['bash', 'gradlew', '--offline', '--no-configuration-cache', '--quiet',
                         ':audioplayers_android:patchGameAudioDebug'], cwd=android,
                        stdout=sp.PIPE, stderr=sp.STDOUT, text=True)
        if (expected is None and result.returncode) or (expected and (
                not result.returncode or expected not in result.stdout)):
            raise RuntimeError(f'{case} expected {expected or "success"}\n'+result.stdout[-1800:])
        print(case, 'rejected' if expected else 'passed', flush=True)
        return case

    sources = local/'android/src/main/kotlin/xyz/luan/audioplayers'
    global_path = sources/'AudioplayersPlugin.kt'
    player_path = sources/'player/WrappedPlayer.kt'

    def altered(case, file, old, new, error):
        source = file.read_text()
        if source.count(old) != 1:
            raise ValueError(f'{case} no longer targets exactly one line')
        file.write_text(source.replace(old, new))
        try:
            return build(case, error)
        finally:
            file.write_text(source)

    results = [build('original')]
    results.append(altered('version', local/'pubspec.yaml', 'version: 5.3.0', 'version: 5.3.1',
                           'Expected audioplayers_android 5.3.0, found 5.3.1'))
    for name, path, context, method in [
        ('global', global_path, 'defaultAudioContext', 'globalMethodHandler'),
        ('player', player_path, 'context', 'updateAudioContext'),
    ]:
        for prop, arg in [('mode', 'audioMode'), ('isSpeakerphoneOn', 'isSpeakerphoneOn')]:
            call = f'audioManager.{prop} = {context}.{arg}'
            results.append(altered(f'{name}-{prop}', path, call, '', f'{method} expected one call'))
        results.append(altered(f'{name}-duplicate', path, call, call+'\n        '+call,
                               f'{method} expected one call'))
    # Removing a class must fail even if no visitor would have seen it.
    # Rename references too, so Kotlin still compiles the fixture.
    files = {p: p.read_text() for p in sources.rglob('*.kt')}
    for token, error in [
        ('WrappedPlayer', 'audioplayers_android missing'),
        ('globalMethodHandler', 'globalMethodHandler missing or overloaded'),
    ]:
        try:
            for file, text in files.items():
                if token in text:
                    file.write_text(text.replace(token, token+'Renamed'))
            results.append(build('renamed-'+token, error))
        finally:
            for file, text in files.items():
                if token in text:
                    file.write_text(text)
    results.append(build('restored'))
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--apk', type=Path, action='append', required=True)
    args = parser.parse_args()
    artifacts = {}
    for apk in args.apk:
        with ZipFile(apk) as package:
            if apk.name in artifacts:
                raise ValueError('Choose distinct APK names')
            artifacts[apk.name] = media_only(package)
    with tempfile.TemporaryDirectory(dir=TOOLS, prefix='audio-test-') as temp:
        cases = probe(Path(temp))
    OUT.mkdir(exist_ok=True, parents=True)
    (OUT/'audio-guard.json').write_text(json.dumps(dict(apks=artifacts, cases=cases), indent=2)+'\n')


if __name__ == '__main__':
    main()
