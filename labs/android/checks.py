"""Acceptance criteria for paired evidence. Values are in 8-bit sRGB units."""
import json
import math
import re
import numpy as np
from PIL import Image
from proof import sources
import telemetry
from cues import RIVAL_GROUPS, validate_hits

# Mean absolute RGB error, 99th percentile channel error, mean error inside
# the subject rectangle when one is specified. Native font rasterization and
# unfrozen animation are separate from the fixed-frame shading comparisons.
LIMITS = {
    'earth': (.15, 3, None), 'clouds': (.2, 4, None), 'camera': (.9, 12, None),
    'tiles': (.45, 6, None), 'atlas': (.45, 7, None), 'maps': (.5, 7, None),
    'weather': (.95, 10, 1.2), 'bars': (.2, 3, None), 'duel': (.4, 6, .65),
    'segments': (.9, 12, 1.5), 'sheet': (1.8, 32, 3.5), 'quality': (.85, 10, None),
    'models': (.2, 3, .4), 'city-objects': (.2, 3, .4), 'clips': (.2, 3, .4),
    'interact': (.2, 3, .4), 'placement': (.35, 6, .7), 'cast-channel': (2.5, 48, 6),
    'touch': (.65, 8, None), 'haptics': (.65, 8, None), 'diagnostics': (1., 14, None),
    'preview': (.85, 10, 2.6),
    'matched': (1.5, 24, None),
    'ordering': (.4, 6, .85),
    'decode': (.2, 3, .4),
    'recovery': (.4, 6, .85),
    'cues': (.2, 3, .4), 'cue-city': (.2, 3, .4),
    'cue-rewards': (.2, 3, .4), 'cue-avatars': (.2, 3, .4),
    'cue-controls': (.35, 6, .7), 'cue-rivals': (.2, 3, .4), 'cue-title': (.2, 3, .4),
    **{group:(.2, 3, .4) for group in RIVAL_GROUPS.values()},
    'tracking': (.85, 10, None),
}
# Do not use similarity to claim equivalence of a system sheet, OS chrome
# or two independent HID sampling clocks. Their raw differences are retained.
CONTEXT = {
    'share-text': 'native share sheets', 'share-card': 'native share sheets',
    'week': 'platform safe areas and overlays', 'week-tap': 'platform safe areas and overlays',
    'week-pan': 'platform safe areas and independent gesture sampling',
    'week-recovery': 'platform safe areas and overlays',
    'week-menu': 'native iOS menu and Flutter fallback on Android',
    'week-closed': 'platform safe areas after dismissing the week picker',
    'week-three': 'platform safe areas and overlays',
    'pan': 'independent OS motion sampling', 'explore': 'independent OS motion sampling',
    'radar-edge': 'independent OS motion sampling',
    'pinch': 'independent OS motion sampling', 'vertical': 'independent OS motion sampling',
}


def need(valid, detail):
    if not valid:
        raise ValueError(detail)


def values(records, name):
    return [e['args'] for e in records if e['type']==name]


def check_device(ios, android):
    versions=set()
    for platform,log in [('ios',ios),('android',android)]:
        readings=log.get('device',{})
        need(set(readings)=={'before','attached','after'}, 'Incomplete engine lifecycle')
        fields=readings['before']
        need(readings['attached']==fields==readings['after'], 'Device changed with globe lifetime')
        need(set(fields)=={'platform','device_model','os_version','app_version','app_build'},
             'Unexpected device context keys')
        need(all(isinstance(v,str) and v.strip() for v in fields.values()), 'Expected strings only')
        need(fields['platform']==platform, 'Wrong platform')
        build=fields['app_build']
        version,_,suffix=fields['app_version'].partition('+')
        need(version and build.isdecimal() and suffix==build, 'Invalid version and build')
        versions.add(fields['app_version'])
    need(len(versions)==1, 'Different test builds')


def state(records):
    return next((r for r in reversed(records) if r['type'] in ('anchors','moving')), None)


def stationary(first,last):
    if not first or not last or first['type']!='anchors' or last['type']!='anchors':
        return False
    a,b=first['args'],last['args']
    return bool(a) and len(a)==len(b) and all(
        all(x[k]==y[k] for k in ('id','index','visible')) and
        math.hypot(x['x']-y['x'],x['y']-y['y'])<.01 for x,y in zip(a,b))


def check_terrain(pixels):
    # Compare each side independently. Identical blank discs with bright
    # markers could otherwise score a perfect image match.
    bright=pixels.max(axis=2)
    need((bright>12).mean()>.85 and bright.std()>5, 'Missing terrain behind the markers')
    green=(pixels[:,:,0]<40)&(pixels[:,:,1]>180)&(pixels[:,:,2]<40)
    need(green.mean()<.0001, 'Unexpected green blocks on the globe')


