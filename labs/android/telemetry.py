"""Validate native events at the Flutter boundary, including platform error codes."""
from functools import cache
import json
import math
from pathlib import Path
import re

PREFIX = 'client.globe.'
FAULT = {'reason':str, 'pass':str, 'gpu_code':int, 'simulated':bool}
RESET = dict(FAULT, attempt=int, roster_size=int, bars=int, foreground_cast=bool,
             motion=bool, active=bool, thermal=int)
RECOVERED = dict(attempt=int, duration_ms=int, simulated=bool)
SCHEMAS = {'gpu_reset':RESET, 'renderer_failed':FAULT, 'renderer_recovered':RECOVERED}
GPU_NAMES = frozenset(SCHEMAS)
NUMBER = (int,float)
POSE = {f'{phase}_{key}':NUMBER for phase in ('start','end') for key in ('lat','lon','zoom','tilt','bearing')}
GESTURE = dict(kind=str,target=str,fingers=int,duration_ms=int,rubber_band=bool,cancelled=bool,
               duel=bool,pinch_exit=bool,coast=bool,panned=bool,pinched=bool,tilted=bool,rotated=bool,
               explored=bool,limit_feedback=bool,radar_changed=bool,**POSE)
SCHEMAS.update({
    'gesture':GESTURE,
    'flight':dict(phase=str,source=str,duration_ms=int),
    'duel':dict(phase=str,source=str,left_id=str,right_id=str),
    'sheet_active':dict(active=bool),
    'weather_shown':dict(city_id=str,effect=str),
    'cast':dict(action=str,phase=str,model=str),
    'load_failed':dict(source=str,reason=str,count=int),
    'quality_changed':{'mode':str,'from':str,'to':str,'requested_hz':int,'thermal':int},
    'thermal_changed':{'from':int,'to':int},
    'rate_changed':dict(from_hz=int,to_hz=int,reason=str,thermal=int,low_power=bool,active=bool),
    'frame_budget':dict(duration_ms=int,frames=int,over_budget=int,missed=int,requested_hz=int,
                        gpu_ms=NUMBER,max_ms=NUMBER,thermal=int),
})
OPTIONAL = {'gesture':dict(city_id=str),'flight':dict(city_id=str),
            'cast':dict(clip=str,cue=str,move=str,duration_ms=int)}
KINDS = {'tap','double_tap','pan','pinch','rotate','tilt'}
TARGETS = {'bar','label','marker','toy','empty','controls','inset'}
TIERS={'1x','2x','3x','3x_sky2x','3x_scene2x'}
FLIGHTS={'focus','back','double_tap','pose','home','light','skyline','bars'}
SOURCES={'tile_gibs','tile_eox','tile_local','clouds','goes','radar','wind','lightning','stations'}
REASONS={'timeout','network','http','rate_limit','invalid','decode','upload','stale','cache'}
ACTIONS={'place','play','interact','prepare','clear','preview','previewGauge','score','fill','unknown'}


@cache
def vocabulary():
    app=Path(__file__).resolve().parents[2]/'app'
    source=(app/'lib/globe/cast.dart').read_text()
    def names(enum):
        body=source.split('enum '+enum+' {',1)[1].split('}',1)[0]
        return set(re.findall(r"^  (\w+)(?:\('[a-z-]+'\))?[,;]",body,re.M))
    book=json.loads((app/'assets/cast/motion-catalog.json').read_text())
    ids=set(re.findall(r"^  city\w+\('([a-z-]+)'\)",source,re.M))
    return dict(city_id=ids,left_id=ids,right_id=ids,clip=names('CastClip'),
                move=names('CastInteraction'),model=names('CastModel')|set(book['pieces'])|{'unknown'},cue=set(book['cues']))
# Substitute only these results, never force a real device into a hang.
FAULTS = {'frame': ('command_error','frame',2),
          'clock': ('no_frame','display',0),
          'device': ('command_error','frame',-4),
          'surface': ('surface_lost','surface',-1000000000),
          'outdated': None}


def require(ok, why):
    if not ok:
        raise ValueError(why)


