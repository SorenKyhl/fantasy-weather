#!/usr/bin/env python3
"""Check the paired artifacts against the current channel and build a local evidence index."""
import argparse
from collections import defaultdict
import csv
import json
from pathlib import Path
import re

import numpy as np
from PIL import Image

from checks import need, verify_pair
import event_traces
from cues import CATALOG, RIVAL_AVATARS, RIVAL_GROUPS, WEATHER_REWARDS
from parity import MEDIA, PREVIEW_PIECES, ROOT, cast_models, fixtures, reusable, srgb, verify
from proof import sources

APP=ROOT/'app'
PLATFORM_CASES={
    'Device context': ('device-info',),
    'shareResult': ('share-card','share-text'),
    'Week picker': ('week-menu','week-three','week-closed'),
    'Cast contacts': ('before-stamp','cue-stamp','after-stamp','quiet-crown','hit-controller',
                      'hit-interrupt','hit-restart','hit-replace','hit-cancel','hit-recovery'),
    'City signature': ('cue-idleBuffalo','cue-scoredBuffalo','bison-airborne','quiet-bison',
                       'hit-bison','cue-wrong-city'),
    'Title': ('model-titleGauge','before-title','cue-titleBeat','cap-title','letters-title',
              'held-title','quiet-title','hit-title'),
    'Prop previews': tuple(f'preview-{name}-{pose}' for name in PREVIEW_PIECES for pose in ('home','close')),
    'Avatar rivalries': tuple('live-rivals-'+character for character in RIVAL_AVATARS),
    'Change rivals': tuple('switch-rivals-'+character for character in RIVAL_AVATARS),
    'Reject rival': ('wrong-rival-beat','wrong-rival-rig','wrong-rival-role'),
    'Rival handoff': ('rival-layout','layout-settings','rival-interrupt','rival-recovery'),
    'Weather rewards': tuple(prefix+key for key in WEATHER_REWARDS for prefix in ('cue-','quiet-','hit-')),
    'City after reward': tuple('after-'+k for k in WEATHER_REWARDS if k.endswith('City')),
    'Optional snow puff': ('puff-airborne','no-puff-airborne'),
    'Haptic requests': ('roof','fly-pair','pinch-exit','muted'),
    'Globe taps': ('roof','repeat-roof','miss','clear-selection','double-tap','controls'),
    'Native hit targets': ('toy','marker','duel-name','duel-score','duel-column','guard'),
    'Native telemetry': ('zoom-limit','quality-cycle','damaged-maps','active-window',
                         'rate-cycle','thermal-cycle','thermal-active'),
    'Week before reports': ('before-draft','empty-day','empty-night','empty-landing','after-landing'),
    'Renderer recovery': ('reset-day','late-radar','surface-night','lost-clock','reset-landing','reset-duel',
                          'matched-recovery','week-recovery'),
    'Game gestures': ('week-tap','week-pan','matched-city','matched-duel','matched-return'),
}


def contract():
    scene=(APP/'ios/Runner/GlobeScene.swift').read_text().rsplit('switch call.method {',1)[1]
    methods=set(re.findall(r'^        case "(\w+)":',scene,re.M))
    doc=(APP/'docs/globe-channel.md').read_text()
    documented=set(re.findall(r'^\| \x60(\w+)\x60 \|',doc.split('## Flutter to native')[1].split('## ')[0],re.M))
    need(documented and documented<=methods, f'Undiscovered methods {documented-methods}')
    controller=(APP/'lib/globe/controller.dart').read_text()
    events=set(re.findall(r"call\.method == '(\w+)'",controller))
    cast=(APP/'ios/Runner/CastAnchor.swift').read_text().split('enum CastCommand {',1)[1]
    actions=set(re.findall(r'(?:operation == |case )"(\w+)"',cast))
    dart=(APP/'lib/globe/cast.dart').read_text()
    def names(enum):
        body=dart.split('enum '+enum+' {')[1].split('}')[0]
        return set(re.findall(r'^  (\w+),',body,re.M))
    catalog=json.loads((APP/'assets/cast/motion-catalog.json').read_text())
    stems={p.stem for p in (APP/'assets/cast').glob('*.cast')}
    need(stems==set(cast_models())|set(catalog['pieces']), 'Unregistered or missing cast package')
    return dict(method=methods,event=events,action=actions,model=stems,cue=set(catalog['cues']),
                clip=names('CastClip'), interaction=names('CastInteraction'))


