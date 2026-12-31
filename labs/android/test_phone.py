"""Synthetic traces only. These checks do not use adb or claim a device rate."""
import base64
import gzip
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import phone


def pick(cue,ms):
    return [
        dict(event='client.moment.started',cue=cue),
        dict(event='client.moment.hit',cue='drop',slot='toy',index=0,ms=220,reduced=False),
        dict(event='client.moment.hit',cue=cue,slot='hero',index=0,ms=ms,reduced=False),
        dict(event='client.moment.finished',shown=True,how='ended',hits=2,ms=900),
    ]


def celebration():
    toys=[dict(event='client.moment.hit',cue='lineUp',slot=f'toy-{i}',index=0,ms=140,reduced=False)
          for i in range(8)]
    hero=dict(event='client.moment.hit',cue='cheerBig',slot='hero',index=0,ms=700,reduced=False)
    return [dict(event='client.moment.started',cue='cheerBig'),*toys[:4],hero,*toys[4:]]


class ReaderTest(unittest.TestCase):
    def test_tracker_metadata_matches_device_and_apk_without_identifiers(self):
        device=dict(androidVersion='16',model='Sample model')
        apk=dict(appVersion='2.7.1',appBuild='923')
        context=dict(platform='android',os_version='16',device_model='Sample model',
                     app_version='2.7.1+923',app_build='923')
        phone.check_device_context(context,device,apk)
        for bad in [None,{},dict(context,platform='ios'),dict(context,app_build=923),
                    dict(context,app_version='2.7.1'),dict(context,app_version='2.7.1+923+923'),
                    dict(context,os_version='36'),
                    dict(context,device_model='wrong'),dict(context,device_id='forbidden')]:
            with self.subTest(bad=bad),self.assertRaises(ValueError):
                phone.check_device_context(bad,device,apk)

    def test_tracker_and_problem_reporter_must_keep_the_native_context(self):
        results=dict(early=True,events=True,signIn=True,problem=True,headers=True,repeatTap=True,native=True)
        phone.check_tracker(results)
        for bad in [None,{},dict(results,early=False),dict(results,events=False),dict(results,problem=False),
                    dict(results,signIn=1),dict(results,headers=False),dict(results,repeatTap=False),
                    dict(results,extra=True),dict(results,native=False)]:
            with self.subTest(bad=bad),self.assertRaises(ValueError):
                phone.check_tracker(bad)

    def test_check_sink_before_publishing_measurements(self):
        events=self.run_data['nativeEvents']
        self.assertEqual(phone.check_native('drag',events),{'flight':2,'sheet_active':2})
        for bad in (None,[],events[:2],events[1:],events+events[-1:],events[:1]*2+events[2:],
                    events+[dict(event='client.globe.other',properties={})],
                    events+[dict(events[0],properties=dict(events[0]['properties'],id='forbidden'))]):
            with self.subTest(bad=bad),self.assertRaises(ValueError):
                phone.check_native('drag',bad)
        duel=[dict(event='client.globe.duel',properties=dict(phase=p,source='button',
              left_id='seattle',right_id='portland')) for p in ('enter','settled','exit','cleared')]
        self.assertEqual(phone.check_native('duel',duel),{'duel':4})
        with self.assertRaises(ValueError):
            phone.check_native('duel',duel[:-1])
        duel[1]['properties']['right_id']='seattle'
        with self.assertRaises(ValueError):
            phone.check_native('duel',duel)
        with self.assertRaises(ValueError):
            phone.check_native('fly',events*3)

    def test_only_one_measurement_layer(self):
        layer=f'71 SurfaceView[{phone.LAB}/{phone.APP}.MainActivity](BLAST)#123'
        text=(f'Background for {layer}\nBounds for {layer}\n'
              f'RequestedLayerState{{{layer} parentId=12}}\n'
              f'SurfaceView[{phone.APP}/{phone.APP}.MainActivity](BLAST)#141')
        self.assertEqual(phone.layer_name(text),layer)
        self.assertIsNone(phone.layer_name(text+'\n'+layer.replace('#123','#12')))
        self.assertIsNone(phone.layer_name('SurfaceView[unknown]'))

    def test_pending_duplicate_and_switched_refresh(self):
        trace=phone.presentation_records(
            '16666666\n0 0 0\n1 2 3\n1 2 3\n2 9223372036854775807 1\n5 8 7\n')
        self.assertEqual(sorted(trace),[2,8])
        self.assertEqual(trace[8],(5,8,7,16666666))
        renewed=phone.presentation_records('8333333\n5 8 7\n7 18 9\n')
        last=phone.merge_presentations(trace,set(trace),renewed)
        self.assertEqual(trace[8][-1],16666666)
        self.assertEqual(trace[18][-1],8333333)
        self.assertEqual(phone.merge_presentations(trace,last,{}),last)
        with self.assertRaises(RuntimeError):
            phone.merge_presentations(trace,last,{19:(1,19,5,8333333)})

    def test_reject_malformed(self):
        for bad in ['', '0\n', 'Permission denied', '12\n1 2', '12\na 1 b']:
            with self.assertRaises(ValueError):
                phone.presentation_records(bad)

    def test_vulkan_info_and_surface_resize(self):
        shape='Vulkan Example GPU, 1206x2622, ASTC 1, SNORM wind 0\n'
        new=shape.replace('1206x2622','804x1748')
        self.assertEqual(phone.renderer_info('other\n'+shape*2+new),
                         dict(gpu='Example GPU',surfaceSizes=[[1206,2622],[804,1748]],
                              astc=True,signedWind=False))
        for text in ['',shape+new.replace('Example GPU','Different GPU')]:
            with self.assertRaises(ValueError):
                phone.renderer_info(text)

    def test_screen_must_observe_each_scripted_action(self):
        tabs=['week','cities','league','week']
        cases=dict(idle=dict(tabs=['week'],cities=0,pairs=[],sheetMotions=0),
                   drag=dict(cities=1,sheetMotions=4),fly=dict(cities=3,sheetMotions=6),
                   rows=dict(detents=['short','tall','short','tall','full']),
                   duel=dict(pairs=['settled','cleared']),tabs=dict(tabs=tabs),
                   lists=dict(tabs=tabs,scrolled=['cities','league']),win=dict(results=2),
                   moment=dict(tabs=['week'],moments=pick('pickSmall',215)+pick('pickGreat',440)),
                   celebrate=dict(tabs=['week'],moments=celebration()))
        self.assertEqual(set(cases),set(phone.ROUTES))
        for route,events in cases.items():
            phone.check_route(route,events)
            for field in events:
                with self.subTest(route=route,field=field),self.assertRaises(ValueError):
                    phone.check_route(route,{k:v for k,v in events.items() if k!=field})
        for route,missing in [
            ('drag',dict(cities=1,sheetMotions=3)),
            ('fly',dict(cities=3,sheetMotions=5)),
            ('duel',dict(pairs=['settled'])),
            ('rows',dict(detents=['short','tall','short','tall'])),
            ('lists',dict(tabs=tabs,scrolled=['cities'])),
        ]:
            with self.subTest(route=route),self.assertRaises(ValueError):
                phone.check_route(route,missing)

    def test_game_requires_cold_and_warm_hits_before_each_stage_closes(self):
        good=pick('pickSmall',215)+pick('pickGreat',440)
        for bad in [good[:1]+good[3:],good[:1]+good[2:0:-1]+good[3:],good+[good[6]],
                    [*good[:3],dict(good[3],hits=0),*good[4:]],
                    [*good[:6],dict(good[6],ms=215),good[7]],
                    [*good[:-1],dict(good[-1],how='skipped')]]:
            with self.assertRaises(ValueError):
                phone.check_moments('moment',bad)

    def test_accepted_placements_must_decode_before_clear(self):
        def packet(phase,model,**fields):
            return dict(event='client.globe.cast',
                        properties=dict(action='place',phase=phase,model=model,**fields))
        trace=[]
        for model,cue in [('cityBuffalo','drop'),('mascot','pickSmall'),
                          ('cityBuffalo','drop'),('mascot','pickGreat')]:
            trace.append(packet('start',model))
            trace.append(packet('cancel',model,cue=cue,duration_ms=600))
        self.assertEqual(phone.check_native('moment',trace),{'cast':8})
        for bad in [trace[:-1],trace+[trace[0]],trace+[packet('reject','mascot')],
                    trace[:-1]+[packet('cancel','mascot',duration_ms=600)]]:
            with self.assertRaises(ValueError):
                phone.check_native('moment',bad)

    def test_celebration_needs_eight_unique_toys_and_one_mascot(self):
        rows=celebration()
        phone.check_moments('celebrate',[*rows[:5],*rows[6:],rows[5]])
        for bad in [rows[:-1],rows+[rows[5]],rows[:-1]+[rows[2]],rows[:-1]+[rows[5]],
                    rows[:-1]+[dict(rows[-1],reduced=True)],rows[:-1]+[dict(rows[-1],slot=None)]]:
            with self.assertRaises(ValueError):
                phone.check_moments('celebrate',bad)

    def test_chunk_protocol(self):
        data={'route':'drag','samples':[0,1,2,3]}
        b64=base64.b64encode(gzip.compress(json.dumps(data).encode())).decode()
        a,b='SNOW_DATA 0/2 '+b64[:12], 'SNOW_DATA 1/2 '+b64[12:]
        self.assertIsNone(phone.payload(a))
        self.assertEqual(phone.payload(a+'\n'+b),data)
        for invalid in [b+'\n'+a,a+'\n'+a,'SNOW_FAILED route',a+'\n'+b[:-8]]:
            with self.assertRaises(ValueError):
                phone.payload(invalid)

    def setUp(self):
        self.folder=tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.root=Path(self.folder.name)
        self.run_data=dict(clockStartUs=1_000_000,clockEndUs=19_000_000,
            observed=dict(cities=1,sheetMotions=4),
            nativeEvents=[
                dict(event='client.globe.flight',properties=dict(phase=p,source='focus',
                     city_id='seattle',duration_ms=ms)) for p,ms in [('start',0),('finish',830)]
            ]+[dict(event='client.globe.sheet_active',properties=dict(active=v)) for v in (True,False)],
            report=dict(route='drag',scripted=True,flutter=dict(frames=10),
                globe=dict(durationSeconds=16,warmupSeconds=1.5,manual=True,
                           totals=dict(submitted=50),environment='Android emulator')))
        self.records={n:(n-1,n,n-2,10000000) for n in range(1_000_000_000,19_000_000_000,10_000_000)}

    @patch('phone.phone_source',return_value='test')
    def test_device_class_and_interval_window(self,_):
        result=phone.finish(self.root,self.run_data,'drag',self.records,True)
        self.assertNotIn('displayedFramesPerSecond',result)
        self.assertNotIn('intervalMS',result)
        self.assertEqual(len((self.root/'surface.csv').read_text().splitlines()),1601)
        with self.assertRaises(ValueError):
            phone.finish(self.root,self.run_data,'drag',self.records,False)
        self.run_data['report']['globe']['environment']='Android device'
        result=phone.finish(self.root,self.run_data,'drag',self.records,False)
        self.assertEqual(result['displayedFrames'],1600)
        self.assertEqual(result['intervalMS']['p99'],10)

    def test_reject_mismatched_or_incomplete_measurement(self):
        for route,log in [('fly',self.records),('drag',{}),('drag',{n:r for n,r in self.records.items()
                                                                   if n<15_000_000_000})]:
            with self.assertRaises(ValueError):
                phone.finish(self.root,self.run_data,route,log,True)
        self.run_data['clockEndUs']=0
        with self.assertRaises(ValueError):
            phone.finish(self.root,self.run_data,'drag',self.records,True)


if __name__=='__main__':
    unittest.main()
