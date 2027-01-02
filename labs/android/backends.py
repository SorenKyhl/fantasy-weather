#!/usr/bin/env python3
"""Exercise the actual Android Gradle configuration offline, without running Firebase."""
import base64
import json
import os
from pathlib import Path
import subprocess as sp
import tempfile
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
PACKAGE = 'com.mcmackmedia.fantasysnowfall'
ANDROID = '{http://schemas.android.com/apk/res/android}'
TOOLS = Path(os.environ['GLOBE_TOOLS'])
OUT = Path(os.environ['GLOBE_MEDIA'])/'validation'
# Synthetic identifiers only. Never use or copy the user's registration.
APP_ID = '1:000000000000:android:0000000000000000'
SYNTHETIC = {
    'project_info': {'project_number':'000000000000','project_id':'demo-offline-snow'},
    'client':[{'client_info':{'mobilesdk_app_id':APP_ID,
                              'android_client_info':{'package_name':PACKAGE}},
               'api_key':[{'current_key':'offline-test-only'}],
               'oauth_client':[{'client_type':3,'client_id':'offline.invalid'}]}],
    'configuration_version':'1',
}


def run(cwd, *cmd):
    result=sp.run(cmd,cwd=cwd,stdout=sp.PIPE,stderr=sp.STDOUT,text=True)
    if result.returncode:
        raise RuntimeError(result.stdout[-1800:])
    return result.stdout


def offline_project(copy):
    """Build a private sample using only tracked inputs and the locked packages."""
    android=copy/'android'
    names=run(ROOT,'git','ls-files','app/android','app/pubspec.yaml','app/pubspec.lock').splitlines()
    for name in names:
        if name.endswith(('google-services.json','.jks','.keystore','local.properties','key.properties')):
            raise ValueError('Private configuration must stay out of git')
        dest=copy/Path(name).relative_to('app')
        dest.parent.mkdir(parents=True,exist_ok=True)
        dest.write_bytes((ROOT/name).read_bytes())
    # Standard wrapper files are generated locally by the ordinary Flutter build.
    for name in ('gradlew','gradle/wrapper/gradle-wrapper.jar'):
        (android/name).write_bytes((ROOT/'app/android'/name).read_bytes())
    (android/'local.properties').write_text(
        f"flutter.sdk={TOOLS}/flutter\nsdk.dir={os.environ['ANDROID_HOME']}\n")
    (copy/'lib').mkdir()
    (copy/'lib/main.dart').write_text('void main() {}\n')
    run(copy,'flutter','pub','get','--offline','--enforce-lockfile')
    return android


def check_invites(application):
    """The verified hosts share one path. The website button uses its own scheme."""
    activity, = [a for a in application.findall('activity')
                 if a.get(ANDROID+'name') == PACKAGE+'.MainActivity']
    if activity.get(ANDROID+'launchMode') != 'singleTop' or not any(
            m.get(ANDROID+'name') == 'flutter_deeplinking_enabled' and m.get(ANDROID+'value') == 'true'
            for m in activity.findall('meta-data')):
        raise ValueError('Cold and warm invites must reach the same Flutter activity')
    expected = {
        'https': ({'fantasy-snowfall-dev.web.app', 'fantasysnow.com', 'www.fantasysnow.com'}, '/j/', 'true'),
        'fantasysnowfall': ({'j'}, '/', 'false'),
    }
    for intent in activity.findall('intent-filter'):
        if not any(a.get(ANDROID+'name') == 'android.intent.action.VIEW' for a in intent.findall('action')):
            continue
        categories = {c.get(ANDROID+'name') for c in intent.findall('category')}
        if not {'android.intent.category.DEFAULT', 'android.intent.category.BROWSABLE'} <= categories:
            raise ValueError('Missing browser intent category')
        data = intent.findall('data')
        scheme, = [d.get(ANDROID+'scheme') for d in data if ANDROID+'scheme' in d.attrib]
        prefix, = [d.get(ANDROID+'pathPrefix') for d in data if ANDROID+'pathPrefix' in d.attrib]
        hosts = {d.get(ANDROID+'host') for d in data if ANDROID+'host' in d.attrib}
        if expected.pop(scheme, None) != (hosts, prefix, intent.get(ANDROID+'autoVerify', 'false')):
            raise ValueError('Unexpected invite link filter for '+scheme)
    if expected:
        raise ValueError('Missing invite scheme: '+str(sorted(expected)))