def check_packet(name,fields):
    types=SCHEMAS[name]
    optional=OPTIONAL.get(name,{})
    require(type(fields) is dict and len(fields)<=30 and types.keys()<=fields.keys()<=types.keys()|optional.keys(),
            f'{name} properties changed')
    for key,value in fields.items():
        kind=types.get(key,optional.get(key))
        checks=kind if isinstance(kind,tuple) else (kind,)
        # Reject bool-as-int, unbounded strings, raw coordinates and nested maps.
        require(type(value) in checks,f'{name} wrong type for {key}')
        if type(value) is str:
            require(re.fullmatch('[a-zA-Z0-9_+-]{1,64}',value),f'{name} unsafe {key}')
            if key in vocabulary():
                require(value in vocabulary()[key],f'{name} unregistered {key}')
        elif type(value) in (float,int):
            require(math.isfinite(value),f'{name} non-finite {key}')
    if 'duration_ms' in fields:
        require(fields['duration_ms']>=0,f'{name} negative duration')
    if 'thermal' in fields:
        require(-1<=fields['thermal']<=3,'Unexpected thermal class')
    if name=='gesture':
        require(fields['kind'] in KINDS and fields['target'] in TARGETS,'Unknown gesture')
        require(fields['fingers']>=1,'Missing gesture contact')
        require(not fields['pinch_exit'] or fields['duel'],'Exit outside duel')
        require(('city_id' in fields)==(fields['target'] in {'toy','marker','bar','label'}),
                'Unexpected gesture city')
        require(not fields['pinch_exit'] or fields['pinched'] and fields['rubber_band'] and not fields['coast'],
                'Pinch exit requires resistance and rules out coasting')
        require(not fields['coast'] or (not fields['cancelled'] and fields['kind'] not in ('tap','double_tap')),
                'Invalid gesture coast')
        for p in ('start_','end_'):
            require(-90.01<=fields[p+'lat']<=90.01 and -180.01<=fields[p+'lon']<=180.01 and
                    fields[p+'zoom']>0,'Camera coordinates outside globe')
    if name=='flight':
        require(fields['phase'] in {'start','finish','cancel'},'Unknown flight phase')
        require(fields['source'] in FLIGHTS and (fields['source']=='focus')==('city_id' in fields),
                'Invalid flight source or city')
        require(fields['phase']!='start' or fields['duration_ms']==0,'Nonzero flight start')
    if name=='duel':
        require(fields['phase'] in {'enter','settled','exit','cleared'},'Unknown duel phase')
        require(fields['source'] in {'button','pinch','replace','reset'},'Unknown duel source')
    if name=='cast':
        require(fields['phase'] in {'start','finish','cancel','reject'},'Unknown cast phase')
        require(fields['action'] in ACTIONS and (fields['action']!='unknown' or
                fields['phase']=='reject' and fields['model']=='unknown'),'Invalid cast action')
        finished=fields['phase'] in {'finish','cancel'}
        require(finished==('duration_ms' in fields) and (finished or 'cue' not in fields),
                'Wrong cast duration or unverified cue')
        require('clip' not in fields or fields['model']=='mascot' and fields['action'] in {'place','play'},
                'Unexpected clip')
        require('move' not in fields or fields['action'] in {'interact','previewGauge'},'Unexpected move')
    if name=='load_failed':
        require(fields['count']>0 and fields['source'] in SOURCES and fields['reason'] in REASONS,
                'Unknown or empty load error')
    if name=='quality_changed':
        require(fields['mode'] in {'automatic','full','efficient'} and fields['from'] in TIERS and
                fields['to'] in TIERS and fields['requested_hz']>0,'Invalid quality change')
    if name=='thermal_changed':
        require(-1<=fields['from']<=3 and -1<=fields['to']<=3 and fields['from']!=fields['to'],
                'Invalid thermal transition')
    if name=='rate_changed':
        before,after,reason=fields['from_hz'],fields['to_hz'],fields['reason']
        heat,saving=fields['thermal'],fields['low_power']
        require(before in (15,20,30,60,120) and before!=after,'Invalid previous rate or repeated request')
        if not fields['active']:
            resting=15 if heat>=2 else 20 if saving else 30
            valid={'idle':resting,'cool_start':15}
        elif heat>0:
            valid={'thermal':30 if heat==3 else 60}
        elif saving:
            valid={'low_power':60}
        else:
            valid={'display':60,'gpu_pressure':60,'recovery':60,'active':120}
            if before==60:
                valid['headroom']=120
        require(valid.get(reason)==after,'Inconsistent display request')
    if name=='frame_budget':
        # max_ms is a display interval, gpu_ms a mean GPU execution time.
        # Completions can cross the reporting boundary.
        require(fields['duration_ms']>=10000 and fields['frames']>=0 and fields['requested_hz']>0 and
                fields['over_budget']>=0 and fields['missed']>=0 and fields['frames']+fields['missed']>0 and
                fields['gpu_ms']>=0 and fields['max_ms']>=0,'Invalid active frame window')


