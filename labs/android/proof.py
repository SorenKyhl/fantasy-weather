"""Bind paired runs to the native code, assets and Flutter code that produced them."""
from functools import cache
from hashlib import sha256
from pathlib import Path
import argparse
import json

LAB = Path(__file__).resolve().parent
APP = LAB.parents[1]/'app'


def inputs():
    # Restrict this to source files, never Xcode generated settings, account
    # configuration, mobile provisioning, build products or environment values.
    for pattern in [
        'android/*.gradle.kts', 'android/gradle.properties', 'android/app/*.gradle.kts',
        'android/shaders/*.py', 'android/app/src/main/cpp/**/*', 'android/app/src/main/kotlin/**/*.kt',
        'android/app/src/main/res/values/*.xml', 'android/app/src/main/AndroidManifest.xml',
        'ios/Runner/**/*.swift', 'ios/Runner/**/*.mm', 'ios/Runner/**/*.h', 'tool/cast/studio/Take.swift',
        'lib/**/*.dart', 'assets/**/*', 'pubspec.yaml', 'pubspec.lock',
    ]:
        for path in APP.glob(pattern):
            if path.is_file() and not path.name.startswith(('.', 'GeneratedPluginRegistrant')):
                yield path.relative_to(APP).as_posix(), path
    for name in ('drive.dart','matched_layout.dart','Pinch.java','study-manifest.xml'):
        yield 'lab/'+name, LAB/name


@cache
def sources():
    parts = {'renderer': {}, 'game': {}}
    for name, path in inputs():
        game = name.startswith(('lab/matched_layout.dart', 'lib/game/', 'lib/main.dart', 'lib/app/', 'assets/ui/'))
        parts['game' if game else 'renderer'][name] = sha256(path.read_bytes()).hexdigest()
    # Changes confined to the game cannot invalidate the isolated globe plate.
    def digest(data):
        return sha256(json.dumps(data, sort_keys=True).encode()).hexdigest()
    return dict(renderer=digest(parts['renderer']), game=digest(parts))


def check_copy(root, platform, phone=False, back=False):
    special = {'lab/drive.dart':'tool/android_evidence.dart', 'lab/matched_layout.dart':'tool/matched_layout.dart'}
    if platform=='android':
        special.update({'lab/Pinch.java':'android/app/src/debug/java/com/mcmackmedia/fantasysnowfall/Pinch.java',
                        'lab/study-manifest.xml':'android/app/src/debug/AndroidManifest.xml'})
    if phone or back:
        special = {}
        driver = 'back.dart' if back else 'phone.dart'
        if (root/'tool'/driver).read_bytes() != (LAB/driver).read_bytes():
            raise ValueError('Out of date route driver')
    for name, source in inputs():
        if name.startswith('tool/cast/') and platform != 'ios':
            continue
        if name.startswith(('android/','ios/')) and not name.startswith(platform+'/'):
            continue
        if name.startswith('lab/') and name not in special:
            continue
        dest = root/special.get(name, name)
        if not dest.is_file() or dest.read_bytes() != source.read_bytes():
            raise ValueError(f'Out of date study input {name}')
    for folder in ('lib', 'assets'):
        for path in (root/folder).rglob('*'):
            if path.is_file() and not path.name.startswith('.') and not (APP/path.relative_to(root)).exists():
                raise ValueError(f'Obsolete file in the isolated build: {path}')


def android_source(driver, script):
    files = [(name, path) for name, path in inputs() if not name.startswith(('ios/', 'tool/cast/', 'lab/'))]
    files.extend(('lab/'+name, LAB/name) for name in (driver,script))
    return sha256(json.dumps({n:sha256(p.read_bytes()).hexdigest() for n,p in files}, sort_keys=True).encode()).hexdigest()


@cache
def phone_source():
    """Only the Android app and the local release route driver affect this APK."""
    return android_source('phone.dart','build-phone.sh')


def back_source():
    return android_source('back.dart','build-study.sh')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--copy', type=Path)
    parser.add_argument('--platform', choices=('android','ios'))
    args = parser.parse_args()
    if args.copy:
        check_copy(args.copy, args.platform)
    print(' '.join(sources().values()))
