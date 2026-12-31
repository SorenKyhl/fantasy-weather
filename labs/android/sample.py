#!/usr/bin/env python3
"""Check the ordinary, unconfigured Android build and its live sample screen."""
import argparse
from hashlib import sha256
import io
import json
import os
from pathlib import Path
import re
import struct
from zipfile import ZipFile

import numpy as np
from PIL import Image
import device_log
from parity import APP, MEDIA, ROOT, run


def page_alignment(data):
    """Smallest PT_LOAD alignment of a little-endian Android ELF library."""
    if data[:4] != b'\x7fELF' or data[4] not in (1, 2) or data[5] != 1:
        raise ValueError('Not an Android ELF library')
    wide = data[4] == 2
    fmt = '<Q' if wide else '<I'
    offset, = struct.unpack_from(fmt, data, 32 if wide else 28)
    size, count = struct.unpack_from('<HH', data, 54 if wide else 42)
    load = [struct.unpack_from(fmt, data, p + (48 if wide else 28))[0]
            for p in range(offset, offset + count * size, size)
            if struct.unpack_from('<I', data, p)[0] == 1]
    return min(load)


def local_effects(audio, pid, game_attributes=False):
    """Match only players created by this app on the dedicated API 36 emulator."""
    owned = set(re.findall(
        rf'new player piid:(\d+) uid/pid:\d+/{pid} package:{re.escape(APP)} type:android\.media\.MediaPlayer',
        audio))
    evidence = []
    for player in owned:
        lines = [line for line in audio.splitlines() if re.search(rf'player piid:{player}\b',line)]
        formats = [int(hz) for line in lines for hz in re.findall(r'sampleRate=(\d+)',line)]
        if formats and any('event:stopped' in line or 'event:paused' in line for line in lines):
            if game_attributes and not any('usage=USAGE_GAME content=CONTENT_TYPE_SONIFICATION' in line
                                           for line in lines):
                raise ValueError('Missing game sound effect attributes')
            evidence.append(max(formats))
    if not evidence or min(evidence)<=0:
        raise ValueError('No local effect decoded and played. Open a lab board with sound on.')
    return dict(players=len(evidence),sampleRates=sorted(set(evidence)))


def audio_manager_methods(data):
    """Check class-qualified DEX references even when R8 renames the callers."""
    if not data.startswith(b'dex\n'):
        raise ValueError('Expected standard Android DEX')
    def count_or_offset(position):
        return struct.unpack_from('<I', data, position)[0]
    # The header holds (count, offset) pairs for strings, types and methods.
    strings = count_or_offset(60)
    def string(index):
        pos = count_or_offset(strings + 4*index)
        while data[pos] & 128:  # Skip the variable-length UTF-16 size.
            pos += 1
        return data[pos+1:data.index(0, pos+1)]
    types = count_or_offset(68)
    owners = {i for i in range(count_or_offset(64))
              if string(count_or_offset(types + 4*i)) == b'Landroid/media/AudioManager;'}
    start = count_or_offset(92)
    methods = data[start:start + count_or_offset(88)*8]
    return {string(name).decode('ascii') for owner, _, name in struct.iter_unpack('<HHI', methods)
            if owner in owners}


def media_only(package):
    methods = set()
    for name in package.namelist():
        if re.fullmatch(r'classes\d*\.dex', name):
            methods.update(audio_manager_methods(package.read(name)))
    routing = methods & {'setMode', 'setSpeakerphoneOn', 'setCommunicationDevice', 'clearCommunicationDevice'}
    if not methods or routing:
        raise ValueError(f'Expected media-only Android audio, found {sorted(methods)}')
    return sorted(methods)


