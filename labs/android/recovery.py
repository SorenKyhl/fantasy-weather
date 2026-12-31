#!/usr/bin/env python3
"""Rehearse loss and foreground retries on one dedicated Android emulator.

The two-platform study covers the matching iOS and Android faults. This extra
run holds Android's inputs fixed to detect any loss of state across a rebuild.
"""
import argparse
import json
import re

import numpy as np
from PIL import Image

from checks import need, state, stationary, values
from parity import MEDIA, android, fixtures, same_fixture, srgb, verify
import telemetry


def plans():
    by_id={s['id']:s for s in fixtures()}
    def run(key,source='reset-day',*,count=1,kind='device',pause=None):
        original=by_id[source]
        commands=list(original['commands'])
        if pause:
            commands.extend([['wait',750],['touch',pause]])
        foreground = pause=='return-foreground'
        study=dict(original,group='retry',id=key,commands=commands,
                   foregroundRetry=foreground,reference=source,
                   env={k:v for k,v in original['env'].items() if k not in ('RECOVERY_STUDY','RECOVERY_MAPS')},
                   settleMs=3600)
        if kind:
            study['injectLoss']=dict(original['injectLoss'],kind=kind,count=count)
        else:
            del study['injectLoss']
        if kind in (None,'outdated'):
            study['expect']=[e for e in original['expect'] if e!='telemetry']
        return study
    yield run('healthy',count=0,kind=None)
    yield run('surface-budget',count=3,kind='surface',pause='return-foreground')
    yield run('after-failure',count=3,pause='return-foreground')
    yield run('background',count=0,kind=None,pause='pause-resume')
    yield run('two-devices',count=2)
    yield run('budget-stop',count=3)
    yield run('lost-display',kind='clock')
    yield run('out-of-date',kind='outdated')
    yield run('healthy-landing','reset-landing',kind=None,count=0)
    yield run('restore-landing','reset-landing')
    yield run('healthy-duel','reset-duel',kind=None,count=0)
    yield run('restore-duel','reset-duel')
    yield run('healthy-night','surface-night',kind=None,count=0)
    yield run('restore-surface','surface-night',kind='surface')


def check(spec,folder,baseline):
    data=json.loads((folder/'android.json').read_text())
    verify(data,spec)
    events=data['events']
    messages=telemetry.validate(events,spec,'android')
    log=(folder/'android.log').read_text(errors='replace')
    need('Vulkan validation on' in log and 'View disposed' in log,'Unvalidated app lifecycle')
    need(not re.search(r'VUID-|VALIDATION: .*?(Error|Warning)|E (flutter|Snowfall)|'
                       r'FATAL EXCEPTION|Unhandled Exception|dead thread|MissingPluginException',log),
         'Android validation or lifecycle error')
    if 'injectLoss' in spec:
        telemetry.check_vulkan(log,spec)
    if spec['foregroundRetry']:
        failure=next(i for i,x in enumerate(events) if x['type']=='telemetry'
                     and x['args']['event']=='client.globe.renderer_failed')
        success=next(i for i,x in enumerate(events) if x['type']=='telemetry'
                     and x['args']['event']=='client.globe.renderer_recovered')
        need(failure<success and log.count('Recovery paused until foreground')==1,
             'Unexpected foreground retry')
    name=spec['reference']
    healthy=spec['id'].startswith('healthy')
    image=srgb(folder/'android.png')
    if healthy:
        need(np.mean(np.asarray(image).max(axis=2)>32)>.02, 'Blank control frame')
        baseline[name]=image,events
    result={'events':[k for k,_ in messages]}
    if spec['id']=='budget-stop':
        # There must be no claim of recovery. A still or empty surface here
        # cannot demonstrate drawing, and is never included in image parity.
        return result
    ref,prior=baseline[name]
    if name=='reset-duel':
        need(values(prior,'pair')==values(events,'pair') and len(values(events,'pair'))==1,
             'Duel replayed its settled event')
    else:
        need(stationary(state(prior),state(events)), 'Restored camera or markers changed')
    need(image.size==ref.size,'Surface size changed after recovery')
    delta=np.abs(np.asarray(image,dtype=np.int16)-np.asarray(ref,dtype=np.int16))
    result.update(mae=round(float(delta.mean()),6),maximum=int(delta.max()))
    need(result['mae']<.04 and np.percentile(delta,99)<=1,'Scene changed after recovery')
    if not healthy:
        pair=Image.new('RGB',(image.width*2,image.height))
        pair.paste(ref)
        pair.paste(image,(image.width,0))
        pair.thumbnail((804,874),Image.Resampling.LANCZOS)
        pair.save(folder/'before-after.png')
    return result


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--android',required=True)
    parser.add_argument('--read',action='store_true')
    parser.add_argument('--only',action='append')
    args=parser.parse_args()
    if not re.fullmatch('emulator-[0-9]+',args.android): parser.error('Dedicated emulator only')
    destination=MEDIA/'retry'/args.android
    tests=list(plans())
    if set(args.only or [])-{s['id'] for s in tests}:parser.error('Unknown Android retry case')
    baseline,summary={},{}
    needed={s['reference'] for s in tests if not args.only or s['id'] in args.only}
    for s in tests:
        key=s['id']
        if s['reference'] not in needed:continue
        if args.only and key not in args.only and not key.startswith('healthy'):continue
        folder=destination/key
        folder.mkdir(parents=True,exist_ok=True)
        path=folder/'spec.json'
        if args.read:
            need(same_fixture(s,json.loads(path.read_text())),f'Stale input for {key}')
        else:
            print(key,flush=True)
            path.write_text(json.dumps(s,indent=2))
            android(args.android,s,folder)
        summary[key]=check(s,folder,baseline)
        print(key,summary[key],flush=True)
    if not args.only:
        (destination/'checks.json').write_text(json.dumps(summary,indent=2))
        # Unlike the two successful Metal rehearsals, the Android study
        # can exhaust the budget and prove the next foreground attempt.
        for key in ('budget-stop','after-failure','surface-budget'):
            records=json.loads((destination/key/'android.json').read_text())['events']
            packets=[r['args'] for r in records if r['type']=='telemetry']
            (destination/key/'telemetry.json').write_text(json.dumps(packets,indent=2)+'\n')
        print(len(summary),'checks passed. Emulator picture and logic only. Frame rate requires a phone.')


if __name__=='__main__':main()
