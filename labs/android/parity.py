#!/usr/bin/env python3
"""Drive the same channel sequence on an explicit iOS simulator and Android emulator.

The host option is a separate Vulkan development check. It cannot satisfy an
Android gate. All media stays local. The script never boots or erases devices.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
from collections import Counter, deque
import datetime as dt
from hashlib import sha256
import io
import json
import os
from pathlib import Path
import re
import signal
import subprocess as sp
import time
import device_log
import cues as studio
import telemetry
import numpy as np
from PIL import Image, ImageDraw, ImageCms
from checks import verify_pair
from proof import sources
from touch import PINCHES, android_actions, ios_actions

ROOT = Path(__file__).resolve().parents[2]
MEDIA = Path(os.environ.get('GLOBE_MEDIA', Path.home()/'orchestrate/fantasy-weather/media/android'))
APP = 'com.mcmackmedia.fantasysnowfall'
BASE = ['network', 'rotation', 'cities', 'radar', 'lightning']
PREVIEW_PIECES = ('titleGauge','snowDump','rainBurst','heatShimmer','coldSnap')


def case(group, name, pose=(25,-73,1), utc='2026-12-27T19:15:00Z', seconds=2.375,
         disable=BASE, commands=(), quality='full', **options):
    return dict(group=group, id=name, pose=pose, utc=int(dt.datetime.fromisoformat(
        utc.replace('Z', '+00:00')).timestamp()), seconds=seconds, disable=disable,
        commands=commands, quality=quality, **options)


def catalog():
    code = (ROOT/'app/lib/globe/city.dart').read_text()
    data = []
    for kind,name,state,lat,lon in re.findall(
            r"City(\.opponent|\.neutral)?\('([^']+)', '([A-Z]+)', ([-.0-9]+), ([-.0-9]+)\)", code):
        data.append(dict(name=name, id=re.sub('[^a-z0-9]+','-',name.lower()), state=state,
                         latitude=float(lat), longitude=float(lon),
                         roster={'':'mine','.opponent':'opponent','.neutral':'none'}[kind]))
    if len(data) != 72: raise ValueError('Catalog parser is out of sync with Dart')
    return data


def cast_models():
    source=(ROOT/'app/lib/globe/cast.dart').read_text()
    enum=source.split('enum CastModel {',1)[1].split(';',1)[0]
    models=re.findall(r"^  (\w+)(?:\('([a-z-]+)'\))?[,;]?$",enum,re.M)
    names=[name for name,_ in models]
    ids=[key for _,key in models if key]
    pool=[city['id'] for city in catalog()]
    packets={p.stem for p in (ROOT/'app/assets/cast').glob('*.cast')}
    # A companion can ship before its standalone CastModel is exposed.
    # Only catalogued pieces may exist outside the public model enum.
    pieces=set(json.loads((ROOT/'app/assets/cast/motion-catalog.json').read_text()).get('pieces',{}))
    if (ids!=pool or len(set(names))!=len(names) or set(names)|pieces!=packets or
            len(set(names)-pieces)-len(ids)!=14):
        raise ValueError('CastModel, the city pool and assets disagree')
    return names


def fixtures():
    night = '2026-12-27T06:15:00Z'
    yield case('earth','day',disable=BASE+['clouds'])
    yield case('earth','night',utc=night,disable=BASE+['clouds'])
    yield case('clouds','clouds')
    yield case('clouds','clouds-night',utc=night)
    # Isolate camera from tile selection and use the non-capture path for events.
    camera = dict(mode='offline', disable=['network','rotation','detail','radar','lightning'],
                  settleMs=1750, expect=['anchors'])
    yield case('camera','matchup',commands=[['pose','not-a-pose','pose'],['pose','home'],
        ['rosters']], **camera)
    yield case('camera','focus',commands=[['pose','home'],['wait',1400],['focus',0]],
               **{**camera,'expect':['anchors','moving','city']})
    yield case('camera','return',commands=[['pose','home'],['wait',1400],['focus',14],
        ['wait',1200],['offset',[0,.13]],['wait',550],['offset',[0,0]],['back'],['back']],**camera)
    yield case('camera','offset',commands=[['offset',[.05,-.085]]],**camera)
    yield case('camera','center',commands=[['focus',3],['clear'],['home']],**camera)
    yield case('camera','tilt',pose=(44.8,-68.82,5.8),commands=[['clean']],**camera)
    yield case('camera','dusk',commands=[['light','dusk']],**camera)
    yield case('camera','skyline',commands=[['skyline']],**{**camera,'settleMs':2250})


    tiles=BASE+['clouds']
    yield case('tiles','tile-gulf',pose=(29,-92.6,4.97),disable=tiles,settleMs=2100)
    yield case('tiles','tile-metro',pose=(37.77,-122.42,100),disable=tiles,settleMs=2100)
    yield case('tiles','tile-lights',pose=(41.96,-87.93,19),utc=night,disable=tiles,settleMs=2100)
    yield case('tiles','dateline',pose=(51.55,179.98,7),disable=tiles,settleMs=2100)
    yield case('atlas','sentinel',pose=(37.77,-122.42,100),disable=tiles[1:],
               enable=['network'],env={'TILE_MODE':'cache'},settleMs=3500)
    yield case('atlas','viirs',pose=(37.77,-122.42,100),utc=night,disable=tiles[1:],
               enable=['network'],env={'TILE_MODE':'cache'},settleMs=3500)


    pages=[['map',dict(layer=name,asset='assets/weather/'+file)]
           for name,file in [('clouds','infrared.jpg'),('goes','goes.jpg'),('radar','radar.png'),
                             ('lightning','lightning.png'),('wind','wind.grib2')]]
    yield case('maps','observations',pose=(35,-88,2.2),seconds=1.61,
               disable=['network','rotation','cities','detail'],enable=['wind'],
               commands=pages+[['map',dict(layer='radar'),'map'],
                   ['map',dict(layer='goes',asset='assets/weather/radar.png'),'map']],settleMs=1800)
    yield case('maps','surface-wind',pose=(30,-92,3.8),disable=BASE+['clouds','detail'],
               enable=['wind'],commands=[pages[-1]],settleMs=1600)

    sample=json.loads((ROOT/'app/assets/draft/city-bars.json').read_text())['cities']
    cities=catalog()
    def weekly(i,metric=None,weather=None):
        c=cities[i]
        row=dict(id=c['id'],readings={k:v['week'] for k,v in sample.get(c['name'],{}).items()
                                     if k in ('rain','snow','temperature')})
        if metric: row['metric']=metric
        if weather is not None: row['weather']=weather
        return row
    def week(*rows,**kwargs):
        return ['setBarValues',dict(cities=rows,**kwargs)]
    for key,i,metric,pose,t,conditions in [
        ('rain',14,'rain',(45.42,-68.82,16),2.375,dict(rain=1)),
        ('snow',0,'snow',(43.56,-78.7367,16),2.375,dict(snow=1)),
        ('storm',7,'rain',(30.64,-90.2778,16),1.20,dict(thunder=1,rain=1)),
    ]:
        utc='2026-05-24T05:18:00Z' if key=='storm' else '2026-05-24T21:02:00Z'
        yield case('weather',key,pose=pose,utc=utc,seconds=t,commands=[
            week(weekly(i,metric,conditions),animate=False)],settleMs=2300,roi=[80,350,1126,1960])
    fresh=int(time.time())
    station=dict(observed=fresh,rain=0,snow=3,thunder=False,knots=12,**{'from':270})
    for key,age in [('station',0),('expired',5401)]:
        yield case('weather',key,pose=(43.56,-78.7367,16),commands=[
            week(weekly(0,'snow'),liveWeather=True,animate=False),
            ['stations',[dict(station,observed=fresh-age)]]],settleMs=2100)
    yield case('weather','replay',pose=(45.42,-68.82,16),commands=[
        week(weekly(14,'rain'),animate=False),['weatherReplay',True]],settleMs=2100)

    scoring=['network','rotation','detail','radar','lightning','clouds']
    lineup=week(*(weekly(i) for i in range(16)),animate=False)
    home=['pose','home']
    defaults=dict(mode='offline',disable=scoring,settleMs=1500,expect=['anchors'])
    yield case('quality','efficient',quality='efficient',settleMs=2050)
    yield case('quality','near-sky',quality='efficient',pose=(43.56,-78.7367,16),
               disable=BASE+['detail'],settleMs=1600)
    yield case('quality','automatic',quality='automatic',commands=[lineup,home],
               **{**defaults,'settleMs':2850})
    yield case('quality','relight',quality='full',
               commands=[['quality','efficient'],['wait',1400],['quality','full']],settleMs=1550)
    yield case('quality','interactive',quality='automatic',commands=[lineup,home,['wait',1750],
               ['focus',0]],**{**defaults,'settleMs':2300})
    yield case('quality','effects',commands=[['effects',['stars','night','fresnel','water','tone',
               'terrain','atmosphere','rayleigh','cityBars','cities','haptics','flight','elastic']],
               ['pose','home']],**{**defaults,'settleMs':2200})
    for metric,period in [('rain','week'),('snow','week'),('temperature','week'),('rain','season')]:
        yield case('bars',metric+'-'+period,commands=[lineup,home,['bars',dict(metric=metric,period=period)],
                   ['rosters']],**defaults)
    swap=dict(weekly(0,'snow'),ring='opponent')
    missing=dict(weekly(5),ring='none',readings={'rain':None})
    extra=dict(id='new-york',ring='mine',readings={'rain':dict(actual=2.3,normal=1.0,days=4)})
    zero=dict(weekly(3),readings={'rain':dict(actual=0,normal=0,days=7)})
    mixed=week(swap,missing,extra,zero,weekly(10,'temperature'),animate=True,bottomInset=190.)
    yield case('bars','mixed',commands=[home,mixed,['rosters'],
        ['setBarValues',{'cities':[swap,swap]},'bar_values'],['setBarValues',{'cities':[zero],'animate':0},'bar_values'],
        ['setBarValues',{'cities':[dict(weekly(5),weather={'snow':1.1})]},'bar_values']],**defaults)
    yield case('bars','hidden',commands=[home,mixed,['focus',0],['wait',1100],week(),['rosters']],
               **{**defaults,'expect':['anchors','city','moving']})
    all_rows=[dict(id=c['id'],readings={'rain':dict(actual=1+i%4,normal=2,days=4)}) for i,c in enumerate(cities)]
    yield case('bars','pool',commands=[home,week(*all_rows,animate=False),['rosters']],**defaults)
    # A newly drafted week has 16 markers and no reports. Keep all five
    # bundled maps enabled, with no credentials, cache reads or live input.
    metrics=('rain','snow','temperature')
    empty=week(*(dict(id=c['id'],ring='mine' if i<8 else 'opponent',
                      metric=metrics[i%3],readings=dict.fromkeys(metrics))
                 for i,c in enumerate(cities[:16])),animate=False,liveWeather=True)
    before_draft=[home,week(animate=False),*pages]
    no_scores=[*before_draft,['wait',750],empty]
    first_week=dict(mode='offline',disable=['network','rotation','detail','drift'],
                    enable=['wind'],settleMs=2400,expect=['anchors'])
    land=[96,1270,1110,1590]
    yield case('bars','before-draft',commands=before_draft,roi=land,**first_week)
    yield case('bars','empty-day',commands=no_scores,roi=land,**first_week)
    yield case('bars','empty-night',utc=night,commands=no_scores,roi=land,**first_week)


    def side(id,points,metric='snow',**kw):
        return dict(id=id,points=points,metric=metric,**kw)
    def duel(left,right,**kw):
        return dict(left=left,right=right,insets=[0,210,0,190],labels=True,animate=False)|kw
    small=duel(side('buffalo',36.5),side('cleveland',.5))
    wide=duel(side('honolulu',0,'temperature',ring='none'),side('bangor',12,'rain'))
    close=duel(side('chicago',12.4,'rain'),side('kansas-city',11.9,'temperature'))
    def compare(name,pair,*,group='duel',before=(),after=(),wait=1420,events=('pair','moving'),**kw):
        return case(group,name,mode='offline',disable=scoring+kw.pop('off',[]),
                    commands=[lineup,*before,['focusPair',pair],*after],settleMs=wait,
                    expect=events,roi=[0,570,1206,2070],**kw)
    yield compare('lake',small,after=[
        ['focusPair',dict(small,right=small['left']),'pair'],
        ['focusPair',dict(small,elevation=-1),'pair'],
        ['focusPair',dict(small,segment=dict(mode='team',left=0,right=7)),'pair'],
        ['focusPair',dict(small,segment=dict(mode='day',left=2,right=2)),'pair']])
    yield compare('plate',dict(small,labels=False))
    yield compare('pacific',dict(wide,animate=True),wait=2200)
    yield compare('tie',duel(side('seattle',5,'rain'),side('portland',5,'rain'),aid='plain'))
    yield compare('rain-aid',dict(close,aid='weather'),before=[
        week(weekly(6,'rain',dict(rain=1)),weekly(12,'snow',dict(snow=1)),animate=False)])
    yield compare('redirect',dict(wide,animate=True),after=[
        ['wait',170],['focusPair',dict(close,animate=True)]],wait=2450)
    yield compare('dissolve',dict(close,animate=True),off=['flight'])
    yield compare('dismiss',dict(small,animate=True),before=[home,['wait',1400]],
                  after=[['wait',1660],['clearFocus'],['clearFocus']],
                  events=['pair','anchors','moving'])
    yield compare('team',dict(close,segment=dict(mode='team',left=106.9,right=104.6)),group='segments')
    yield compare('day-gain',dict(close,segment=dict(mode='day',left=1.4,right=.4)),group='segments')
    yield compare('no-gain',dict(close,segment=dict(mode='day',left=-1.4,right=0)),group='segments')

    # Dispatch actual touches through UIKit and Android, including the
    # platform view hit test. The 60/120 Hz replay tests the physics separately.
    base=[lineup,home,['wait',1950]]
    def touch(name, tag, before=base, *, events=(), haptics=(), **kw):
        return case('touch',name,mode='offline',disable=scoring+['inertia'],
                    commands=[*before,['touch',tag]],settleMs=1950,
                    expect=['anchors',*events], haptics=haptics, **kw)
    yield touch('roof','pick',events=['city'],haptics=[.65])
    yield touch('marker','pick',before=[home,empty,['wait',1950]],events=['city'],haptics=[.65])
    yield touch('miss','empty')
    selected=[*base,['touch','pick'],['wait',650]]
    yield touch('repeat-roof','pick-again',before=selected,events=['city'],haptics=[.65])
    yield touch('clear-selection','empty',before=selected,events=['city'],haptics=[.65])
    yield touch('double-tap','zoom-in',events=['moving'])
    yield touch('guard','inset',before=[week(*(weekly(i) for i in range(16)),
        animate=False,bottomInset=380),home,['wait',1950]])
    yield touch('controls','controls',before=[*base,['clean'],['wait',350]],events=['showControls'])
    yield touch('pan','drag',events=['moving'])
    yield touch('radar-edge','drag',before=[['wait',1200]],pose=(37,-138,1),events=['moving','nearRadar'])
    yield touch('explore','explore',before=[*base,['focus',0],['wait',1700]],
                events=['city','explore','moving'],haptics=[.65])
    yield touch('pinch','pinch',events=['moving'])
    # Crossing the stop on the return spring emits a pulse after lift.
    yield touch('zoom-limit','limit',before=[['wait',800]],pose=(25,-73,.9),events=['moving'],haptics=[.50])
    duel_start=[*base,['focusPair',small],['wait',1350]]
    yield touch('duel-name','name-label',before=duel_start,events=['pair'])
    yield touch('duel-score','score-label',before=duel_start,events=['pair'])
    yield touch('duel-column','column',before=duel_start,events=['pair'])
    yield touch('vertical','elevate',before=duel_start,events=['pair'])
    yield touch('rebound','spring',before=duel_start,events=['pair'])
    yield touch('pinch-exit','exit',before=duel_start,events=['pair'],haptics=[.48])
    yield case('haptics','fly-pair',mode='offline',disable=scoring,
               commands=[*base,['focusPair',dict(small,animate=True)]],
               settleMs=2200,expect=['pair'],haptics=[.52])
    yield case('haptics','muted',mode='offline',disable=scoring+['haptics'],
               commands=[*base,['focus',0]],settleMs=1700,expect=['city'],haptics=[])
    yield case('diagnostics','device-info',deviceContext=True,**defaults)
    yield case('diagnostics','cancel',commands=[['cancelMeasure']],**defaults)
    yield case('diagnostics','route',commands=[['measure','route']],**defaults)
    yield case('diagnostics','bar-route',pose=(6,-86.5,1),mode='bars',disable=scoring,
               expect=['anchors','bars','moving'],settleMs=19000)
    for kind in ['card','text']:
        yield case('share','share-'+kind,mode='offline',disable=scoring,
                   commands=[*base,['shareResult',kind]],settleMs=1150)
    for label,gesture in [('week',None),('week-tap','game-pick'),('week-pan','drag')]:
        yield case('target',label,mode='',quality='automatic',game=True,
                   disable=['network','rotation','detail','radar','lightning','drift','inertia'],
                   commands=[['touch',gesture]] if gesture else [],settleMs=6500)
    for label,tags in [('matched-week',[]),('matched-city',['game-pick']),
                       ('matched-duel',['first-row']),('matched-return',['first-row','hold-exit'])]:
        yield case('matched',label,mode='',quality='automatic',game=True,
                   disable=['network','rotation','detail','radar','lightning','drift','inertia'],
                   commands=[['touch',tag] for tag in tags],settleMs=6500)
    # Verify the real GlobeController.onTelemetry subscriber through the
    # game, and an actual city tap after the first replacement frame.
    for group,key in [('matched','matched-recovery'),('target','week-recovery')]:
        yield case(group,key,mode='',quality='automatic',game=True,
                   disable=['network','rotation','detail','radar','lightning','drift','inertia'],
                   commands=[['touch','game-pick']],env=dict(RECOVERY_STUDY='frame'),
                   injectLoss=dict(kind='device',commands=1),
                   recovery=dict(roster_size=16,bars=16,foreground_cast=False,maps=0))
    for label,tags in [('week-menu',['week-chip']),('week-three',['week-chip','previous-week']),
                       ('week-closed',['week-chip','week-outside'])]:
        yield case('menu',label,mode='',quality='automatic',game=True,
                   disable=['network','rotation','detail','radar','lightning','drift','inertia'],
                   commands=[['touch',tag] for tag in tags],settleMs=6500)


    # Fixed-frame capture forces the focal cell on in Metal. Exercise the
    # actual drag path on both platforms and pin only the light and camera.
    wet=week(weekly(0,'snow',dict(snow=1)),animate=False)
    show=['sheetActive',True]
    hide=['sheetActive',False]
    for key,drag in [('waiting',[]),('under-sheet',[show,show]),
                     ('after-drag',[show,['wait',750],hide,hide])]:
        yield case('sheet',key,pose=(43.56,-78.7367,16),mode='offline',realTime=True,
                   disable=scoring+['cities','drift'],commands=[wet,['wait',1850],*drag],
                   settleMs=2200 if key=='after-drag' else 750,expect=['anchors'],
                   roi=[80,350,1126,1960])


    def cast(action,**options):
        return ['cast',dict(action=action,**options)]
    def place(model='mascot',slot='demo',clip='wave',fill=.73,plane='card',x=.5,y=.45,height=178):
        return cast('place',model=model,slot=slot,clip=clip,fill=fill,plane=plane,x=x,y=y,height=height)

    # Two failures for every valid image or grid, no external service.
    # Each layer should report once immediately and once at the deadline.
    layers=['clouds','goes','radar','wind','lightning']
    errors=[['map',dict(layer=layer,damaged=True),'map'] for layer in layers for _ in range(2)]
    yield case('tracking','damaged-maps',mode='offline',commands=errors+[['wait',10400]],
               badLayers=layers,settleMs=600)
    yield case('tracking','active-window',mode='offline',commands=[
        ['sheetActive', True], ['sheetActive', True], ['wait',10750],
        ['sheetActive',False],['sheetActive',False]],settleMs=1000)
    yield case('tracking','quality-cycle',mode='offline',commands=[
        ['wait',1050],['quality','efficient'],['wait',1620],['quality','full'],
        ['wait',1630],['quality','automatic']],settleMs=2150)
    yield case('tracking','rate-cycle',mode='offline',commands=[
        ['wait',2100],['pose','home'],['wait',2750]],settleMs=750)
    yield case('tracking','thermal-cycle',mode='offline',commands=[
        ['wait',1500],['touch','thermal-cycle']],settleMs=2300)
    # A moving foreground actor keeps the active clock through the same
    # heat sequence. Clear it before comparing the fixed camera.
    yield case('tracking','thermal-active',mode='offline',commands=[
        place('cityMiami'),['wait',2400],['touch','thermal-cycle'],
        cast('clear',slot='demo')],settleMs=2300)

    # CastReel uses the native commands on attach. The matching placement
    # updates the same slot without resetting its clock. Real-time channel
    # cases below also exercise gestures without either platform's reel.
    def still(group,name,model='mascot',clip='wave',move=None,at=1.14,reduced=False,flat=False,plane='card'):
        height=152 if move else 178
        fill=1. if move=='hug' else .73
        env=dict(CAST_DEMO='flat' if flat else 'on',CAST_MODEL=model,CAST_CLIP=clip,
                 CAST_TIME=at,CAST_FILL=fill,CAST_REDUCED=int(reduced),CAST_AT=f'.5,.45,{height}',
                 CAST_PLANE=plane)
        commands=[cast('prepare',model=model)]
        if move is not None:
            env['CAST_ACTION']=move
            commands.append(cast('prepare',model='snowGauge'))
        commands.append(place(model,clip=clip,fill=fill,height=height,plane=plane))
        count=2 if move or clip=='gauge' else 1
        return case(group,name,env=env,commands=commands,settleMs=1550,
                    roi=[70,485,1136,1320],skinned=0 if flat else count,flat=count if flat else 0)
    # The horn bobs even at rest. Keep the toy clock equal while delivering
    # the actual touch, clear of any bar or marker under the card.
    horn=still('touch','toy',model='cityNewOrleans')
    yield touch('toy','toy',before=[*horn['commands'],['wait',1740]],env=horn['env'],
                skinned=1,roi=[320,525,886,1280])
    for name in cast_models():
        group='city-objects' if name.startswith('city') else 'models'
        yield still(group,'model-'+name,model=name)
    clips=[('welcome',.494),('wave',.72),('point',.82),('rain',.83),('snow',.71),
                   ('heat',.95),('cheer',.34),('gauge',1.44),('wait',1.07),('oops',.63),
                   ('dance',.833),('shuffle',.48),('landing',.34)]
    for clip,t in clips:
        yield still('clips','clip-'+clip,clip=clip,at=t)
    moves=[('welcome',1.31),('lean',1.32),('measure',1.85),('hug',1.63),('snow',1.39),
           ('bump',.78),('spin',1.257),('peek',1.54),('slip',1.06),('nudge',1.15)]
    for move,t in moves:
        yield still('interact','move-'+move,'yetiAvatar' if move=='nudge' else 'mascot',move=move,at=t)
    yield from studio.paired_cases(case,cast,place)
    yield still('placement','near-limb',clip='wave',plane='globe')
    yield still('placement','quiet-landing',clip='landing',reduced=True)
    yield still('placement','quiet-pair',move='snow',reduced=True)
    yield still('placement','paired-stills',move='measure',flat=True)
    # Use the production software ASTC decoder even on a capable emulator.
    yield case('decode','rgba-day',disable=BASE+['clouds'],portableTextures=True,settleMs=2050)
    yield dict(still('decode','rgba-gauge',move='measure',at=1.85),portableTextures=True)
    yield case('decode','float-wind',pose=(30,-92,3.8),disable=BASE+['clouds','detail'],
               enable=['wind'],commands=[pages[-1]],portableTextures=True,settleMs=1600)

    # Draft, duel and Chicago from the Metal compositing study. Use its
    # smaller step 16 actor so the Chicago column actually crosses the face.
    # Move the hug left by the prop offset to test the gauge itself.
    roster = ('buffalo seattle portland salt-lake-city atlanta boston minneapolis denver '
              'san-antonio new-orleans miami phoenix orlando chicago cleveland kansas-city').split()
    def draft(scores):
        return week(*(dict(id=key,ring='mine' if i<8 else 'opponent',metric='rain',
                           readings={'rain':dict(actual=1.38,normal=1,days=7)} if scores else {})
                      for i,key in enumerate(roster)),animate=False,liveWeather=False)
    caption=duel(side('buffalo',16,'rain'),side('chicago',11,'rain'),insets=[20,260,20,320])
    chicago=next(i for i,c in enumerate(cities) if c['id']=='chicago')
    for key,plane,x,y,h,clip,move,at in [
        ('draft','globe',.5,.625,220,'landing',None,1.5),
        ('caption','card',.3,.5,205,'wave',None,1.14),
        ('column','globe',.5,.48,96,'landing',None,1.5),
        ('prop','globe',.444,.48,96,'wave','hug',1.63),
    ]:
        fill = 1. if move else .73
        env=dict(CAST_DEMO='on',CAST_MODEL='mascot',CAST_CLIP=clip,CAST_TIME=at,CAST_FILL=fill,
                 CAST_AT=f'{x},{y},{h}',CAST_PLANE=plane)
        if move: env['CAST_ACTION']=move
        actions=[draft(key!='draft'),home,['wait',1250]]
        if key=='caption': actions.append(['focusPair',caption])
        if key in ('column','prop'): actions.append(['focus',chicago])
        actor=place(clip=clip,fill=fill,plane=plane,x=x,y=y,height=h)
        behind=cast(**actor[1],allowCityOverlap=True)
        for variant,sequence in [('front',[actor]),('overlap',[behind])]:
            yield case('ordering',key+'-'+variant,env=env,mode='offline',disable=scoring,
                       commands=[*actions,*sequence],settleMs=1950,roi=[0,510,1206,1730],
                       expect=['pair','moving'] if key=='caption' else ['anchors'],skinned=2 if move else 1)
    # Check that repeated placements on one slot restore the default and
    # release reserved rows on clear, without relying on continuous events.
    center=place(slot='hero',plane='globe',x=.5,y=.625,height=220,clip='landing')
    landing=dict(CAST_DEMO='on',CAST_MODEL='mascot',CAST_CLIP='landing',CAST_TIME=1.5,
                 CAST_FILL=.73,CAST_AT='.5,.625,220',CAST_PLANE='globe')
    # Metal's fixed-time reel already owns the demo slot. Reposition the
    # same actor on both platforms so there is exactly one landing mascot.
    arrival=[*no_scores,['wait',1200],cast(**dict(center[1],slot='demo'))]
    yield case('ordering','empty-landing',commands=arrival,env=landing,skinned=1,
               roi=[0,510,1206,1730],**first_week)
    yield case('bars','after-landing',commands=[*arrival,['wait',2300],cast('clear')],
               env=landing,skinned=0,roi=land,**first_week)
    # A debug-only substitution at the real Vulkan result check, paired
    # with Metal's command failure rehearsal. Lose the scheduled frame on
    # both for the independent no-frame timer case.
    def recovery(name,kind,commands,*,env=None,bars=0,maps=5,**options):
        count=sum(c[0]!='wait' and len(c)<3 for c in commands)
        injection=dict(kind=kind,commands=count)
        study=dict(env or {},RECOVERY_STUDY='clock' if kind=='clock' else 'frame')
        # The Metal simulator waits for accepted layers, independently of
        # the command count. A map-free scene must keep its clock-only gate.
        if maps:
            study['RECOVERY_MAPS']=maps
        expected=dict(roster_size=16,bars=bars,foreground_cast=bool(env),maps=maps,stamps=int(bars==2))
        return case('recovery',name,commands=commands,env=study,injectLoss=injection,
                    recovery=expected,**{**first_week,**options,
                    'expect':['telemetry',*options.get('expect',['anchors'])]})
    # Metal rehearses four seconds after attachment. Set up the roster
    # and actor ahead of the five asynchronous weather uploads so the
    # fault always samples the intended scene. The ordinary empty-week
    # cases above retain the slower zero-to-sixteen transition.
    roster_at_reset=[home,week(animate=False),empty]
    loaded=[*roster_at_reset,*pages]
    yield recovery('reset-day','device',loaded,roi=land)
    # Four unique uploads, a repeated lightning layer and a rejected radar
    # do not qualify. The last accepted layer arrives after Metal's delay.
    partial=[*roster_at_reset,pages[0],pages[1],pages[3],pages[4],pages[3]]
    yield recovery('late-radar','device',[
        *partial,['map',dict(layer='radar',damaged=True),'map'],['wait',5500],pages[2]],roi=land)
    yield recovery('surface-night','surface',loaded,utc=night,roi=land)
    yield recovery('lost-clock','clock',loaded,roi=land)
    yield recovery('reset-landing','device',[*roster_at_reset,arrival[-1],*pages],
                   env=landing,skinned=1,roi=[0,510,1206,1730])
    yield recovery('reset-duel','device',[lineup,['focusPair',small]],bars=2,maps=0,
                   disable=scoring,enable=[],expect=['pair','moving'],roi=[0,570,1206,2070])
    # Get the first visible sample from an explicit placement too. The
    # camera's first rest event can precede its last subpixel adjustment.
    allowed=cast(**center[1],allowCityOverlap=True)
    yield case('ordering','reserve',commands=[*base,allowed,['wait',620],center,['wait',620],
               allowed,['wait',620],center,['wait',620],
               cast('clear',slot='hero')],skinned=0,**defaults)

    hero=place(slot='hero')
    # Keep asynchronous decompression and upload out of the animation
    # clock. Both renderers start a resident toy on the preview command.
    def preview(model,name,after):
        prepare=cast('prepare',model=model)
        show=cast('preview',model=model,value=True)
        return case('preview',name,commands=[prepare,*base,show,['wait',650],*after],
                    skinned=1,roi=[0,390,1206,1220],**{**defaults,'settleMs':2100})
    for pose,after in [('home',[]),('close',[['focus',0]])]:
        yield preview('cityCincinnati','toy-'+pose,after)
        # Explicit card placements never exercise the picker's native
        # anchor. Check both ends of its motion over the actual skyline.
        for piece in PREVIEW_PIECES:
            yield preview(piece,'preview-'+piece+'-'+pose,after)
    yield preview('cityCincinnati','toy-back',[['focus',0],['wait',1560],['back']])
    gauge=place(model='rainGauge',slot='rain',x=.25,y=.47,height=138,fill=.16)
    demo=dict(roi=[30,420,1176,1550])
    yield case('cast-channel','rising',commands=[
        cast('prepare',model='rainGauge'),gauge,['wait',900],cast('fill',slot='rain',value=.86),
        cast('score',slot='rain'),place('snowGauge','snow',x=.75,y=.47,height=138)],
        settleMs=1600,skinned=2,**demo)
    yield case('cast-channel','play',commands=[
        hero,['wait',800],cast('play',slot='hero',clip='landing'),['wait',520],
        cast('play',slot='hero',clip='landing'),cast('score',slot='hero')],settleMs=870,skinned=1,**demo)
    yield case('cast-channel','grip',commands=[hero,cast('interact',slot='hero',prop='snowGauge',
        move='measure',fill=.64)],settleMs=4270,skinned=2,**demo)
    # Every cue goes through the real channel. Use Reduce Motion for the
    # simultaneous grid so asynchronous command times cannot pick different
    # phases. The individual tests above sample the moving poses separately.
    for label,cues in [('play-all',clips),('interact-all',moves)]:
        live=[cast('prepare',model=m) for m in ('mascot','snowGauge','yetiAvatar')]
        live.append(['wait',1100])
        for i,(cue,_) in enumerate(cues):
            col=i%3
            live.append(place('yetiAvatar' if cue=='nudge' else 'mascot',slot=cue,
                              x=(col+.5)/3,y=.21+(i//3)*.152,height=90 if cues is clips else 76))
        for cue,_ in cues:
            live.append(cast('play',slot=cue,clip=cue) if cues is clips else
                        cast('interact',slot=cue,prop='snowGauge',move=cue))
        yield case('cast-channel',label,commands=live,settleMs=4450,skinned=14 if cues is clips else 20,
                   env=dict(CAST_DEMO='off',CAST_TIME=2.375,CAST_REDUCED=1),
                   roi=[0,180,1206,2220])
    yield case('cast-channel','invalid',commands=[gauge,
        cast('interact',slot='rain',prop='snowGauge',move='measure')+['cast'],
        cast('play',slot='rain',clip='wave')+['cast'],cast('fill',slot='rain',value=-1)+['cast'],
        cast('play',slot='absent',clip='dance')+['cast'],place('absent')+['cast'],
        place(slot='')+['cast'],place(plane='location',x=92)+['cast'],
        place(height=1)+['cast'],cast('preview',value=1)+['cast'],
        *[cast(**gauge[1],allowCityOverlap=v)+['cast'] for v in (1,'true',None)]],
        settleMs=1300,skinned=1,**demo)
    yield case('cast-channel','location',commands=[
        place('cityChicago','chi',plane='location',x=41.98,y=-87.9,height=125),
        place('cityDenver','den',plane='location',x=-42,y=109,height=125),
        place('bearAvatar','bear',x=.84,y=.39,height=83),cast('clear',slot='bear')],
        settleMs=1480,skinned=1,**demo)
    yield case('cast-channel','clear-cast',commands=[hero,cast('preview',model='rainGauge',value=True),
        cast('preview',value=False),cast('previewGauge',move='nudge',fill=.73),cast('clear')],
        settleMs=980,**demo)


def run(*cmd, **options):
    return sp.check_output([str(x) for x in cmd], **options)


def until(read, reason, seconds=45):
    end = time.monotonic()+seconds
    while time.monotonic() < end:
        try:
            value = read()
            if value:
                return value
        except (sp.CalledProcessError, FileNotFoundError, json.JSONDecodeError):
            pass
        time.sleep(.12)
    raise TimeoutError(reason)


def verify(log, spec):
    if log.get('id') != spec['id'] or 'error' in log:
        raise RuntimeError(log)
    if log.get('source')!=sources()['game' if spec.get('game') else 'renderer']:
        raise ValueError('Study build changed. Rebuild and reinstall both study apps.')
    if spec.get('game'):
        return
    events = [e['type'] for e in log['events']]
    expected = ['attach'] + [
        ('reject:' if len(row)>2 else 'ack:')+row[0]
        for row in spec['commands'] if row[0] != 'wait']
    actual = [e for e in events if e == 'attach' or e.startswith(('ack:', 'reject:'))]
    if actual != expected:
        raise RuntimeError(f'Channel log mismatch {actual} vs {expected}')
    for event in spec.get('expect',[]):
        if event not in events:
            raise RuntimeError(f'Missing {event} in {events}')


def through_capture(log, raw):
    # earth-result signals the end of the scripted settle time. Uploads,
    # committed contacts and telemetry can still arrive while the host is
    # waiting for the renderer and taking the screenshot. The append-only
    # journal covers the complete interval up to the teardown handshake.
    rows=[json.loads(line) for line in raw.splitlines() if line.strip()]
    n=len(log['events'])
    if rows[:n]!=log['events'] or any(row.get('type')=='disposed' for row in rows):
        raise ValueError('Capture journal lost its prefix or the view closed early')
    return dict(log,events=rows,eventsAtReady=n)


def indicator(path):
    # The iPhone 17 simulator briefly shows its horizontal home indicator
    # after every launch. Wait it out, keeping the full original frame.
    with Image.open(path) as im:
        center = im.width//2
        patch = np.asarray(im.crop((center-150, im.height-80, center+150, im.height)).convert('L'),
                           dtype=np.int16)
    delta = patch[30:62] - patch[10:42]
    return ((delta>8).mean(axis=1)>.90).sum()>=6 or ((delta<-8).mean(axis=1)>.90).sum()>=6


def simulator_launch(sim,env,out,err):
    # CoreSimulator can briefly report ESRCH after the previous saved PID
    # has exited. Only retry if it produced neither a handle nor any output.
    for attempt in range(3):
        try:
            return run('xcrun','simctl','launch','--stdout='+str(out),'--stderr='+str(err),
                       sim,APP,env=env,stderr=sp.PIPE)
        except sp.CalledProcessError as error:
            message=(error.stderr or b'').decode(errors='replace')
            if (attempt==2 or error.output or 'NSPOSIXErrorDomain, code=3)' not in message
                    or 'did not return a process handle nor launch error' not in message
                    or out.stat().st_size or err.stat().st_size):
                raise RuntimeError(message) from error
            time.sleep(1+attempt)
            listing=run('xcrun','simctl','spawn',sim,'launchctl','list').decode()
            if (re.search(r'^\s*\d+\s+.*'+re.escape(APP)+r'\[',listing,re.M)
                    or out.stat().st_size or err.stat().st_size):
                raise RuntimeError('Untracked simulator launch. Leaving process untouched.') from error
            print('Retrying CoreSimulator launch after ESRCH',flush=True)


def ios(sim, spec, folder):
    def ctl(*args, **kw):
        return run('xcrun','simctl',args[0],sim,*args[1:],**kw)
    data = Path(ctl('get_app_container',APP,'data').decode().strip())/'tmp'
    data.mkdir(exist_ok=True)
    result = data/'earth-result.json'
    result.unlink(missing_ok=True)
    (data/'earth-device.json').unlink(missing_ok=True)
    (data/'earth-events.jsonl').write_text('')
    (data/'earth-input.txt').write_text('')
    (data/'earth-finished.txt').write_text('')
    (data/'earth-spec.json').write_text(json.dumps(spec))
    env = {k:v for k,v in os.environ.items() if not k.startswith('SIMCTL_CHILD_GLOBE_')}
    options = dict(MODE=spec.get('mode','capture'), QUALITY=spec['quality'],
                   FRAME=spec['seconds'], POSE=','.join(map(str,spec['pose'])),
                   UTC=dt.datetime.fromtimestamp(spec['utc'],dt.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
                   ENABLE=','.join(spec.get('enable',[])), DISABLE=','.join(spec['disable']))
    if spec.get('realTime'): options['FRAME']=''
    options.update(spec.get('env',{}))
    env.update({'SIMCTL_CHILD_GLOBE_'+k:str(v) for k,v in options.items()})
    env.update(SIMCTL_CHILD_NSUnbufferedIO='YES',SIMCTL_CHILD_MTL_DEBUG_LAYER='1')
    out,err = folder/'ios.log',folder/'ios.err'
    out.write_text('')
    err.write_text('')
    started = simulator_launch(sim,env,out,err)
    pid = int(started.decode().strip().split(':')[-1])
    (folder/'ios.pid').write_text(str(pid))
    try:
        ios_actions(spec,folder,sim,pid,data,ctl,run,until)
        log = until(lambda:json.loads(result.read_text()),f'iOS channel did not settle in {folder}')
        (folder/'ios.json').write_text(json.dumps(log,indent=2))
        verify(log,spec)
        if options['MODE']=='capture':
            until(lambda:'Earth capture settled' in out.read_text(errors='replace'),str(out))
        if spec.get('recovery',{}).get('maps'):
            # The first replacement frame is allowed to precede map
            # restoration. Wait for the replacement's own five updates.
            until(lambda:telemetry.metal_maps_ready(out.read_text(errors='replace'),spec),
                  f'Metal weather restoration in {folder}',20)
        time.sleep(.30)
        capture = folder/('ios-return.png' if spec['group']=='share' else 'ios.png')
        ctl('io','screenshot',capture,stderr=sp.DEVNULL)
        # Never delay only one of a live pair while the animation runs.
        for _ in range(6):
            if (spec.get('game') or spec.get('realTime') or spec['group'] in
                    ('preview','cast-channel','share','segments') or not indicator(capture)):
                break
            time.sleep(.95)
            ctl('io','screenshot',capture,stderr=sp.DEVNULL)
        log=until(lambda:through_capture(log,(data/'earth-events.jsonl').read_text()),
                  'Unfinished iOS event record',5)
        verify(log,spec)
        (folder/'ios.json').write_text(json.dumps(log,indent=2))
        (data/'earth-finished.txt').write_text(spec['id'])
        until(lambda:'"type":"disposed"' in (data/'earth-events.jsonl').read_text(),
              'Flutter view disposal',6)
        time.sleep(.20)
        if spec.get('deviceContext'):
            (data/'earth-finished.txt').write_text('read-device')
            log['device']=until(lambda:json.loads((data/'earth-device.json').read_text()),
                                'Engine channel after iOS view disposal',6)
            (folder/'ios.json').write_text(json.dumps(log,indent=2))
        errors = err.read_text(errors='replace')+out.read_text(errors='replace')
        if any(s in errors for s in ['Validation Error','failed assertion','Earth frame failed','Earth startup:']):
            raise RuntimeError(f'Metal error in {folder}')
    finally:
        process = sp.run(['ps','-p',str(pid),'-o','command='],text=True,capture_output=True)
        if 'Runner.app/Runner' in process.stdout:
            os.kill(pid,signal.SIGTERM)
            until(lambda:sp.run(['ps','-p',str(pid)],capture_output=True).returncode,'iOS exit',6)


def renderer_stopped(pid, log, tasks):
    # logcat's threadtime format includes the PID and TID. Wait until
    # Android has retired that exact render thread before collecting the
    # final log, so late callbacks cannot escape the lifecycle check.
    rows=re.findall(rb'\b'+str(pid).encode()+rb'\s+(\d+)\s+I\s+Snowfall\s*: View disposed\b',log)
    return bool(rows) and rows[-1] not in tasks.split() and str(pid).encode() in tasks.split()


def android(serial, spec, folder):
    def adb(*args,**kw):
        return run('adb','-s',serial,*args,**kw)
    def local(*args,**kw):
        return adb('exec-out','run-as',APP,*args,**kw)
    if adb('shell','getprop','ro.kernel.qemu').strip() != b'1':
        raise RuntimeError('Choose the dedicated Android emulator')
    if sp.run(['adb','-s',serial,'shell','pidof',APP],capture_output=True).returncode == 0:
        raise RuntimeError('An existing app process is running on this emulator')
    local('mkdir','-p','cache','code_cache')
    local('rm','-f','code_cache/earth-result.json','code_cache/earth-events.jsonl',
          'code_cache/earth-pinch.txt','code_cache/earth-pinch-result.txt',
          'code_cache/earth-input.txt','code_cache/earth-finished.txt','code_cache/earth-device.json')
    adb('shell','-T','run-as',APP,'sh','-c',"'cat > cache/earth-spec.json'",input=json.dumps(spec).encode())
    local('cp','cache/earth-spec.json','code_cache/earth-spec.json')
    since=device_log.before_launch(adb)
    if any(c[0]=='touch' and c[1] in PINCHES for c in spec['commands']):
        adb('shell','am','instrument',APP+'/.Pinch')
    else:
        adb('shell','am','start','-W','-n',APP+'/.MainActivity','--ez','earth.study','true')
    pid = int(until(lambda:adb('shell','pidof',APP).strip(),'No Android app PID'))
    (folder/'android.pid').write_text(str(pid))
    def trace():
        return device_log.read(adb,pid,since,'-v','threadtime')
    try:
        android_actions(spec,folder,APP,adb,local,until)
        log = until(lambda:json.loads(local('cat','code_cache/earth-result.json')),str(folder))
        (folder/'android.json').write_text(json.dumps(log,indent=2))
        verify(log,spec)
        if 'skinned' in spec:
            def models():
                lines = trace().decode(errors='replace')
                matches = re.findall(r'Cast (\d+) skinned, (\d+) still, (\d+) triangles',lines)
                if not matches: return False
                count,flat,triangles=map(int,matches[-1])
                return (count,flat)==(spec['skinned'],spec.get('flat',0)) and (triangles>0)==bool(count)
            until(models,f'Missing skinned model or still in {folder}',12)
        if spec['group'] in ('tiles','atlas'):
            def pages():
                lines = trace().decode(errors='replace')
                matches = re.findall(r'Earth frame settled, (\d+) detail, (\d+) remote',lines)
                return matches[-1] if matches else None
            local_count,remote_count=until(pages,'Waiting for last requested map fade')
            if not int(local_count) or (spec['group']=='atlas' and not int(remote_count)):
                raise ValueError(f'Incomplete detail cache {local_count}, {remote_count}')
        time.sleep(.30)
        png = adb('exec-out','screencap','-p')
        Image.open(io.BytesIO(png)).verify()
        (folder/('android-return.png' if spec['group']=='share' else 'android.png')).write_bytes(png)
        log=until(lambda:through_capture(log,local('cat','code_cache/earth-events.jsonl')),
                  'Unfinished Android event record',5)
        verify(log,spec)
        (folder/'android.json').write_text(json.dumps(log,indent=2))
        adb('shell','-T','run-as',APP,'sh','-c',"'cat > code_cache/earth-finished.txt'",
            input=spec['id'].encode())
        until(lambda:renderer_stopped(pid,trace(),local('ls',f'/proc/{pid}/task')),
              'Vulkan view disposal and render thread exit',8)
        if spec.get('deviceContext'):
            adb('shell','-T','run-as',APP,'sh','-c',"'cat > code_cache/earth-finished.txt'",
                input=b'read-device')
            log['device']=until(lambda:json.loads(local('cat','code_cache/earth-device.json')),
                                'Engine channel after Vulkan view disposal',6)
            (folder/'android.json').write_text(json.dumps(log,indent=2))
    finally:
        (folder/'android.log').write_bytes(trace())
        if local('cat',f'/proc/{pid}/cmdline').split(b'\0')[0] == APP.encode():
            local('kill','-TERM',str(pid))
            until(lambda:sp.run(['adb','-s',serial,'shell','pidof',APP],capture_output=True).returncode, 'Android exit',6)


def srgb(path):
    with Image.open(path) as source:
        profile = source.info.get('icc_profile')
        frame = source.convert('RGB')
        if profile:
            frame = ImageCms.profileToProfile(frame,ImageCms.ImageCmsProfile(io.BytesIO(profile)),
                                             ImageCms.createProfile('sRGB'),outputMode='RGB')
        return frame


def capture_digest(folder):
    # Bind the raw evidence to the command file before replacing a contact
    # sheet or accepting a resumed run. A partial launch is never reusable.
    files = ('spec.json','ios.png','android.png','ios.json','android.json',
             'ios.err','ios.log','android.log')
    return sha256(b''.join(sha256((folder/file).read_bytes()).digest() for file in files)).hexdigest()


def reusable(folder, test):
    try:
        saved = json.loads((folder/'spec.json').read_text())
        metrics = json.loads((folder/'android-diff.json').read_text())
        return (same_fixture(test,saved) and metrics.get('verified') is True and
                metrics.get('source') == sources()['game' if test.get('game') else 'renderer'] and
                metrics.get('capture') == capture_digest(folder))
    except (OSError, KeyError, ValueError, IndexError):
        return False


def compare(folder, test, other):
    ref, obs = srgb(folder/'ios.png'),srgb(folder/(other+'.png'))
    if ref.size != obs.size:
        raise ValueError(f'Native pixel size mismatch {ref.size} vs {obs.size}')
    a,b = np.array(ref,dtype=np.int16),np.array(obs,dtype=np.int16)
    if max(a.max(),b.max())<100 or any(np.mean(x.max(axis=2)>32)<.004 for x in (a,b)):
        raise ValueError(f'Empty frame {folder}')
    delta = np.abs(a-b)
    active = np.maximum(a,b).max(axis=2)>24
    def stats(arr):
        return dict(mae=round(float(arr.mean()),4),p99=float(np.percentile(arr,99)),
                    rmse=round(float(np.mean(np.square(arr,dtype=np.float32))**.5),4))
    metrics = dict(id=test['id'],platform=other,whole=stats(delta),lit=stats(delta[active]))
    if 'roi' in test:
        x0,y0,x1,y1 = test['roi']
        metrics['detail'] = stats(delta[y0:y1,x0:x1])
    if other=='android':
        metrics['capture'] = capture_digest(folder)
        try:
            verify_pair(folder,test,metrics)
        except (ValueError, KeyError, IndexError, TypeError) as exc:
            metrics['verified']=False
            metrics['failure']=str(exc)
    (folder/(other+'-diff.json')).write_text(json.dumps(metrics,indent=2))
    Image.fromarray(np.clip(delta*4,0,255).astype('uint8')).save(folder/(other+'-error.png'))
    scale=348/ref.width
    w,h = round(ref.width*scale),round(ref.height*scale)
    sheet = Image.new('RGB',(w*2+2,h+48),'#18202b')
    draw = ImageDraw.Draw(sheet)
    for i,pic in enumerate([ref,obs]):
        x=i*(w+2)
        sheet.paste(pic.resize((w,h),Image.Resampling.LANCZOS),(x,48))
        label = ['iOS Metal', 'Android Vulkan' if other=='android' else 'Mac Vulkan (host only)'][i]
        draw.text((x+12,6),label,fill='#e1f2fb',font_size=16)
        info = test['id'] if i==0 else f"RGB MAE {metrics['whole']['mae']:.3f} / 255"
        draw.text((x+12,26),info,fill='#57e3d6',font_size=14)
    sheet.save(folder/(other+'-pair.png'))
    print(json.dumps(metrics),flush=True)
    return metrics,sheet


def same_fixture(spec, saved):
    current=json.loads(json.dumps(spec))
    if spec['id'] in ('station','expired'):
        # Each paired launch uses a fresh wall-clock observation. Its
        # relative age is fixed by the fixture, shared with both clients.
        current['commands'][1][1][0]['observed']=saved['commands'][1][1][0]['observed']
    return current == saved


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sim')
    parser.add_argument('--android')
    parser.add_argument('--host',type=Path)
    parser.add_argument('--only',action='append',default=[])
    parser.add_argument('--out',type=Path,default=MEDIA)
    parser.add_argument('--read',action='store_true')
    parser.add_argument('--resume',action='store_true',
                        help='Reuse only complete, unchanged, verified pairs of the same builds')
    args=parser.parse_args()
    available=list(fixtures())
    cases=[t for t in available if not args.only or t['group'] in args.only or t['id'] in args.only]
    missing=set(args.only)-{t[k] for t in cases for k in ('group','id')}
    if missing:parser.error('Unknown case or group: '+str(missing))
    if not cases: parser.error('No matching study')
    if not (args.sim or args.host or args.android or args.read):
        parser.error('Specify devices, a host development executable or --read')
    if args.resume and (args.read or args.host or not (args.sim and args.android)):
        parser.error('--resume requires both devices')
    args.out=args.out.resolve()
    args.out.mkdir(parents=True,exist_ok=True)
    other = 'host' if args.host else 'android'
    if args.host and not args.read:
        (args.out/'host.json').write_text(json.dumps(dict(cities=catalog(),cases=cases),indent=2))
        sp.check_call([args.host,args.out/'host.json',args.out],cwd=ROOT)
    # Fix the identity of the copy under test before any launch. An
    # unrelated upstream rebase cannot change a measurement in progress.
    sources()
    expected=Counter(t['group'] for t in available)
    groups={}
    failed=[]
    queue=deque()

    def accept():
        group,job=queue.popleft()
        row,image=job.result()
        if 'failure' in row: failed.append((row['id'],row['failure']))
        batch=groups.setdefault(group,[])
        batch.append((row,image))
        if len(batch)==expected[group]:
            # Publish whole groups as they finish. A targeted rerun never
            # truncates the full contact sheet.
            contact(args.out/group,other,batch)
            del groups[group]

    # Run image conversion off the device loop. A bounded queue keeps at
    # most three full resolutions in progress and preserves fixture order.
    with ThreadPoolExecutor(max_workers=3 if args.read else 1) as workers:
        for test,folder in captures(args,cases):
            queue.append((test['group'],workers.submit(compare,folder,test,other)))
            if len(queue)>=(3 if args.read else 2):
                accept()
        while queue:
            accept()
    if failed:
        for key,reason in failed:
            print(f'FAIL {key}: {reason}',flush=True)
        raise SystemExit(f'{len(failed)} comparisons failed')


def captures(args,cases):
    for test in cases:
        key=test['id']
        folder=args.out/test['group']/key
        folder.mkdir(parents=True,exist_ok=True)
        print(folder,flush=True)
        reuse = args.resume and reusable(folder, test)
        if args.read or reuse:
            saved=json.loads((folder/'spec.json').read_text())
            if not same_fixture(test,saved):raise ValueError(f'Stale fixture {key}, recapture both sides')
            if not args.host:
                metrics = json.loads((folder/'android-diff.json').read_text())
                if capture_digest(folder) != metrics.get('capture'):
                    raise ValueError(f'Incomplete or changed capture {key}, recapture both sides')
            test=saved
            verify(json.loads((folder/'ios.json').read_text()),test)
            if not args.host:verify(json.loads((folder/'android.json').read_text()),test)
        elif args.android and not args.sim:
            saved=json.loads((folder/'spec.json').read_text())
            if not same_fixture(test,saved) or key in ('station','expired'):
                raise ValueError(f'Recapture {key} with both platforms')
            test=saved
            verify(json.loads((folder/'ios.json').read_text()),test)
        else:
            (folder/'spec.json').write_text(json.dumps(test,indent=2))
        if not args.read and not reuse:
            # The map-replay study uses a fixed clock. Serialize the two
            # large uploads so they can finish before Metal's timed fault.
            workers=1 if test.get('recovery',{}).get('maps') else 2
            with ThreadPoolExecutor(max_workers=workers) as pool:
                jobs=[]
                if args.sim:jobs.append(pool.submit(ios,args.sim,test,folder))
                if args.android:jobs.append(pool.submit(android,args.android,test,folder))
                for job in jobs:job.result()
        if args.host and not args.read:
            data=(args.out/(key+'.rgba')).read_bytes()
            im=Image.frombytes('RGBA',(1206,2622),data)
            im.convert('RGB').save(folder/'host.png')
            (args.out/(key+'.rgba')).unlink()
        if args.sim and not args.android and not args.host and not args.read: continue
        yield test,folder


def contact(path,other,results):
    pair=results[0][1]
    columns=2 if len(results)==4 else min(3,len(results))
    rows=(len(results)+columns-1)//columns
    sheet=Image.new('RGB',(columns*pair.width,rows*pair.height),'#10151b')
    for j,(_,im) in enumerate(results):
        sheet.paste(im,((j%columns)*im.width,(j//columns)*im.height))
    sheet.save(path/(other+'-sheet.png'))
    # Keep the full sheet for the audit. Smaller groups of twelve can
    # also be opened at full resolution on mobile browsers.
    if len(results)>12:
        for top in range(0,rows,4):
            part=sheet.crop((0,top*pair.height,sheet.width,min(rows,top+4)*pair.height))
            part.save(path/(other+'-sheet-'+str(1+top//4)+'.png'))
    (path/(other+'-metrics.json')).write_text(json.dumps([r for r,_ in results],indent=2))


if __name__=='__main__':
    main()