def verify_apk(apk, variant, app=ROOT/'app'):
    build = app / 'build/app'
    config = build/'generated/source/buildConfig'/variant/Path(*APP.split('.'))/'BuildConfig.java'
    if 'boolean BACKEND_ENABLED = false;' not in config.read_text():
        raise ValueError('Use the default sample build without a named backend')
    registrant = app/'android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java'
    plugins = set(re.findall(r'getPlugins\(\).add\(new ([\w.]+)\(', registrant.read_text()))
    expected = {'io.flutter.plugins.' + suffix for suffix in (
        'firebase.core.FlutterFirebaseCorePlugin', 'firebase.auth.FlutterFirebaseAuthPlugin',
        'firebase.firestore.FlutterFirebaseFirestorePlugin', 'googlesignin.GoogleSignInPlugin',
        'flutter_plugin_android_lifecycle.FlutterAndroidLifecyclePlugin', 'imagepicker.ImagePickerPlugin')}
    # The feel lab adds the player and path_provider_android's two JNI plugins.
    expected.update({'xyz.luan.audioplayers.AudioplayersPlugin',
                     'com.github.dart_lang.jni.JniPlugin','com.github.dart_lang.jni_flutter.JniFlutterPlugin'})
    if plugins != expected:
        raise ValueError('Review plugin registration for sample builds: ' + str(plugins ^ expected))
    aapt = Path(os.environ['ANDROID_HOME'])/'build-tools/36.0.0/aapt'
    badging = run(aapt,'dump','badging',apk).decode()
    minimum = re.search(r"^sdkVersion:'(\d+)'",badging,re.M)
    target = re.search(r"^targetSdkVersion:'(\d+)'",badging,re.M)
    if not minimum or int(minimum[1])!=28 or not target:
        raise ValueError('Unexpected packaged Android SDK requirements')
    permissions = sorted(set(re.findall(r"^uses-permission[^:]*: name='([^']+)'",badging,re.M)))
    if set(permissions) & {'android.permission.RECORD_AUDIO', 'android.permission.MODIFY_AUDIO_SETTINGS'}:
        raise ValueError('Local effects must not need a microphone or system audio settings')
    tree = run(aapt,'dump','xmltree',apk,'AndroidManifest.xml').decode()
    if 'FirebaseInitProvider' in tree or 'com.google.firebase.provider' in tree:
        raise ValueError('Firebase auto-initializer in sample manifest')
    if APP + '.CardProvider' not in tree or APP + '.MainActivity' not in tree:
        raise ValueError('Wrong package or missing platform integration')
    if 'E: instrumentation' in tree or APP+'.Pinch' in tree:
        raise ValueError('Instrumentation must stay in the isolated study')
    run(aapt.parent/'zipalign', '-c', '-P', 16, 4, apk)
    checked = {}
    alignments = {}
    with ZipFile(apk) as package:
        audio_methods = media_only(package)
        # JNI constructs this exception by name. A release optimizer must
        # preserve the class, while simulated result substitution is debug only.
        loss = b'com/mcmackmedia/fantasysnowfall/GraphicsLoss'
        if not any(b'L'+loss+b';' in package.read(p) for p in package.namelist() if p.endswith('.dex')):
            raise ValueError('Vulkan loss class missing or renamed by shrinking')
        notices = app/'android/app/src/main/assets/third_party'
        for name in ('astcenc', 'lzfse', 'nlohmann-json', 'stb'):
            if package.read(f'assets/third_party/{name}.txt') != (notices/f'{name}.txt').read_bytes():
                raise ValueError(f'Missing native library notice for {name}')
        for path in package.namelist():
            if path.startswith('lib/') and path.endswith('.so'):
                abi = path.split('/')[1]
                library = package.read(path)
                if path.endswith('/libsnowfall.so'):
                    if loss not in library or b'Vulkan_completedMs' not in library:
                        raise ValueError(f'Missing recovery JNI for {abi}')
                    if variant=='release' and b'Study inject' in library:
                        raise ValueError(f'Release {abi} includes debug fault substitution')
                alignment = page_alignment(library)
                if alignment < (16384 if '64' in abi else 4096):
                    raise ValueError(f'Unexpected alignment {alignment} in {path}')
                alignments.setdefault(abi, {})[Path(path).name] = alignment
        if 'arm64-v8a' not in alignments:
            raise ValueError('Expected an arm64 build')
        for abi,files in alignments.items():
            required = {'libflutter.so','libsnowfall.so','libdartjni.so'}
            if variant=='release':
                required.add('libapp.so')
            if required-files.keys():
                raise ValueError(f'Incomplete APK for {abi}: {required-files.keys()}')
        prefix = 'assets/flutter_assets/assets/'
        for directory in ['cast', 'earth', 'tiles', 'weather', 'shaders', 'ui/sfx', 'ui/feel']:
            local = {p.name:p for p in (app/'assets'/directory).iterdir()
                     if p.is_file() and not p.name.startswith('.')}
            names = {Path(p).name for p in package.namelist() if p.startswith(prefix+directory+'/') and not Path(p).name.startswith('.')}
            if names != set(local):
                raise ValueError(f'{directory} assets changed: {names ^ set(local)}')
            for name, path in local.items():
                if package.read(prefix + directory + '/' + name) != path.read_bytes():
                    raise ValueError('Asset changed during Android packaging: ' + name)
            checked[directory] = len(local)
    return dict(backend=False, firebaseInitProvider=False, generatedPlugins=sorted(plugins),
                minSdk=int(minimum[1]), targetSdk=int(target[1]), permissions=permissions,
                apkBytes=apk.stat().st_size, audioManagerMethods=audio_methods,
                loadAlignment=alignments, zipAligned=True, instrumentation=False,
                assetsChecked=checked, apkSHA256=sha256(apk.read_bytes()).hexdigest())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--android', help='Check an already running, dedicated emulator as well')
    parser.add_argument('--feel', action='store_true', help='Check local audio after opening a lab board')
    parser.add_argument('--variant', choices=('debug','release'), default='debug')
    args = parser.parse_args()
    if args.feel and not args.android:
        parser.error('--feel requires a running emulator')
    apk = ROOT/f'app/build/app/outputs/flutter-apk/app-{args.variant}.apk'
    report = verify_apk(apk,args.variant)
    folder = MEDIA/'target'
    folder.mkdir(parents=True, exist_ok=True)
    if args.android:
        def adb(*options):
            return run('adb','-s',args.android,*options)
        if adb('shell','getprop','ro.kernel.qemu').strip() != b'1':
            raise ValueError('Specify the dedicated emulator')
        pid = int(adb('shell','pidof',APP))
        path = adb('shell','pm','path',APP).decode().splitlines()[0].removeprefix('package:')
        if adb('shell','sha256sum',path).decode().split()[0] != report['apkSHA256']:
            raise ValueError('The installed package differs from the sample APK')
        since=device_log.running_since(adb,pid)
        logs = device_log.read(adb,pid,since).decode(errors='replace')
        failed = re.findall(r'^.*(?:Firebase|Firestore|GoogleSignIn|FATAL EXCEPTION|Validation (?:Warning|Error)|MissingPlugin|E Snowfall|E flutter).*$',logs,re.I|re.M)
        if failed:
            raise ValueError('Check sample startup log: '+str(failed[:3]))
        if 'Snowfall: Vulkan ' not in logs or APP not in adb('shell','dumpsys','window','windows').decode():
            raise ValueError('Wait for the sample view')
        if args.feel:
            report['effects'] = local_effects(adb('shell','dumpsys','audio').decode(errors='replace'),pid)
        png=adb('exec-out','screencap','-p')
        pixels = np.array(Image.open(io.BytesIO(png)).convert('RGB'))
        sizes=re.findall(rb'(\d+)x(\d+)',adb('shell','wm','size'))
        if not sizes:
            raise ValueError('No current emulator display size')
        width,height=map(int,sizes[-1])
        if np.std(pixels) < 12 or pixels.shape[:2] != (height,width) or height<=width:
            raise ValueError('Missing sample screen or unexpected dimensions')
        (folder/f'{args.variant}-sample.png').write_bytes(png)
        report.update(screen=f'{args.variant}-sample.png', emulator=args.android,
                      pixels=[width,height],firebaseLogEntries=0)
    print(json.dumps(report,indent=2))
    (folder/f'{args.variant}-sample.json').write_text(json.dumps(report,indent=2))


if __name__=='__main__':
    main()