def main():
    OUT.mkdir(exist_ok=True,parents=True)
    copy=Path(tempfile.mkdtemp(prefix='backend-test-',dir=TOOLS))
    print('Offline project',copy,flush=True)
    android=offline_project(copy)
    network = ET.parse(android/'app/src/emulator/res/xml/emulator_network.xml').getroot()
    base, = network.findall('base-config')
    local, = network.findall('domain-config')
    domain, = local.findall('domain')
    if (base.get('cleartextTrafficPermitted') != 'false' or
            local.get('cleartextTrafficPermitted') != 'true' or
            domain.text != '10.0.2.2' or domain.get('includeSubdomains') != 'false'):
        raise ValueError('Only the Android emulator host may use local HTTP')
    script=copy/'probe.gradle'
    script.write_text("""
gradle.projectsEvaluated {
    def app = gradle.rootProject.findProject(':app')
    if (app != null) {
        println "SNOW_SERVICES=" + app.pluginManager.hasPlugin('com.google.gms.google-services')
    }
}
""")
    registration=android/'app/google-services.json'
    options=['BACKEND=dev','FIREBASE_API_KEY=offline-test-only',
             'FIREBASE_APP_ID='+APP_ID,'FIREBASE_PROJECT_ID=demo-offline-snow',
             'FIREBASE_SENDER_ID=000000000000']
    cases=[
        ('sample', [], False, False, False),
        ('unknown', ['BACKEND=example'], False, False, False),
        ('explicit-options', options, False, True, False),
        ('emulator', ['BACKEND_EMULATOR=10.0.2.2'], False, True, False),
        ('dev-registration', ['BACKEND=dev'], True, True, True),
        ('emulator-first', ['BACKEND=dev','BACKEND_EMULATOR=10.0.2.2'], True, True, False),
        ('empty', ['BACKEND=','BACKEND_EMULATOR='], True, False, False),
        ('sample-with-registration', [], True, False, False),
    ]
    results=[]
    for label,flags,registered,enabled,services in cases:
        if registered and not registration.exists():
            registration.write_text(json.dumps(SYNTHETIC))
        if registered!=registration.is_file():
            raise ValueError('Inconsistent test registration')
        encoded=','.join(base64.b64encode(f.encode()).decode() for f in flags)
        tasks=[':app:generateDebugBuildConfig',':app:processDebugMainManifest']
        if services:
            tasks.append(':app:processDebugGoogleServices')
        log=run(android,'bash','gradlew','--offline','--quiet','--no-configuration-cache',
                '-I',str(script),'-Pdart-defines='+encoded,*tasks)
        build=copy/'build/app/generated'
        code=(build/'source/buildConfig/debug'/Path(*PACKAGE.split('.'))/'BuildConfig.java').read_text()
        if ('boolean BACKEND_ENABLED = '+str(enabled).lower()+';') not in code:
            raise ValueError(label+' uses the wrong plugin set')
        if 'SNOW_SERVICES='+str(services).lower() not in log:
            raise ValueError(label+' applied the wrong resources')
        if services and not any(APP_ID in f.read_text() for f in build.rglob('values.xml')):
            raise ValueError('Missing Android app registration')
        manifest=ET.parse(copy/'build/app/intermediates/merged_manifest/debug'
                          '/processDebugMainManifest/AndroidManifest.xml').getroot()
        providers={p.get('{http://schemas.android.com/apk/res/android}name')
                   for p in manifest.findall('./application/provider')}
        if manifest.get('package')!=PACKAGE or PACKAGE+'.CardProvider' not in providers:
            raise ValueError(label+' did not produce the app manifest')
        if 'com.google.firebase.provider.FirebaseInitProvider' in providers:
            raise ValueError(label+' starts Firebase before the Dart backend decision')
        application = manifest.find('application')
        check_invites(application)
        emulator = label in ('emulator', 'emulator-first')
        policy = application.get(ANDROID+'networkSecurityConfig', '@null')
        if policy != ('@xml/emulator_network' if emulator else '@null'):
            raise ValueError(label+' selects the wrong network policy')
        if application.get(ANDROID+'usesCleartextTraffic') == 'true':
            raise ValueError(label+' allows unrestricted cleartext')
        results.append(dict(case=label,backend=enabled,services=services,autoInit=False,
                            emulatorNetwork=emulator,inviteFilters=True))
        print(label,'OK',flush=True)
    (OUT/'backend-builds.json').write_text(json.dumps(results,indent=2)+'\n')


if __name__=='__main__':
    main()