def compare_events(left, right, spec):
    for records in (left,right):
        validate_hits(records,spec)
        if spec.get('id')=='late-radar':
            need(values(records,'loadReported')==['radar'] and len(values(records,'ack:map'))==6,
                 'Expected one rejected radar and six accepted uploads')
            sequence=[(name,p.get('source')) for name,p in telemetry.packets(records)
                      if name in ('load_failed','gpu_reset','renderer_recovered')]
            need(sequence==[('load_failed','radar'),('gpu_reset',None),('renderer_recovered',None)],
                 'Wrong order or count of rejected radar and graphics recovery')
        if 'badLayers' in spec:
            need(values(records,'loadReported')==[layer for layer in spec['badLayers'] for _ in range(2)],
                 'The native map error must suppress duplicate Dart telemetry')
    telemetry.compare(left,right,spec)
    # Motion can begin before or after the acknowledgement. The event
    # payloads and resulting public state must agree in either ordering.
    for name in sorted({e['type'] for e in left+right}):
        need(not name.startswith('_'), f'Internal event leaked to the controller: {name}')
        if name in ('moving','anchors','ack:measure','telemetry','weekPicker'):
            continue
        a,b = (values(x,name) for x in (left,right))
        if name == 'attach':
            for config in a+b:
                config['effects'] = sorted(config['effects'])
        need(a==b, f'{name} mismatch, iOS {a!s:.640}, Android {b!s:.640}')
    for records in (left,right):
        for event in records:
            if event['type'] in ('moving','showControls','explore'):
                need(event['args'] is None, 'Unexpected arguments on '+event['type'])
        for command in spec['commands']:
            if len(command)>2:
                need(command[2] in values(records,'reject:'+command[0]), 'Unexpected error code')
        if spec['id']=='redirect':
            need(values(records,'pair')==[dict(state='settled',left='chicago',right='kansas-city')],
                 'Stale pair event after redirect')
        if spec['id']=='before-draft':
            need(state(records)==dict(type='anchors',args=[]), 'Expected an empty roster')
        if spec['id'] in ('empty-day','empty-night','after-landing','surface-night','reset-day','lost-clock'):
            last=state(records)
            need(last and last['type']=='anchors' and len(last['args'])==16 and
                 all(p['visible'] for p in last['args']), 'Missing empty-week markers')
        if spec['id']=='reserve':
            rows = values(records,'anchors')[-5:]
            need(len(rows)==5 and all(len(row)==16 for row in rows),
                 'Expected a fresh projection for each placement and clear')
            visible = [sum(c['visible'] for c in row) for row in rows]
            need(visible==[16,0,16,0,16], f'Reserved row sequence {visible}')
            need(all([(a['id'],a['x'],a['y']) for a in row] ==
                     [(a['id'],a['x'],a['y']) for a in rows[0]] for row in rows),
                 'Reserving a row moved its roof')
        if spec['group']=='share':
            need(values(records,'shareError')==['share_arguments']*3+['share_busy'],
                 'Share arguments and busy checks did not complete')
            kind=spec['id'].removeprefix('share-')
            need(values(records,'chooser')==[kind] and values(records,'ack:shareResult')==[{'completed':False}],
                 'Missing share presentation or cancellation')
        if spec['group'] in ('target','matched','menu'):
            if spec['group']!='matched':
                need(values(records,'gameStartup')==['client.globe.ready'],
                     'Expected the game tracker to receive exactly one globe startup')
            need(values(records,'weekHeight')==[320], 'Sample did not start with five rows')
            touches=[cmd[1] for cmd in spec['commands'] if cmd[0]=='touch']
            need(values(records,'awaitInput')==values(records,'ack:touch')==touches,
                 'Sample did not receive the scripted gestures')
            poses=values(records,'anchors')
            need(len(poses)==len(touches)+1 and len(poses[0])==16 and
                 {p['index'] for p in poses[0]}==set(range(16)) and
                 len({p['id'] for p in poses[0]})==16 and all(p['visible'] for p in poses[0]),
                 'Missing sample roofs or a post-gesture snapshot')
            weather=values(records,'gameWeather')
            need(len(weather)==len(poses) and
                 set(weather[0])=={'clouds','goes','radar','lightning','wind'} and
                 all(v==weather[0] for v in weather), 'Missing or changing weather during sample')
            weeks = [4,4,3] if spec['id']=='week-three' else [4]*len(poses)
            need(values(records,'gameWeek')==weeks, 'Wrong week after input')
            if spec['id'] in ('week-tap','matched-city','matched-recovery','week-recovery'):
                need(values(records,'gameCity')==[None,'Seattle'],'Sample tap did not open Seattle')
            if spec['id']=='week-pan':
                need(len(poses)==2 and poses[0]!=poses[1] and values(records,'gameCity')==[None,None],
                     'The sample overlay intercepted the pan')
            if spec['group']=='matched':
                opened = spec['id'] in ('matched-duel','matched-return')
                returned = spec['id']=='matched-return'
                duel = [None, 0]+([None] if returned else []) if opened else [None]*len(poses)
                need(values(records,'gameDuel')==duel,
                     'Row tap or pinch did not change the game duel')
                stages = (['settled'] if opened else [])+(['cleared'] if returned else [])
                need(values(records,'gamePair')==[[stage,'buffalo','cleveland'] for stage in stages],
                     'Native pair and row disagree')
        if spec['id']=='bar-route':
            events = [(e['metric'],e['period']) for e in values(records,'bars')]
            need(events==[('snow','week'),('snow','season'),('temperature','season'),
                          ('rain','season'),('rain','week')], 'Missing or duplicated native metric event')
        if spec['id']=='route':
            result, = values(records,'ack:measure')
            need(result and result['durationSeconds']==16 and result['warmupSeconds']==1.5 and
                 result['totals']['submitted']>0, 'No measurement result')
        if spec['group']=='touch':
            touches=[cmd[1] for cmd in spec['commands'] if cmd[0]=='touch']
            need(touches and values(records,'awaitInput')==values(records,'ack:touch')==touches,
                 'Native view did not receive the scripted gestures')
            idx = next(i for i,r in enumerate(records) if r['type']=='awaitInput')
            after = records[idx+1:]
            if spec['id'] in ('roof','repeat-roof','clear-selection','miss','double-tap'):
                selected=[dict(id='bangor',index=14,roster='opponent')]
                if spec['id']=='clear-selection':
                    selected.append(dict(index=-1,roster=None))
                if spec['id'] in ('miss','double-tap'):
                    selected=[]
                need(values(after,'city')==selected, 'Wrong selection sequence after taps')
                if spec['id']!='double-tap':
                    # A held finger can span a render tick and briefly post
                    # moving. Compare the actual settled camera projection.
                    first=state(records[:idx])
                    need(stationary(first,state(records)),
                         'A single tap moved the camera')
            if spec['id']=='guard':
                need(not any(r['type'] in ('moving','explore','city') for r in after),
                     'Gesture escaped the sheet inset')
            if spec['id']=='radar-edge':
                need(values(after,'nearRadar')==[False], 'Expected a single exit from radar coverage')
            if spec['id'] in ('pan','pinch','explore','double-tap','radar-edge'):
                need(values(after,'moving') and values(after,'anchors'),
                     'A gesture failed to start moving or settle')
                a,b=state(records[:idx]),state(after)
                need(a and b and a['type']==b['type']=='anchors' and not stationary(a,b),
                     'No projection change after a gesture')
            if spec['id'] in ('rebound','vertical','pinch-exit'):
                phases = [r['state'] for r in values(records,'pair')]
                expected = ['settled','cleared'] if spec['id']=='pinch-exit' else ['settled']
                need(phases==expected, f'Unexpected gesture result {phases}')
    a,b=state(left),state(right)
    if not a and not b:
        return None
    need(a and b and a['type']==b['type'], 'One side still moving')
    if a['type']=='moving':
        need('pair' in spec.get('expect',()), 'No settled anchors')
        return None
    need(len(a['args'])==len(b['args']), 'Anchor count changed')
    errors=[]
    for x,y in zip(a['args'],b['args']):
        need(all(x[k]==y[k] for k in ('id','index')), 'Wrong city anchor')
        if spec['id'] not in CONTEXT:
            need(x['visible']==y['visible'], 'Visibility changed for '+x['id'])
        for field in ('x','y'):
            error=abs(x[field]-y[field])
            need(math.isfinite(error), 'Non-finite projected position')
            errors.append(error)
    peak=max(errors,default=0.)
    if spec['id'] not in CONTEXT:
        need(peak<=1., f'Anchor discrepancy {peak:.3f} logical points')
    return round(peak,6)