def packets(records):
    for record in records:
        if record['type'] != 'telemetry':
            continue
        envelope = record['args']
        require(type(envelope) is dict and set(envelope)=={'event','properties'},
                'Wrong telemetry envelope')
        event, fields = envelope['event'],envelope['properties']
        require(type(event) is str and event.startswith(PREFIX), 'Invalid telemetry namespace')
        name = event[len(PREFIX):]
        require(name in SCHEMAS, 'Unknown globe event')
        check_packet(name,fields)
        yield name,fields


def validate(records, spec, side):
    all_events=list(packets(records))
    rates=[p for n,p in all_events if n=='rate_changed']
    require(all(x['to_hz']==y['from_hz'] for x,y in zip(rates,rates[1:])),
            'Nonconsecutive requested rates in a view')
    if spec.get('id')=='rate-cycle':
        edges=[p['active'] for p in rates]
        require(edges[-3:]==[False,True,False],f'Missing idle, wake or return to rest on {side}: {edges}')
        phases=[p['phase'] if n=='flight' else 'wake' if p['active'] else 'idle'
                for n,p in all_events if n in ('flight','rate_changed')]
        require(phases[-5:]==['idle','wake','start','finish','idle'],
                f'Missing pre-flight wake or unexpected clock change on {side}: {phases}')
    if spec.get('id') in ('thermal-cycle','thermal-active') and side=='android':
        temperatures=[(p['from'],p['to']) for n,p in all_events if n=='thermal_changed']
        active=spec['id']=='thermal-active'
        edges=[(0,1),(1,3),(3,0)] if active else [(0,1),(1,2),(2,3),(3,0)]
        require(temperatures==edges,f'Unexpected thermal edges {temperatures}')
        # Exercise both the critical cap while moving and the serious
        # threshold at rest. A warm request that stays at 60 is silent.
        after_edge=False
        transitions=[]
        for name,p in all_events:
            if name=='thermal_changed':
                after_edge=True
            if after_edge and name=='rate_changed' and p['active']==active:
                transitions.append((p['from_hz'],p['to_hz'],p['thermal']))
        expected=[(60,30,3),(30,60,0)] if active else [(30,15,2),(15,30,0)]
        require(transitions==expected,f'Incorrect thermal rate transitions {transitions}')
    events = [(name,fields) for name,fields in all_events if name in GPU_NAMES]
    kind = (spec.get('injectLoss',{}).get('kind') if side=='android' else
            spec.get('env',{}).get('RECOVERY_STUDY'))
    if kind in (None,'outdated'):
        require(not events,f'Unexpected {side} renderer event during normal operation')
        return []
    reason,stage,code = FAULTS[kind]
    count = spec['injectLoss'].get('count',1) if side=='android' else 1
    restart = spec.get('foregroundRetry',False)
    refused = count == 3
    expected = ['gpu_reset']*count
    if refused:
        expected.append('renderer_failed')
    if not refused or restart:
        expected.append('renderer_recovered')
    require([name for name,_ in events]==expected,f'Wrong {side} fault order or count')
    context = spec['recovery']
    for index,(name,fields) in enumerate(events):
        require(fields['simulated'], 'Synthetic GPU fault escaped as real telemetry')
        if name=='renderer_recovered':
            require(fields['attempt']==(1 if restart else count) and fields['duration_ms']>=0,
                    'Unexpected attempt or duration on recovery')
            continue
        require((fields['reason'],fields['pass'],fields['gpu_code'])==(reason,stage,code),
                f'Wrong {side} fault classification or signed error')
        if name=='gpu_reset':
            require(fields['attempt']==index+1 and -1<=fields['thermal']<=3 and fields['active'],
                    'Invalid retry, thermal or foreground state')
            for k in ('bars','roster_size','foreground_cast'):
                require(fields[k]==context[k], f'Wrong {side} scene state for {k}')
            require(not fields['motion'], 'Expected a settled camera before fault injection')
    return events