def coverage(specs,events=None):
    cases=defaultdict(list)
    public=set(cast_models())
    book=json.loads((APP/'assets/cast/motion-catalog.json').read_text())['cues']
    for s in specs:
        for action,ids in PLATFORM_CASES.items():
            if s['id'] in ids:
                cases['platform',action].append(s)
        if s.get('game'):
            continue
        def add(kind,name):
            group=cases[kind,name]
            if s not in group:
                group.append(s)
        add('method','attach')
        for c in s['commands']:
            if len(c)>2 or c[0] in ('wait','touch'):
                continue
            add('method',c[0])
            if c[0]!='cast':
                continue
            op=c[1]
            add('action',op['action'])
            if op['action']=='play': add('clip',op['clip'])
            if op['action']=='interact': add('interaction',op['move'])
        if s['group'] in ('models','city-objects'): add('model',s['env']['CAST_MODEL'])
        if s['group']=='clips': add('still-clip',s['env']['CAST_CLIP'])
        if s['group']=='interact': add('still-interaction',s['env']['CAST_ACTION'])
        tracks=s.get('tracks',[])
        for name in tracks: add('cue',name)
        # Public models require an individual placement even when a cue
        # uses them as well. A companion-only package must appear on its
        # own catalog track alongside a verified primary.
        if len(tracks)==2 and s.get('skinned')==2:
            main=book[tracks[0]]
            companion=book[tracks[1]]['rig']
            if companion not in public:
                need((main.get('prop'),main.get('propCue'))==(companion,tracks[1]),
                     f'Unexpected companion in {s["id"]}')
                add('model',companion)
        if events:
            for event in events[s['id']]: add('event',event)
    full=contract()
    for kind,names in full.items():
        if kind=='event' and events is None: continue
        need(names,f'Empty contract for {kind}')
        for name in names:
            need((kind,name) in cases,f'No successful pair for {kind} {name}')
            if kind in ('clip','interaction'):
                need(('still-'+kind,name) in cases,f'Missing fixed pose for {name}')
    need(('method','shareResult') in cases,'Missing native share action')
    for action,ids in PLATFORM_CASES.items():
        need({s['id'] for s in cases['platform',action]}==set(ids),f'Incomplete evidence for {action}')
    return full,cases


def order_changes(out):
    # The two platforms can only agree on a layering change if the subjects
    # really intersect. Exclude the system status bar and compare the
    # footprints of the changes. A disjoint silhouette fails this check.
    counts={}
    for key in ('draft','caption','column','prop'):
        root=out/'ordering'
        roi=json.loads((root/(key+'-front')/'spec.json').read_text())['roi']
        masks={}
        for side in ('ios','android'):
            images=[np.asarray(srgb(root/(key+'-'+suffix)/(side+'.png')).crop(roi),
                               dtype=np.int16) for suffix in ('front','overlap')]
            masks[side]=np.max(np.abs(images[0]-images[1]),axis=2)>16
            need(masks[side].sum()>100, f'{side} {key} does not exercise city occlusion')
        a,b=masks.values()
        overlap=(a & b).sum()/(a | b).sum()
        need(overlap>=.95, f'{key} differs in which pixels are occluded ({overlap:.3f})')
        counts[key]=dict(ios=int(a.sum()),android=int(b.sum()),intersectionOverUnion=round(float(overlap),6))
    return counts


