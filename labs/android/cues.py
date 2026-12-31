"""Paired Cast Studio v1 evidence derived from the bundled motion catalog."""
import json
from pathlib import Path

CATALOG=Path(__file__).resolve().parents[2]/'app/assets/cast/motion-catalog.json'
WEATHER_REWARDS=[f'big{effect}{actor}' for effect in ('Snow','Rain','Heat','Cold')
                 for actor in ('City','Hero')]

RIVAL_BEATS=('Stare','Flex','Slump','Shake')
RIVAL_AVATARS=('Bear','Bolt','Cactus','Drop','Penguin','Snowman','Sun','Yeti')
RIVAL_GROUPS={beat:'rivals-'+beat.lower() for beat in RIVAL_BEATS}
# The paired reference surface is 1206 pixels wide at 3x.
RIVAL_HEIGHT=402*27//100
TITLE_HEIGHT=402*53//100


def hits(book, name, slot='demo', reduced=False, through=None):
    entry=book[name]
    ticks=entry['impacts']
    if reduced:
        ticks=ticks[:1]
    return [dict(slot=slot,cue=name,index=i,tick=t,hit=t/600,seconds=entry['duration']/600,
                 reduced=reduced) for i,t in enumerate(ticks)
            if reduced or through is None or t<=through]