def verify_pair(folder, spec, metrics):
    ios,android=[json.loads((folder/(side+'.json')).read_text()) for side in ('ios','android')]
    source = sources()['game' if spec.get('game') else 'renderer']
    for log in (ios,android):
        need(log.get('source')==source, 'Stale study. Rebuild and recapture both sides.')
        need(log['pixels']==[1206,2622] and log['density']==3, 'Unexpected study viewport')
    metrics['source'] = source
    if spec.get('deviceContext'):
        check_device(ios,android)
    metal='\n'.join((folder/p).read_text(errors='replace') for p in ('ios.err','ios.log'))
    vk=(folder/'android.log').read_text(errors='replace')
    need('Metal API Validation Enabled' in metal and 'Earth ready' in metal,'No validated Metal frame')
    need('Vulkan validation on' in vk and 'View disposed' in vk and
         re.search(r'Snowfall: Vulkan .+, \d+x\d+, ASTC [01]',vk), 'No validated Vulkan view lifecycle')
    need('sending message to a Handler on a dead thread' not in vk, 'Callback after looper exit')
    for pattern,log in [(r'Validation Error|failed assertion|Earth frame failed|Earth startup:|Unhandled Exception',metal),
                        (r'VUID-|VALIDATION: .*?(?:Error|Warning)|E (?:flutter|Snowfall)|FATAL EXCEPTION|Unhandled Exception|MissingPluginException',vk)]:
        bad=re.search('^.*(?:'+pattern+').*$',log,re.M)
        need(not bad,bad.group(0)[:256] if bad else '')
    if spec.get('portableTextures'):
        need('ASTC 0, SNORM wind 0' in vk, 'Portable texture path was not exercised')
    if 'recovery' in spec:
        telemetry.check_pair(metal,vk,spec)
    if spec['id'] in ('before-draft','empty-day','empty-night','after-landing',
                      'surface-night','reset-day','lost-clock'):
        for side in ('ios','android'):
            with Image.open(folder/(side+'.png')) as screen:
                check_terrain(np.asarray(screen.crop(spec['roi']).convert('RGB')))
    if spec['id'] in ('empty-landing','after-landing','reset-landing'):
        model=re.search(r'Cast mascot (\d+) triangles',metal)
        need(model and int(model[1])>0 and f'Cast 1 skinned, 0 still, {model[1]} triangles' in vk,
             'Missing landing mesh before clearing the slot')
    if spec['group'] in ('tiles','atlas'):
        remote=148 if spec['group']=='atlas' else 0
        need(f'Earth frame settled, 6 detail, {remote} remote' in vk, 'Incomplete Vulkan detail')
        need(f'Earth detail {remote} pages, 0 fetched, {remote} cached, 0 unavailable' in metal,
             'Incomplete Metal atlas or non-deterministic download')
    if spec['group'] in ('city-objects','models','clips') and spec['skinned']==1:
        model=spec['env']['CAST_MODEL']
        n=re.search(r'Cast '+re.escape(model)+r' (\d+) triangles',metal)
        need(n and int(n[1]) and f'Cast 1 skinned, 0 still, {n[1]} triangles' in vk,
             'Missing or mismatched mesh for '+model)
    if 'skinned' in spec:
        meshes=re.findall(r'Cast (\d+) skinned, (\d+) still, (\d+) triangles',vk)
        need(meshes and tuple(map(int,meshes[-1][:2]))==(spec['skinned'],spec.get('flat',0)),
             'Cast did not reach the expected draw count')
        if spec['group']=='cue-title':
            # Studio publishes 23,084 gauge triangles plus 12,402 for
            # the name plates. A second gauge is also two actors.
            need(int(meshes[-1][2])==23084+12402,'Missing title geometry')
        if 'beforeClear' in spec:
            need(any(int(n)==spec['beforeClear'] and flat=='0' and int(triangles)>0
                     for n,flat,triangles in meshes[:-1]),'Expected both actors before removal')
    if 'haptics' in spec:
        strengths = [round(float(s),2) for s in re.findall(r'Haptic \d+ strength ([.\d]+)',vk)]
        need(strengths==list(spec['haptics']), f'Haptic requests {strengths} vs {spec["haptics"]}')
    if spec['group']=='sheet':
        animation = re.findall(r'sheet (\d), (\d+) clouds, (\d+) particles',vk)
        need(animation and any(r[2]!='0' for r in animation), 'Weather never appeared')
        if spec['id']!='waiting':
            need(('1','0','0') in animation,'The sheet did not stop local weather')
        if spec['id']=='after-drag':
            need(animation[-1][0]=='0' and int(animation[-1][2])>0,'Weather never resumed')
    metrics['anchorMaxPoints']=compare_events(ios['events'],android['events'],spec)
    if 'expectedHits' in spec:
        metrics['contactTicks']=[row['tick'] for row in values(android['events'],'castHit')]
    if spec['id'] in CONTEXT:
        metrics['contextOnly']=CONTEXT[spec['id']]
    else:
        mae,p99,detail=LIMITS[spec['group']]
        metrics['limits']=dict(mae=mae,p99=p99,detail=detail)
        need(metrics['whole']['mae']<=mae and metrics['whole']['p99']<=p99, 'Whole image outside tolerance')
        if detail and 'roi' in spec:
            need(metrics['detail']['mae']<=detail, 'Subject rectangle outside tolerance')
    metrics['verified']=True