def puff_changes(out):
    root=out/'cue-controls'
    names=('puff-airborne','no-puff-airborne')
    roi=json.loads((root/names[0]/'spec.json').read_text())['roi']
    masks=[]
    for side in ('ios','android'):
        frames=[np.asarray(srgb(root/name/(side+'.png')).crop(roi),dtype=np.int16) for name in names]
        masks.append(np.abs(frames[0]-frames[1]).max(axis=2)>12)
        need(masks[-1].sum()>1000, f'{side} snow puff not visible')
    a,b=masks
    overlap=(a & b).sum()/(a | b).sum()
    need(overlap>=.95,f'Optional companion does not agree ({overlap:.3f})')
    return dict(ios=int(a.sum()),android=int(b.sum()),intersectionOverUnion=round(float(overlap),6))


def rival_bindings(out):
    # Count both meshes against the independent single-avatar captures.
    # A reader that always uses the catalog partner can still draw two
    # skinned actors with the right contact tick on both platforms.
    triangles={}
    for name in RIVAL_AVATARS:
        stem=name.lower()+'Avatar'
        metal=(out/'models'/('model-'+stem)/'ios.log').read_text()
        triangles[name]=int(re.search(r'Cast '+stem+r' (\d+) triangles',metal)[1])
    need(len(set(triangles.values()))==len(RIVAL_AVATARS),'Avatars need distinct mesh fingerprints')
    book=json.loads(CATALOG.read_text())['cues']
    count=mirrors=automatic=0
    for beat,group in RIVAL_GROUPS.items():
        for left in RIVAL_AVATARS:
            key='duel'+beat+left
            default=out/'cue-rivals'/('cue-'+key)
            roi=json.loads((default/'spec.json').read_text())['roi']
            for right in RIVAL_AVATARS:
                folder=out/group/f'{beat.lower()}-{left}-{right}'
                expected=triangles[left]+triangles[right]
                vk=(folder/'android.log').read_text()
                meshes=re.findall(r'Cast 2 skinned, 0 still, (\d+) triangles',vk)
                need(meshes and int(meshes[-1])==expected,f'Wrong avatar geometry in {folder.name}')
                count+=1
                mirrors+=int(left==right)
                if book[key]['propCue']=='rival'+beat+right:
                    for side in ('ios','android'):
                        panels=[srgb(path/(side+'.png')).crop(roi) for path in (default,folder)]
                        need(panels[0].tobytes()==panels[1].tobytes(),
                             f'{side} explicit default changed the pose in {folder.name}')
                    automatic+=1
    return dict(pairs=count,mirrors=mirrors,identicalDefaults=automatic,triangles=triangles)


def title_changes(out):
    root=out/'cue-title'
    roi=json.loads((root/'held-title/spec.json').read_text())['roi']
    changed={}
    for side in ('ios','android'):
        def frame(key):
            return np.asarray(srgb(root/key/(side+'.png')).crop(roi),dtype=np.int16)
        held=frame('held-title')
        for pose in ('quiet-title','hit-title'):
            need(np.array_equal(frame(pose),held),f'{side} {pose} lost the held title')
        # Two empty stages can agree perfectly. Check that the lettering
        # actually appears between the cap landing and the held pose.
        changed[side]=int((np.abs(frame('cap-title')-held).max(axis=2)>12).sum())
        need(changed[side]>100000,f'{side} missing title reveal')
    return changed