def paired_cases(case, cast, place):
    book=json.loads(CATALOG.read_text())['cues']
    companions={entry['propCue'] for entry in book.values() if 'propCue' in entry}
    roi=[46,347,1160,1410]

    def freeze(name, *, label=None, reduced=False, tick=None, solo=False, partner=None, group=None):
        entry=book[name]
        model='cityCincinnati' if entry['rig']=='city' else entry['rig']
        # Sample contact itself, including a half-stroke on the moving city.
        if tick is None:
            tick=(entry['impacts'] or [entry['still'] or entry['duration']//3])[0]
        if reduced:
            tick=0
        rival=name.startswith('duel') and model.endswith('Avatar')
        anchor=dict(y=.5,height=RIVAL_HEIGHT,fill=0) if rival else {}
        options=dict(cue=name)
        env=dict(CAST_DEMO='on',CAST_MODEL=model,CAST_CLIP='wave',CAST_TIME=tick/600,
                 CAST_CUE=name,CAST_FILL=0 if rival else .73,CAST_REDUCED=int(reduced),
                 CAST_AT=f'.5,.5,{RIVAL_HEIGHT}' if rival else '.5,.45,178',CAST_PLANE='card')
        # Omit required companions on the wire to verify automatic pairing.
        # A snow puff is opt-in. Also capture the exact same pose without it.
        if partner or (not solo and entry.get('optionalProp',False)):
            other=partner or entry['propCue']
            prop=book[other]['rig']
            options.update(prop=prop,propCue=other)
            env.update(CAST_PROP=prop,CAST_PROP_CUE=other)
        drawn=[name]
        if 'propCue' in entry and not solo:
            drawn.append(partner or entry['propCue'])
        actor=cast(**place(model,**anchor)[1],**options)
        if rival:
            helper=dict(castController=True,rivalryBeats=[group.removeprefix('rivals-')]) if group else {}
            return case(group or 'cue-rivals',label or 'cue-'+name,env=env,commands=[actor],roi=[36,755,1170,1460],
                        settleMs=1650,skinned=2,tracks=drawn,**helper,
                        expectedHits=hits(book,name,reduced=reduced,through=tick))
        group=('cue-controls' if label else 'cue-avatars' if model.endswith('Avatar') else
               'cue-city' if model.startswith('city') else 'cue-rewards' if model.endswith(('Badge','Trophy','Ticket'))
               else 'cues')
        return case(group,label or 'cue-'+name,env=env,commands=[actor],roi=roi,settleMs=1650,
                    skinned=len(drawn),tracks=drawn,expectedHits=hits(book,name,reduced=reduced,through=tick))

    # The icon gauge owns the title. Seek the exact impact, the cap,
    # the lettering and the final pose on the same 600 Hz timeline.
    title=dict(cue='titleBeat',prop='titleGauge',propCue='titleSet')
    meter=place('snowGauge',slot='title',y=.715,height=TITLE_HEIGHT,fill=0)[1]
    title_op=cast(**meter,**title)
    # Metal's fixed reel owns "demo". A second slot would draw the
    # live gauge on top of the fixed sample and restart its clock.
    fixed_op=cast(**dict(meter,slot='demo'),**title)
    title_roi=[39,731,1167,2006]
    for label,tick in [('before-title',227),('cue-titleBeat',228),('cap-title',384),
                       ('letters-title',535),('held-title',900),('quiet-title',0)]:
        reduced=label=='quiet-title'
        env=dict(CAST_DEMO='on',CAST_MODEL='snowGauge',CAST_CLIP='wave',
                 CAST_CUE=title['cue'],CAST_PROP=title['prop'],CAST_PROP_CUE=title['propCue'],
                 CAST_TIME=tick/600,CAST_FILL=0,CAST_REDUCED=int(reduced),
                 CAST_AT=f'.5,.715,{TITLE_HEIGHT}',CAST_PLANE='card')
        yield case('cue-title',label,env=env,commands=[fixed_op],roi=title_roi,
                   settleMs=1650,skinned=2,tracks=['titleBeat','titleSet'],
                   expectedHits=hits(book,'titleBeat',reduced=reduced,through=tick))

    for name in sorted(set(book)-companions-{'titleBeat'}):
        yield freeze(name)
        if name.startswith('duel'):
            yield freeze(name,label='quiet-'+name,reduced=True)
    # All 64 ordered pairs per beat, including mirrors. Keep the default
    # captures above as independent controls for the explicit bindings.
    for beat,group in RIVAL_GROUPS.items():
        for left in RIVAL_AVATARS:
            for right in RIVAL_AVATARS:
                yield freeze('duel'+beat+left,label=f'{beat.lower()}-{left}-{right}',
                             partner='rival'+beat+right,group=group)
        yield freeze('duel'+beat+'Bear',label='quiet-'+beat+'-Yeti',reduced=True,
                     partner='rival'+beat+'Yeti')
    yield freeze('drop',label='drop-solo',solo=True)
    yield freeze('drop',label='puff-airborne',tick=204)
    yield freeze('drop',label='no-puff-airborne',tick=204,solo=True)
    # This companion is mandatory. Let the catalog supply it. Check the
    # visible burst after contact as well as the exact authored hit.
    yield freeze('scoredBuffalo',label='bison-airborne',tick=264)
    yield freeze('scoredBuffalo',label='quiet-bison',reduced=True)
    for reward in WEATHER_REWARDS:
        yield freeze(reward,label='quiet-'+reward,reduced=True)
        if reward.endswith('City'):
            # The city's own six-second motion continues after the authored
            # take. Compare the same wing phase at +800 ms on both devices.
            yield freeze(reward,label='after-'+reward,tick=book[reward]['duration']+480)
    yield freeze('stamp',label='before-stamp',tick=251)
    yield freeze('stamp',label='after-stamp',tick=435)
    yield freeze('win',label='quiet-crown',reduced=True)
    yield freeze('drop',label='quiet-puff',reduced=True)
    yield freeze('fillPulseCold',label='quiet-meter',reduced=True)
    yield freeze('revealSeason',label='held-trophy',tick=1200)
    yield freeze('idleWobble',label='loop-city',tick=1581)

    # The real display clock, with no reel or synthetic tick. Use the
    # public Dart controller for some cases and the raw codec for others.
    def live(label, commands, expected, count=1, controller=False, settle=2100, **options):
        return case('cue-controls',label,commands=commands,roi=roi,settleMs=settle,
                    expectedHits=expected,skinned=count,castController=controller,**options)
    mascot=cast(**place(slot='hero')[1],cue='stamp',prop='stamp',propCue='stampStrike')
    crown=cast('play',slot='hero',clip='cheer',cue='win')
    stamp=hits(book,'stamp','hero')
    win=hits(book,'win','hero')
    reposition=cast(**dict(mascot[1],x=.54))
    def finish(action,cue):
        return ['wait',dict(action=action,cue=cue)]
    yield case('cue-title','hit-title',commands=[title_op,finish('place','titleBeat')],
               roi=title_roi,castController=True,skinned=2,settleMs=800,
               expectedHits=hits(book,'titleBeat','title'))
    # On one persistent slot, exercise both the automatic partner and
    # explicit changes between beats. The first switch case is a mirror.
    def sequence(left,switch):
        timeline=[]
        contacts=[]
        for index,beat in enumerate(RIVAL_BEATS):
            key='duel'+beat+left
            if beat=='Stare':
                operation=place(book[key]['rig'],slot='rivals',height=RIVAL_HEIGHT,y=.5,fill=0)[1]
            else:
                operation=dict(action='play',slot='rivals',clip='wave')
            if switch:
                right=RIVAL_AVATARS[RIVAL_AVATARS.index(left)-index]
                mate='rival'+beat+right
                operation.update(prop=book[mate]['rig'],propCue=mate)
            timeline.extend([cast(**operation,cue=key),finish(operation['action'],key)])
            contacts.extend(hits(book,key,'rivals'))
        label='switch-rivals-' if switch else 'live-rivals-'
        helper=dict(rivalryBeats=[beat.lower() for beat in RIVAL_BEATS]) if switch else {}
        return case('cue-rivals',label+left,commands=timeline,expectedHits=contacts,
                    castController=True,skinned=2,roi=[36,755,1170,1460],settleMs=800,**helper)
    for left in RIVAL_AVATARS:
        yield sequence(left,False)
        yield sequence(left,True)
    flex=cast(**place('bearAvatar',slot='rivals',height=RIVAL_HEIGHT,y=.5)[1],
              cue='duelFlexBear',prop='yetiAvatar',propCue='rivalFlexYeti')
    opening=[flex,finish('place','duelFlexBear')]
    impact=hits(book,'duelFlexBear','rivals')
    # Reproduce the 68 extra placements from the eight-city scene. Drive
    # moving frames, an unchanged repeat and a move after the take ends.
    moving=[flex]
    for i in range(1,65):
        step=cast(**dict(flex[1],x=.46+i*.001,y=.468+i*.0005,height=RIVAL_HEIGHT-16+i/4))
        moving.extend([step,['wait',16]])
    final=cast(**dict(flex[1],x=.53))
    moving.extend([step,finish('place','duelFlexBear'),step,final,final,['wait',1150]])
    yield live('rival-layout',moving,impact,2,controller=True,settle=800,layoutAcks=0)
    # Only the first request of each pair changes a setting. Test the
    # raw channel too, including the scene depth flag and anchor plane.
    settings=[*opening]
    current=flex[1]
    for change in (dict(fill=.24),dict(plane='globe'),dict(allowCityOverlap=True)):
        current=dict(current,**change)
        settings.extend([cast(**current),cast(**current)])
    yield live('layout-settings',settings,impact,2,settle=800,layoutAcks=3)
    # A second play supersedes the first without letting the dropped
    # take finish or leaking its contact, even when both use the same rig.
    slump=cast('play',slot='rivals',clip='wave',cue='duelSlumpBear',prop='yetiAvatar',propCue='rivalSlumpYeti')
    shake=cast('play',slot='rivals',clip='wave',cue='duelShakeBear',prop='bearAvatar',propCue='rivalShakeBear')
    yield live('rival-interrupt',[*opening,slump,shake,finish('play','duelShakeBear')],
               impact+hits(book,'duelShakeBear','rivals'),2,controller=True,settle=800)
    bison=cast(**place('cityBuffalo',slot='hero')[1],cue='scoredBuffalo')
    yield live('hit-bison',[bison,finish('place','scoredBuffalo')],
               hits(book,'scoredBuffalo','hero'),2,controller=True,settle=800)
    # No prop arguments on either controller. One contact must reach
    # GlobeCast.onHit while two skinned meshes share the primary clock.
    for reward in WEATHER_REWARDS:
        model='cityCincinnati' if reward.endswith('City') else 'mascot'
        primary=cast(**place(model,slot='hero')[1],cue=reward)
        timeline=[primary,finish('place',reward)]
        if reward.endswith('City'):
            # The physical screenshot command is asynchronous. Verify the
            # actual two-actor submission, contact and finish, then compare
            # removal. The fixed after- case preserves the occupied frame.
            timeline.append(cast('clear',slot='hero'))
            yield live('hit-'+reward,timeline,hits(book,reward,'hero'),0,controller=True,
                       settle=800,beforeClear=2)
        else:
            yield live('hit-'+reward,timeline,hits(book,reward,'hero'),2,controller=True,settle=800)
    yield live('hit-controller',[mascot,finish('place','stamp'),reposition,['wait',950],
                                crown,finish('play','win')],stamp+win,2,controller=True,settle=800)
    yield live('hit-restart',[mascot,finish('place','stamp'),cast('play',slot='hero',clip='wave',cue='stamp'),
                              finish('play','stamp')],stamp*2,2,settle=800)
    yield live('hit-replace',[mascot,cast(**place('weekTrophy',slot='hero')[1],cue='revealWeek'),
                              finish('place','revealWeek')],
               hits(book,'revealWeek','hero'),controller=True,settle=800)
    yield live('hit-cancel',[mascot,cast('clear',slot='hero')],[],0,controller=True)
    yield live('hit-interrupt',[mascot,crown,finish('play','win')],win,2,settle=800)
    bear=place('bearAvatar',slot='hero')
    yield live('hit-avatar',[bear,cast('play',slot='hero',clip='wave',cue='pickedBear'),
                             finish('play','pickedBear')],
               hits(book,'pickedBear','hero'),controller=True,settle=800)
    yield live('hit-preview',[cast('preview',model='snowBadge',value=True)],[])
    invisible=cast(**place('cityBuffalo',slot='hero',plane='location',x=-25,y=107)[1],cue='drop')
    yield live('hit-hidden',[invisible],[],0)
    # A malformed command is rejected synchronously. Missing or mismatched
    # assets are accepted and settle to the old clip, without a cue callback.
    bad=[dict(cue='file.cue'),dict(cue='a/b'),dict(cue=''),dict(cue='c'*65),
         dict(cue=4),dict(prop='crown'),dict(cue='stamp',prop='stamp'),
         dict(cue='stamp',propCue='stampStrike')]
    yield live('cue-reject',[mascot,*[cast('play',slot='hero',clip='wave',**a)+['cast'] for a in bad],
                             finish('place','stamp')],stamp,2,settle=800)
    quiet=dict(CAST_DEMO='off',CAST_TIME=0,CAST_REDUCED=1)
    # Wrong beat at the same duration and wrong rig must both fall back
    # to the single idle model and send no contact.
    for reason,track in [('beat','rivalSlumpYeti'),('rig','rivalFlexSun'),('role','duelFlexYeti')]:
        invalid=cast(**place('bearAvatar',slot='hero',height=RIVAL_HEIGHT,y=.5)[1],cue='duelFlexBear',
                     prop='yetiAvatar',propCue=track)
        yield live('wrong-rival-'+reason,[invalid],[],env=quiet)
    # Sharing a city skeleton never grants another city its signature.
    wrong=cast(**place('cityCleveland',slot='hero')[1],cue='scoredBuffalo')
    yield live('cue-wrong-city',[wrong],[],env=quiet)
    for label,badcue in [('cue-missing',dict(cue='missingMotion')),
                         ('cue-wrong-rig',dict(cue='drop')),
                         ('cue-mismatch',dict(cue='stamp',prop='crown',propCue='crownLift'))]:
        yield live(label,[cast(**place(slot='hero')[1],**badcue)],[],env=quiet)
    yield live('cue-posters',[cast(**place()[1],cue='stamp')],[],0,flat=1,
               env=dict(CAST_DEMO='flat',CAST_CUE='stamp',CAST_MODEL='mascot',
                        CAST_AT='.5,.45,178',CAST_PLANE='card',CAST_CLIP='wave',CAST_TIME=.7))
    # Simulate loss after the full contact, then draw both skins again.
    for reset in [freeze('stamp',label='hit-recovery',tick=380),
                  freeze('duelShakeBear',label='rival-recovery',tick=429,partner='rivalShakeBear')]:
        reset['env']['RECOVERY_STUDY']='frame'
        reset.update(injectLoss=dict(kind='device',commands=1),
                     recovery=dict(roster_size=-1,bars=0,foreground_cast=True,maps=0))
        yield reset


def validate_hits(records, spec):
    observed=[row['args'] for row in records if row['type']=='castHit']
    expected=spec.get('expectedHits',[])
    if observed!=expected:
        raise ValueError(f'Expected contacts {expected}, received {observed}')
    for contact in observed:
        if (any(type(contact[k]) is not int for k in ['index','tick']) or
                any(type(contact[k]) not in (int,float) for k in ['hit','seconds']) or
                type(contact['reduced']) is not bool):
            raise ValueError('Wrong castHit field type')
    weather=spec.get('id','').removeprefix('hit-') in WEATHER_REWARDS
    if 'layoutAcks' in spec or (spec.get('castController') and
                               (weather or spec.get('group') in ('cue-rivals','cue-title'))):
        # The owner must commit one contact and finish before the next
        # play or removal. A silent partner never claims the slot.
        owner=spec['commands'][0][1]['model']
        timeline=[]
        durations=[]
        for row in records:
            if row['type']=='castHit':
                timeline.append(('contact',row['args']['cue']))
            if row['type']=='telemetry' and row['args']['event']=='client.globe.cast':
                p=row['args']['properties']
                if p['model']!=owner:
                    raise ValueError('Wrong paired slot owner')
                timeline.append((p['action'],p['phase'],p.get('cue')))
                if 'layoutAcks' in spec and p['phase']=='finish':
                    durations.append(p['duration_ms'])
        beats=[]
        commands=spec['commands']
        if 'layoutAcks' in spec:
            # A successful channel reply for each frame is checked by
            # parity.verify. Only the original take owns a clock and hit.
            commands=commands[:1]
            if not durations or durations[0]<=0 or durations[1:]!=[0]*spec['layoutAcks']:
                raise ValueError(f'Unexpected placement lifetimes: {durations}')
        for command in commands:
            if command[0]!='cast':
                continue
            op=command[1]
            if op['action']=='clear':
                beats.append(('clear','finish',None))
            else:
                beats.extend([(op['action'],'start',None),('contact',op['cue']),
                              (op['action'],'finish',op['cue'])])
        if 'layoutAcks' in spec:
            beats.extend([('place','start',None),('place','finish',commands[0][1]['cue'])]*
                         spec['layoutAcks'])
        if timeline!=beats:
            raise ValueError(f'Missing or out-of-order paired contacts: {timeline}')
    if spec.get('id') in ('hit-recovery','rival-recovery'):
        sequence=[e['args']['event'] if e['type']=='telemetry' else e['type'] for e in records]
        if sequence.index('castHit')>=sequence.index('client.globe.gpu_reset'):
            raise ValueError('Expected one committed contact before device loss')
