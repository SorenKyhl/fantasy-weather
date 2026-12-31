#!/usr/bin/env python3
"""Export bounded packets from verified capture pairs in the globe lab's JSON format."""
import argparse
from collections import Counter
import json
from pathlib import Path

from checks import need, verify_pair
from parity import MEDIA, fixtures, reusable
import telemetry

# Keep per-view order. Each range in index.json starts a new view, so a
# pending activity in one case cannot be paired with the next case's finish.
SETS={
    'touch01': ('touch','redirect','after-drag'),
    'touch02': ('rain','storm','grip','invalid','hit-controller','hit-cancel',
                'hit-preview','tracking'),
    'touch03': ('reset-day','late-radar','hit-recovery'),
    'touch04': ('menu',),
    'share': ('share',),
}
SIDES=('ios','android')


def extract(records, group):
    list(telemetry.packets(records))
    if group=='share':
        # ShareResult is a reply, never invent a tracker event for it.
        outcomes=[r['args'] for r in records if r['type']=='ack:shareResult']
        need(outcomes==[{'completed':False}], 'Expected one cancelled share')
        return outcomes
    return [r['args'] for r in records if r['type'] in ('telemetry','weekPicker')]


def coverage(traces,side):
    rows=[r for batch,items in traces.items() if batch!='share' for r in items]
    counts=Counter(r['event'] for r in rows)
    # Metal's two laboratory loss modes both recover. Exhaustion is a
    # separate Android rehearsal. The iOS simulator has no heat override.
    skip={'renderer_failed'}
    if side=='ios':
        skip.add('thermal_changed')
    names={telemetry.PREFIX+k for k in telemetry.SCHEMAS.keys()-skip}
    names.update(('client.week_menu.opened','client.week.selected','client.week_menu.closed'))
    need(not names-counts.keys(),f'Missing {side} evidence for {sorted(names-counts.keys())}')
    def properties(name,key):
        return {r['properties'][key] for r in rows if r['event']==telemetry.PREFIX+name}
    for event,key,required in (
        ('gesture','target',{'bar','marker','label','toy','controls','empty'}),
        ('gesture','kind',{'tap','double_tap','pan','pinch'}),
        ('sheet_active','active',{True,False}),
        ('rate_changed','active',{True,False}),
        ('duel','phase',{'enter','settled','exit','cleared'}),
        ('flight','phase',{'start','finish'}),
        ('cast','phase',{'start','finish','cancel','reject'}),
        ('load_failed','source',{'clouds','goes','radar','wind','lightning'}),
    ):
        need(required<=properties(event,key),f'Incomplete {side} {event} {key} coverage')
    need(len(traces['share'])==2, 'Expected text and image share outcomes')
    return dict(sorted(counts.items()))


def export(out,specs):
    groups={key:[s for s in specs if s['group'] in scopes or s['id'] in scopes]
            for key,scopes in SETS.items()}
    traces={side:{key:[] for key in SETS} for side in SIDES}
    index=[]
    body=['# Globe telemetry', '',
          'The Android emulator checks images and behavior. Frame rate needs a real Android phone.',
          'Each JSON array preserves delivery order. The index gives zero-based offsets and counts per app launch.',
          'The iOS simulator stays at its own thermal state while the dedicated AVD cycles simulated heat.',
          'Share files contain method replies. Both share sheets were dismissed without choosing a target.',
          'The renderer failure after exhausting the retry budget is in the separate Android retry study.', '',
          '| Packet file | Capture pair | iOS rows | Android rows |',
          '| --- | --- | ---: | ---: |']
    for key,items in groups.items():
        for spec in items:
            name,group=spec['id'],spec['group']
            folder=out/group/name
            need(reusable(folder,spec),f'Missing or stale {name} evidence')
            metrics=json.loads((folder/'android-diff.json').read_text())
            verify_pair(folder,json.loads((folder/'spec.json').read_text()),metrics)
            where=f'{group}/{name}/android-pair.png'
            row=dict(case=name,file=key,image=where,capture=metrics['capture'])
            for side in SIDES:
                doc=json.loads((folder/(side+'.json')).read_text())
                need(0<=doc['eventsAtReady']<=len(doc['events']), 'Missing journal boundary')
                batch=extract(doc['events'],group)
                target=traces[side][key]
                row[side]=dict(offset=len(target),count=len(batch))
                target.extend(batch)
            index.append(row)
            body.append(f"| [{key}]({key}.json) · [iOS]({key}-ios.json) | [{name}](../{where}) | "
                        f"{row['ios']['count']} | {row['android']['count']} |")
    summary={side:coverage(traces[side],side) for side in SIDES}
    destination=out/'telemetry'
    destination.mkdir(exist_ok=True)
    def write(key,value):
        (destination/(key+'.json')).write_text(json.dumps(value,indent=2)+'\n')
    for side in SIDES:
        for key,payload in traces[side].items():
            write(key+('-ios' if side=='ios' else ''),payload)
    write('index',dict(packets=summary,pairs=index))
    (destination/'index.md').write_text('\n'.join(body)+'\n')
    return summary


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out',type=Path,default=MEDIA)
    args=parser.parse_args()
    print(json.dumps(export(args.out,list(fixtures())),indent=2))