def audit(out,specs):
    results=[]
    events={}
    groups=defaultdict(list)
    for s in specs:
        key=s['id']
        group=s['group']
        folder=out/group/key
        need(reusable(folder,s),f'Missing, stale or failed pair {key}')
        saved=json.loads((folder/'spec.json').read_text())
        row=json.loads((folder/'android-diff.json').read_text())
        need(row['id']==key and row['platform']=='android',f'Incorrect study ID {key}')
        both=[]
        for side in ('ios','android'):
            data=json.loads((folder/(side+'.json')).read_text())
            verify(data,saved)
            both.append({r['type'] for r in data['events']})
            with Image.open(folder/(side+'.png')) as im:
                need(im.size==(1206,2622),f'Wrong capture dimensions for {key}')
        events[key]=both[0]&both[1]
        verify_pair(folder,saved,row)
        groups[group].append(row)
        with Image.open(folder/'android-pair.png') as pair:
            need(pair.size==(698,805),f'Wrong pair geometry for {key}')
        results.append(dict(group=group,case=key,scope=row.get('contextOnly','numeric'),
                            **row['whole'],detailMAE=row.get('detail',{}).get('mae'),
                            anchorMaxPoints=row['anchorMaxPoints'],sha256=row['capture'],
                            image=f'{group}/{key}/android-pair.png'))
    full,cases=coverage(specs,events)
    changes=order_changes(out)
    body=['# Metal and Vulkan comparison', '',
          'Emulator captures verify appearance and behavior. Frame rate requires a physical Android phone.',
          'The [full table](pairs.csv) includes 8-bit RGB errors for every pair. '
          'System controls and independently sampled touch paths have contextual image errors and separate behavior checks.',
          '', '| Contact sheet | Pairs | Numeric checks | Highest gated mean error |',
          '| --- | ---: | ---: | ---: |']
    for group,rows in groups.items():
        current=json.loads((out/group/'android-metrics.json').read_text())
        need(current==rows,f'Rebuild the contact sheet for {group} using parity.py --read')
        with Image.open(out/group/'android-sheet.png') as sheet:
            columns=2 if len(rows)==4 else min(3,len(rows))
            need(sheet.size==(columns*698,805*((len(rows)+columns-1)//columns)),f'Bad sheet for {group}')
            sheet.verify()
        gates=[r['whole']['mae'] for r in rows if 'limits' in r]
        worst=f'{max(gates):.4f}' if gates else '—'
        body.append(f'| [{group}]({group}/android-sheet.png) | {len(rows)} | {len(gates)} | {worst} |')
    packets=event_traces.export(out,specs)
    body+=['','## Platform actions and game integration','',
           'The [telemetry index](telemetry/index.md) links ordered Flutter packets to their capture pairs. '
           'The JSON files exclude images, logs, identifiers for devices and share destinations.', '',
           'The game uses the Flutter week picker on Android. The chooser tests dismiss both share sheets '
           'without sending anything. Haptic tests check feedback requests. Physical feel needs a phone.','']
    for action in PLATFORM_CASES:
        links=[f"[{s['id']}]({s['group']}/{s['id']}/android-pair.png)" for s in cases['platform',action]]
        body.append(f'- **{action}** · '+', '.join(links))
    for kind,names in full.items():
        body+=['','## '+kind.capitalize()+' coverage','']
        for name in sorted(names):
            choices=cases.get(('still-'+kind,name),[])+cases[kind,name]
            links=[f"[{s['id']}]({s['group']}/{s['id']}/android-pair.png)" for s in choices[:4]]
            body.append(f'- **{name}** · '+', '.join(links))
    summary=dict(source=sources(),pairs=len(results),groups=len(groups),coverage={k:len(v) for k,v in full.items()},
                 numeric=sum(r['scope']=='numeric' for r in results),orderPixels=changes,
                 puffPixels=puff_changes(out),titlePixels=title_changes(out),
                 rivalBindings=rival_bindings(out),telemetry=packets)
    with (out/'pairs.csv').open('w',newline='') as f:
        writer=csv.DictWriter(f,fieldnames=list(results[0]))
        writer.writeheader()
        writer.writerows(results)
    (out/'contract.md').write_text('\n'.join(body)+'\n')
    (out/'summary.json').write_text(json.dumps(summary,indent=2)+'\n')
    print(json.dumps(summary,indent=2))


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out',type=Path,default=MEDIA)
    parser.add_argument('--inventory',action='store_true',help='Check the case plan without claiming any captures')
    args=parser.parse_args()
    specs=list(fixtures())
    need(len(specs)==len({s['id'] for s in specs}),'Repeated case name')
    if args.inventory:
        full,_=coverage(specs)
        print('Planned pairs',len(specs),{k:len(v) for k,v in full.items()})
    else:
        audit(args.out,specs)
