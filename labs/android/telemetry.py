"""Validate native events at the Flutter boundary, including platform error codes."""
import re

PREFIX = 'client.globe.'
FAULT = {'reason':str, 'pass':str, 'gpu_code':int, 'simulated':bool}
RESET = dict(FAULT, attempt=int, roster_size=int, bars=int, foreground_cast=bool,
             motion=bool, active=bool, thermal=int)
RECOVERED = dict(attempt=int, duration_ms=int, simulated=bool)
SCHEMAS = {'gpu_reset':RESET, 'renderer_failed':FAULT, 'renderer_recovered':RECOVERED}
# Substitute only these results, never force a real device into a hang.
FAULTS = {'frame': ('command_error','frame',2),
          'clock': ('no_frame','display',0),
          'device': ('command_error','frame',-4),
          'surface': ('surface_lost','surface',-1000000000),
          'outdated': None}


def require(ok, why):
    if not ok:
        raise ValueError(why)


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
        types = SCHEMAS[name]
        require(type(fields) is dict and fields.keys()==types.keys(), f'{name} properties changed')
        for k,kind in types.items():
            # bool is an int subclass. The codec must preserve the distinction.
            require(type(fields[k]) is kind, f'{name} wrong type for {k}')
        yield name,fields


def validate(records, spec, side):
    events = list(packets(records))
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


def compare(left,right,spec):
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
    if count:
        observations=re.findall(r'Earth study before simulation, .*observations (\d+)',metal)
        require(observations==[str(count)],'Metal fault preceded the complete weather input')
        require(metal_maps_ready(metal,spec),'Metal replacement did not restore the expected maps')