# One entry per committed finger-up, including a repeated selection.
GESTURES={
    'roof':[('tap','bar')], 'repeat-roof':[('tap','bar')]*2, 'miss':[('tap','empty')],
    'clear-selection':[('tap','bar'),('tap','empty')], 'guard':[],
    'controls':[('tap','controls')], 'double-tap':[('double_tap','empty')],
    'duel-name':[('tap','label')], 'duel-score':[('tap','label')], 'duel-column':[('tap','bar')],
    'toy':[('tap','toy')], 'marker':[('tap','marker')], 'zoom-limit':[('pinch','empty')],
    'pan':[('pan','empty')], 'radar-edge':[('pan','empty')],
    'explore':[('pan','empty')], 'pinch':[('pinch','empty')],
    'vertical':[('tilt','empty')], 'rebound':[('pinch','empty')], 'pinch-exit':[('pinch','empty')],
    'matched-return':[('pinch','empty')],
}


def compare_actions(a,b,spec):
    def select(rows,name):
        return [p for n,p in rows if n==name]
    # The two operating systems sample real fingers separately. Require
    # matching outcomes and the same camera at rest. Raw touch coordinates
    # are never part of the telemetry payload.
    taps=spec.get('gestures',GESTURES.get(spec.get('id')))
    left,right=(select(rows,'gesture') for rows in (a,b))
    require(len(left)==len(right),'Different native gesture counts')
    if taps is not None:
        for side in left,right:
            require([(t['kind'],t['target']) for t in side]==[tuple(v) for v in taps],
                    'Missing or misclassified gesture')
    for x,y in zip(left,right):
        require(x.keys()==y.keys(),'Gesture fields differ')
        require(all(x[k]==y[k] for k in x.keys()-POSE.keys()-{'duration_ms'}),
                'Gesture outcome differs')
        for key in POSE:
            moving=(x['kind'] not in ('tap','double_tap') and key.startswith('end_')
                    and spec.get('id')!='matched-return')
            diff=abs(x[key]-y[key])
            if key.endswith(('bearing','lon')):
                diff=abs((x[key]-y[key]+180)%360-180)
            limit=(.5 if key.endswith('zoom') else 9) if moving else .05
            require(diff<=limit,f'Gesture {key} differs by {diff}')
    for rows in a,b:
        key=spec.get('id')
        if key=='matched-return':
            phases=[p['phase'] if name=='duel' else 'lift' for name,p in rows if name in ('duel','gesture')]
            pinch=select(rows,'gesture')[0]
            require(phases==['enter','settled','exit','cleared','lift'] and pinch['pinch_exit']
                    and pinch['duel'] and not pinch['cancelled'] and pinch['fingers']==2,
                    'The animated duel must return before the held pinch lifts')
        if key=='explore':
            require(select(rows,'gesture')[0]['explored'],'Pan did not leave focus')
        if key=='radar-edge':
            require(select(rows,'gesture')[0]['radar_changed'],'Pan did not leave radar coverage')
        if key=='zoom-limit':
            require(select(rows,'gesture')[0]['rubber_band'],'No resistance below minimum zoom')
            require(not select(rows,'gesture')[0]['limit_feedback'],'Rebound occurred before lift')
        if key in ('marker','toy','duel-name','duel-score','duel-column'):
            city={'marker':'bangor','toy':'new-orleans'}.get(key,'buffalo')
            require(select(rows,'gesture')[0].get('city_id')==city,'Wrong visible hit target')
        if key=='active-window':
            windows=select(rows,'frame_budget')
            require(len(windows)==1 and windows[0]['frames']>0,'Expected one active budget')
            require(select(rows,'sheet_active')==[{'active':True},{'active':False}],'Duplicate sheet state')
        if key=='quality-cycle':
            modes=[]
            for p in select(rows,'quality_changed'):
                if not modes or modes[-1]!=p['mode']:
                    modes.append(p['mode'])
            require(modes==['efficient','full','automatic'],f'Unexpected requested mode sequence {modes}')
        if 'badLayers' in spec:
            loads=select(rows,'load_failed')
            expected=[dict(source=v,reason='decode',count=1) for v in spec['badLayers']]
            order=lambda p:p['source']
            require(loads[:len(expected)]==expected and sorted(loads[len(expected):],key=order)==sorted(expected,key=order),
                    'Expected a first and a coalesced load failure per layer')
    for name in ('flight','duel','sheet_active','weather_shown','cast','load_failed'):
        def actions(rows):
            result=[{k:v for k,v in fields.items() if k!='duration_ms'} for fields in select(rows,name)]
            if name=='load_failed' and 'badLayers' in spec:
                # The flush iterates a Swift dictionary and a C++ map.
                n=len(spec['badLayers'])
                return result[:n]+sorted(result[n:],key=lambda p:p['source'])
            return result
        ls,rs=actions(a),actions(b)
        require(ls==rs,f'Different {name} events: iOS {ls!s:.180}, Android {rs!s:.180}')
    # Heating and GPU pressure are local signals. The schema checks apply
    # independently, not a comparison of heat or clock samples.


