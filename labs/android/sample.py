#!/usr/bin/env python3
"""Check the ordinary, unconfigured Android build and its live sample screen."""
import argparse
from hashlib import sha256
import io
import json
import os
from pathlib import Path
import re
from zipfile import ZipFile

import numpy as np
from PIL import Image
from parity import APP, MEDIA, ROOT, run


def verify_apk(apk, variant):
    app = ROOT / 'app'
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
    if plugins != expected:
        raise ValueError('Review plugin registration for sample builds: ' + str(plugins ^ expected))
    aapt = Path(os.environ['ANDROID_HOME'])/'build-tools/36.0.0/aapt'
    tree = run(aapt,'dump','xmltree',apk,'AndroidManifest.xml').decode()
    if 'FirebaseInitProvider' in tree or 'com.google.firebase.provider' in tree:
        raise ValueError('Firebase auto-initializer in sample manifest')
    if APP + '.CardProvider' not in tree or APP + '.MainActivity' not in tree:
        raise ValueError('Wrong package or missing platform integration')
    checked = {}
    with ZipFile(apk) as package:
        prefix = 'assets/flutter_assets/assets/'
        for directory in ['cast', 'earth', 'tiles', 'weather', 'shaders']:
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
                assetsChecked=checked, apkSHA256=sha256(apk.read_bytes()).hexdigest())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--android', help='Check an already running, dedicated emulator as well')
    parser.add_argument('--variant', choices=('debug','release'), default='debug')
    args = parser.parse_args()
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
        logs = adb('logcat','-d','--pid='+str(pid)).decode(errors='replace')
        failed = re.findall(r'^.*(?:Firebase|Firestore|GoogleSignIn|FATAL EXCEPTION|Validation (?:Warning|Error)|MissingPlugin|E Snowfall|E flutter).*$',logs,re.I|re.M)
        if failed:
            raise ValueError('Check sample startup log: '+str(failed[:3]))
        if 'Snowfall: Vulkan ' not in logs or APP not in adb('shell','dumpsys','window','windows').decode():
            raise ValueError('Wait for the sample view')
        png=adb('exec-out','screencap','-p')
        pixels = np.array(Image.open(io.BytesIO(png)).convert('RGB'))
        if np.std(pixels) < 12 or pixels.shape[:2] != (2622,1206):
            raise ValueError('Missing sample screen or unexpected dimensions')
        (folder/f'{args.variant}-sample.png').write_bytes(png)
        report.update(screen=f'{args.variant}-sample.png', emulator=args.android, firebaseLogEntries=0)
    print(json.dumps(report,indent=2))
    (folder/f'{args.variant}-sample.json').write_text(json.dumps(report,indent=2))


if __name__=='__main__':
    main()
