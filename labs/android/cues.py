"""Paired Cast Studio v1 evidence derived from the bundled motion catalog."""
import json
from pathlib import Path

CATALOG=Path(__file__).resolve().parents[2]/'app/assets/cast/motion-catalog.json'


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

    def freeze(name, *, label=None, reduced=False, tick=None, solo=False):
        entry=book[name]
        model='cityCincinnati' if entry['rig']=='city' else entry['rig']
        # Sample contact itself, including a half-stroke on the moving city.
        if tick is None:
            tick=(entry['impacts'] or [entry['still'] or entry['duration']//3])[0]
        if reduced:
            tick=0
        options=dict(cue=name)
        env=dict(CAST_DEMO='on',CAST_MODEL=model,CAST_CLIP='wave',CAST_TIME=tick/600,
                 CAST_CUE=name,CAST_FILL=.73,CAST_REDUCED=int(reduced),
                 CAST_AT='.5,.45,178',CAST_PLANE='card')
        # Omit required companions on the wire to verify automatic pairing.
        # A snow puff is opt-in. Also capture the exact same pose without it.
        if not solo and entry.get('optionalProp',False):
            options.update(prop=entry['prop'],propCue=entry['propCue'])
            env.update(CAST_PROP=entry['prop'],CAST_PROP_CUE=entry['propCue'])
        drawn=[name]
        if 'propCue' in entry and not solo:
            drawn.append(entry['propCue'])
        actor=cast(**place(model)[1],**options)
        group=('cue-controls' if label else 'cue-avatars' if model.endswith('Avatar') else
               'cue-city' if entry['rig']=='city' else 'cue-rewards' if model.endswith(('Badge','Trophy','Ticket'))
               else 'cues')
        return case(group,label or 'cue-'+name,env=env,commands=[actor],roi=roi,settleMs=1650,
                    skinned=len(drawn),tracks=drawn,expectedHits=hits(book,name,reduced=reduced,through=tick))

    for name in sorted(set(book)-companions):
        yield freeze(name)
    yield freeze('drop',label='drop-solo',solo=True)
    yield freeze('drop',label='puff-airborne',tick=204)
    yield freeze('drop',label='no-puff-airborne',tick=204,solo=True)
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
    for label,badcue in [('cue-missing',dict(cue='missingMotion')),
                         ('cue-wrong-rig',dict(cue='drop')),
                         ('cue-mismatch',dict(cue='stamp',prop='crown',propCue='crownLift'))]:
        yield live(label,[cast(**place(slot='hero')[1],**badcue)],[],env=quiet)
    yield live('cue-posters',[cast(**place()[1],cue='stamp')],[],0,flat=1,
               env=dict(CAST_DEMO='flat',CAST_CUE='stamp',CAST_MODEL='mascot',
                        CAST_AT='.5,.45,178',CAST_PLANE='card',CAST_CLIP='wave',CAST_TIME=.7))
    # Simulate loss after the full contact, then draw both skins again.
    reset=freeze('stamp',label='hit-recovery',tick=380)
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
    if spec.get('id')=='hit-recovery':
        sequence=[e['args']['event'] if e['type']=='telemetry' else e['type'] for e in records]
        if sequence.index('castHit')>=sequence.index('client.globe.gpu_reset'):
            raise ValueError('Expected one committed contact before device loss')
