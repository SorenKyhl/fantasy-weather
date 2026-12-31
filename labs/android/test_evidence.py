"""Guards against accepting missing commands, stale captures and partial runs."""
import json
import subprocess as sp
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import numpy as np
from PIL import Image

import audit
import checks
import device_log
import parity
import rig


class EvidenceTest(unittest.TestCase):
    def setUp(self):
        self.folder=tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.root=Path(self.folder.name)
        self.spec=parity.case('earth','day')

    def test_coverage_tracks_the_native_contract(self):
        fixtures=list(parity.fixtures())
        full,cases=audit.coverage(fixtures)
        self.assertIn('sheetActive',full['method'])
        self.assertIn('landing',full['clip'])
        self.assertIn(('action','interact'),cases)
        self.assertEqual(full['model'],{p.stem for p in (audit.APP/'assets/cast').glob('*.cast')})
        self.assertIn('titleGauge',full['model'])
        self.assertIn('titleGauge',parity.cast_models())
        self.assertTrue(any(s['id']=='model-titleGauge' for s in cases['model','titleGauge']))
        for omit in ('center','play-all','interact-all','model-cityChicago','move-hug',
                     'held-title','hit-title','quiet-title','live-rivals-Bear','model-snowDump',
                     'model-titleGauge','preview-titleGauge-close','preview-snowDump-home',
                     'share-card','share-text','week-three','muted','matched-return','device-info',
                     'miss','repeat-roof','clear-selection','double-tap','empty-day','empty-night'):
            with self.assertRaises(ValueError):
                audit.coverage([f for f in fixtures if f['id']!=omit])

    def test_preview_moves_standalone_pieces_with_the_city_camera(self):
        previews={s['id']:s for s in parity.fixtures() if s['group']=='preview'}
        for name in ('titleGauge','snowDump','rainBurst','heatShimmer','coldSnap'):
            for pose in ('home','close'):
                spec=previews[f'preview-{name}-{pose}']
                commands=spec['commands']
                self.assertEqual([op for key,op in commands if key=='cast'],
                                 [dict(action='prepare',model=name),
                                  dict(action='preview',model=name,value=True)])
                self.assertEqual([c for c in commands if c[0]!='cast'],
                                 [c for c in previews['toy-'+pose]['commands'] if c[0]!='cast'])
                self.assertEqual(['focus',0] in commands,pose=='close')
                self.assertEqual(spec['skinned'],1)

    def test_city_motion_only_runs_on_the_authored_rigs(self):
        catalog=audit.APP/'assets/cast'
        book=json.loads((catalog/'motion-catalog.json').read_text())['cues']
        models={p.stem for p in catalog.glob('city*.cast')}
        samples=rig.cue_schedule(catalog)
        fixtures={s['id']:s for s in parity.fixtures()}
        for key,take in book.items():
            model=take['rig']
            if not model.startswith('city'):
                continue
            case=fixtures['cue-'+key]
            expected=models if model=='city' else {model}
            self.assertEqual({row['model'] for row in samples if row['cue']==key},expected)
            self.assertEqual(case['group'],'cue-city')
            self.assertIn(case['env']['CAST_MODEL'],expected)
        buffalo=fixtures['cue-scoredBuffalo']
        self.assertEqual(buffalo['tracks'],['scoredBuffalo','bisonFlurry'])
        self.assertEqual(buffalo['skinned'],2)
        self.assertNotIn('prop',buffalo['commands'][0][1])
        self.assertEqual([r['tick'] for r in buffalo['expectedHits']],[192])
        self.assertEqual(fixtures['cue-wrong-city']['expectedHits'],[])
        self.assertTrue(fixtures['quiet-bison']['expectedHits'][0]['reduced'])

    def test_capture_includes_late_and_repeated_events_without_repairing_missing_ones(self):
        ready={'events':[dict(type='attach',args={}),dict(type='ack:cast',args=None)]}
        contact=dict(type='castHit',args={'tick':540})
        def journal(rows):
            return '\n'.join(json.dumps(r) for r in rows).encode()
        for count in (0,1,2):
            rows=ready['events']+[contact]*count
            saved=parity.through_capture(ready,journal(rows))
            self.assertEqual(saved['events'],rows)
            self.assertEqual(saved['eventsAtReady'],2)
        for bad in ([],ready['events'][1:],ready['events']+[{'type':'disposed'}]):
            with self.assertRaises(ValueError):
                parity.through_capture(ready,journal(bad))

    def test_device_context_precedes_and_outlives_view(self):
        def readings(**fields):
            return dict(device=dict.fromkeys(['before','attached','after'],fields))
        android=dict(platform='android',device_model='emulator',os_version='16',
                     app_version='0.1.0+1',app_build='1')
        ios=readings(**dict(android,platform='ios',device_model='simulator'))
        checks.check_device(ios,readings(**android))
        for override in [dict(platform='ios'),dict(app_build=1),dict(app_version='0.1.0'),
                         dict(device_model=''),dict(os_version=False),dict(unexpected='extra'),
                         dict(app_build='2'),dict(app_build='2',app_version='0.1.0+2')]:
            with self.assertRaises(ValueError):
                checks.check_device(ios,readings(**dict(android,**override)))
        for step in ('before','attached','after'):
            log=readings(**android)
            del log['device'][step]
            with self.assertRaises(ValueError):
                checks.check_device(ios,log)
            log['device'][step]=dict(android,os_version='15')
            with self.assertRaises(ValueError):
                checks.check_device(ios,log)

    @patch('parity.time.sleep')
    @patch('parity.run')
    def test_only_empty_simulator_esrch_is_retried(self,run,sleep):
        out,err=self.root/'ios.log',self.root/'ios.err'
        for f in out,err:
            f.touch()
        def start():
            return parity.simulator_launch('sim',{},out,err)
        problem=sp.CalledProcessError(3,'launch',stderr=(
            b'(domain=NSPOSIXErrorDomain, code=3): did not return a process handle nor launch error'))
        run.side_effect=[problem,b'PID Status Label',b'app: 100']
        self.assertEqual(start(),b'app: 100')
        sleep.assert_called_once_with(1)
        run.side_effect=[problem,f'42 0 UIKitApplication:{parity.APP}[123]'.encode()]
        with self.assertRaisesRegex(RuntimeError,'Untracked'):
            start()
        run.side_effect=[sp.CalledProcessError(1,'launch',stderr=b'Launch failed')]
        with self.assertRaisesRegex(RuntimeError,'Launch failed'):
            start()
        out.write_text('App started')
        run.side_effect=[problem]
        with self.assertRaisesRegex(RuntimeError,'NSPOSIX'):
            start()

    def test_disposal_waits_for_the_actual_render_thread(self):
        log=b'12-30 20:07:50.940 29558 29594 I Snowfall: View disposed\n'
        self.assertTrue(parity.renderer_stopped(29558,log,b'29558 29595\n'))
        self.assertFalse(parity.renderer_stopped(29558,log,b'29558 29594 29595\n'))
        self.assertFalse(parity.renderer_stopped(29558,log,b''))
        self.assertFalse(parity.renderer_stopped(1558,log,b'1558 29884\n'))
        self.assertFalse(parity.renderer_stopped(29558,b'',b'29558\n'))

    def test_repeat_selection_keeps_the_camera_and_emits_one_change(self):
        from test_telemetry import gesture
        spec=next(s for s in parity.fixtures() if s['id']=='repeat-roof')
        roof=dict(id='bangor',index=14,x=340.,y=395.,visible=True)
        city=dict(id='bangor',index=14,roster='opponent')
        log=[dict(type=name,args=data) for name,data in [
            ('anchors',[roof]),('awaitInput','pick'),('moving',None),('city',city),
            ('anchors',[dict(roof,x=340.0001)]),('ack:touch','pick'),
            ('awaitInput','pick-again'),('ack:touch','pick-again')]]
        log.insert(5,gesture())
        log.insert(-1,gesture())
        self.assertEqual(checks.compare_events(log,log,spec),0)
        for bad in [log[:-1],log+[log[3]],log+[dict(type='anchors',args=[dict(roof,x=343.)])]]:
            with self.assertRaises(ValueError):
                checks.compare_events(bad,bad,spec)

    def test_matched_black_frames_or_green_artifacts_are_failures(self):
        tile=np.full((100,100,3),24,dtype=np.uint8)
        tile[:20]=42
        checks.check_terrain(tile)
        tile[4:9,6:10]=[0,255,0]
        with self.assertRaises(ValueError):
            checks.check_terrain(tile)
        tile[:]=0
        tile[::8,::8]=[48,236,250]
        with self.assertRaises(ValueError):
            checks.check_terrain(tile)

    def test_recycled_pid_logs_are_bounded_by_the_android_clock(self):
        def adb(*args):
            if args==('shell','date','+%s.%N'):
                return b'1798680100.123456789\r\n'
            if args==('shell','ps','-p','18931','-o','ELAPSED='):
                return '   00:09\n'
            self.assertEqual(args,('logcat','-d','-T','1798680100.123456789','--pid=18931',
                                   '-v','threadtime'))
            return b'current launch'
        since=device_log.before_launch(adb)
        self.assertEqual(device_log.read(adb,18931,since,'-v','threadtime'),b'current launch')
        self.assertEqual(device_log.running_since(adb,18931),'1798680090.000000000')
        for stamp in ('','1798680100','1798680100.%N'):
            with self.assertRaises(ValueError):
                device_log.before_launch(lambda *args:stamp)

    @patch('parity.sources',return_value=dict(renderer='current',game='app'))
    def test_capture_digest(self,_):
        for name in ('ios.png','android.png','ios.json','android.json','ios.err','ios.log','android.log'):
            (self.root/name).write_bytes(name.encode())
        (self.root/'spec.json').write_text(json.dumps(self.spec))
        metrics=dict(verified=True,source='current',capture=parity.capture_digest(self.root))
        (self.root/'android-diff.json').write_text(json.dumps(metrics))
        self.assertTrue(parity.reusable(self.root,self.spec))
        self.assertFalse(parity.reusable(self.root,dict(self.spec,utc=0)))
        (self.root/'android.log').write_text('a later launch')
        self.assertFalse(parity.reusable(self.root,self.spec))

    @patch('parity.sources',return_value=dict(renderer='current',game='app'))
    def test_wrong_build_missing_event_or_missing_rejection(self,_):
        self.spec.update(commands=[['pose','home'],['pose','bogus','pose']],expect=['anchors'])
        data=dict(id='day',source='current',events=[
            {'type':t} for t in ('attach','ack:pose','reject:pose','anchors')])
        parity.verify(data,self.spec)
        with self.assertRaises(ValueError):
            parity.verify(dict(data,source='earlier'),self.spec)
        for i in range(4):
            with self.assertRaises(RuntimeError):
                parity.verify(dict(data,events=data['events'][:i]+data['events'][i+1:]),self.spec)

    def test_station_time_is_only_movable_input(self):
        now=next(f for f in parity.fixtures() if f['id']=='station')
        saved=json.loads(json.dumps(now))
        saved['commands'][1][1][0]['observed']-=10
        self.assertTrue(parity.same_fixture(now,saved))
        saved['commands'][1][1][0]['snow']=.1
        self.assertFalse(parity.same_fixture(now,saved))

    def test_occlusion_needs_the_same_pixels_on_both_devices(self):
        for name in ('draft','caption','column','prop'):
            for policy in ('front','overlap'):
                folder=self.root/'ordering'/(name+'-'+policy)
                folder.mkdir(parents=True)
                (folder/'spec.json').write_text(json.dumps(dict(roi=[0,10,32,30])))
                for side in ('android','ios'):
                    image=Image.new('RGB',(32,30))
                    if policy=='front':
                        image.paste('white',(0,10,14,30))
                    image.save(folder/(side+'.png'))
        stats=audit.order_changes(self.root)
        self.assertEqual(stats['caption']['intersectionOverUnion'],1)
        for rect in [(0,0,32,10),(18,10,32,30)]:
            image=Image.new('RGB',(32,30))
            image.paste('white',rect)
            image.save(self.root/'ordering/column-front/android.png')
            with self.assertRaises(ValueError):
                audit.order_changes(self.root)

    def test_matched_game_requires_the_same_dated_maps(self):
        spec=parity.case('target','week')
        weather=dict.fromkeys(('clouds','goes','lightning','wind','radar'),'sample time')
        anchors=[dict(id=str(i),index=i,x=100,y=50,visible=True) for i in range(16)]
        def log(frame):
            return [dict(type=name,args=data) for name,data in [
                ('gameStartup','client.globe.ready'),('weekHeight',320),('gameWeather',frame),('gameWeek',4),
                ('anchors',anchors)]]
        self.assertEqual(checks.compare_events(log(weather),log(weather),spec),0)
        ready=log(weather)
        for missing in (ready[1:],ready[:1]+ready):
            with self.assertRaises(ValueError):
                checks.compare_events(missing,missing,spec)
        for other in (dict(weather,goes='new time'),{}):
            with self.assertRaises(ValueError):
                checks.compare_events(log(weather),log(other),spec)
        with self.assertRaises(ValueError):
            checks.compare_events(log({}),log({}),spec)
        with self.assertRaises(ValueError):
            checks.compare_events(log(weather),log(weather),dict(spec,commands=[['touch','game-pick']]))
        anchors[0]=anchors[1]
        with self.assertRaises(ValueError):
            checks.compare_events(log(weather),log(weather),spec)

    def test_both_sides_must_present_and_cancel_the_requested_share(self):
        spec=parity.case('share','share-card',commands=[['shareResult','card']])
        log=[dict(type='shareError',args=reason)
             for reason in ['share_arguments']*3+['share_busy']]
        log.extend([dict(type='chooser',args='card'),dict(type='ack:shareResult',args={'completed':False})])
        checks.compare_events(log,log,spec)
        for missing in (log[:-1],log[:-2]+log[-1:]):
            with self.assertRaises(ValueError):
                checks.compare_events(missing,missing,spec)
        with self.assertRaises(ValueError):
            checks.compare_events(log,log,dict(spec,id='share-text'))
        for invalid in (None,dict(completed=True),dict(completed=False,activity='other')):
            bad=log[:-1]+[dict(type='ack:shareResult',args=invalid)]
            with self.assertRaises(ValueError):
                checks.compare_events(bad,bad,spec)

    def test_mobile_pages_cover_every_subject_once(self):
        rows=[(dict(id=i),Image.new('RGB',(8,8),(i,0,0))) for i in range(14)]
        parity.contact(self.root,'android',rows)
        with Image.open(self.root/'android-sheet.png') as all_rows:
            self.assertEqual(all_rows.size,(24,40))
        with Image.open(self.root/'android-sheet-1.png') as first:
            self.assertEqual(first.size,(24,32))
            self.assertEqual(first.getpixel((16,24))[0],11)
        with Image.open(self.root/'android-sheet-2.png') as second:
            self.assertEqual(second.size,(24,8))
            self.assertEqual(second.getpixel((0,0))[0],12)
            self.assertEqual(second.getpixel((8,0))[0],13)


if __name__=='__main__':
    unittest.main()