def picker(records,spec,menu):
    found=[r['args'] for r in records if r['type']=='weekPicker']
    expected=[]
    if spec.get('group')=='menu':
        expected.append(dict(event='client.week_menu.opened',properties=dict(menu=menu)))
        if spec['id']=='week-three':
            expected.append(dict(event='client.week.selected',properties=dict(
                chosen_week=3,before=4,changed=True,chosen_past=True)))
        elif spec['id']=='week-closed':
            expected.append(dict(event='client.week_menu.closed',properties=dict(menu=menu)))
    require(json.dumps(found,sort_keys=True)==json.dumps(expected,sort_keys=True),
            f'Wrong {menu} picker events: {found!s:.230}')


def compare(left,right,spec):
    picker(left,spec,'system')
    picker(right,spec,'app')
    compare_actions(list(packets(left)),list(packets(right)),spec)
    ios = validate(left,spec,'ios')
    android = validate(right,spec,'android')
    require([n for n,_ in ios]==[n for n,_ in android], 'Different GPU events on native channels')
    for (name,a),(_,b) in zip(ios,android):
        # Platform codes and the rehearsal stage were checked above. Metal
        # has no VK_ERROR_SURFACE_LOST_KHR, so it rehearses frame loss there.
        independent = {'gpu_code','thermal','duration_ms'}
        if spec['injectLoss']['kind']=='surface':
            independent.update(('reason','pass'))
        require(all(a[k]==b[k] for k in a.keys()-independent), f'{name} state mismatch')


def check_vulkan(log,spec):
    config=spec['injectLoss']
    kind,count=config['kind'],config.get('count',1)
    state=spec['recovery']
    expected = 'lost clock' if kind=='clock' else 'VkResult '+str(
        -1000001004 if kind=='outdated' else FAULTS[kind][-1])
    require(re.findall('Study inject ([^\\r\\n]+)',log)==[expected]*count,
            'Unexpected fault injection')
    restored = re.findall(r'Device restored, (\d+) maps, (\d+) stamps',log)
    builds = count if kind in ('device','clock') else 0
    if count==3 and not spec.get('foregroundRetry'):
        builds=min(2,builds)
    require(restored==[(str(state['maps']),str(state.get('stamps',0)))]*builds,
            'Wrong Vulkan device, map or label replay count')
    recovered = kind!='outdated' and (count<3 or spec.get('foregroundRetry'))
    require(log.count('Replacement frame presented')==int(bool(recovered)),
            'Expected a completed replacement frame')
    require(log.count('Recovery paused until foreground')==int(count==3),
            'Lost renderer did not honor its retry budget')
    if recovered and builds:
        require('Earth frame settled' in log.rsplit('Replacement frame presented',1)[1],
                'No settled scene after restoration')


def metal_maps_ready(log,spec):
    layers={c[1]['layer'] for c in spec['commands'] if c[0]=='map'}
    _,marker,replacement=log.partition('Earth recovered after ')
    updated=set(re.findall(r'^Updated (\w+)',replacement,re.M))
    return bool(marker and len(layers)==spec['recovery']['maps'] and updated==layers)


def check_pair(metal,vulkan,spec):
    check_vulkan(vulkan,spec)
    problem=FAULTS[spec['env']['RECOVERY_STUDY']]
    require(metal.count('Earth reset ')==1 and
            'Earth reset %s %s code %d simulated true'%problem in metal and
            metal.count('Earth recovered after ')==1, 'Metal did not finish one simulated reset')
    count=spec['recovery']['maps']
    require(spec['env'].get('RECOVERY_MAPS')==(count or None),'Wrong simulator recovery map gate')
    if count:
        observations=re.findall(r'Earth study before simulation, .*observations (\d+)',metal)
        require(observations==[str(count)],'Metal fault preceded the complete weather input')
        require(metal_maps_ready(metal,spec),'Metal replacement did not restore the expected maps')
