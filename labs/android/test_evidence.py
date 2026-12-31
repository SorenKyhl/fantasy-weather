"""Guards against accepting missing commands, stale captures and partial runs."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image

import audit
import checks
import parity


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
        for omit in ('center','play-all','interact-all','model-cityChicago','move-hug'):
            with self.assertRaises(ValueError):
                audit.coverage([f for f in fixtures if f['id']!=omit])

    def test_disposal_waits_for_the_actual_render_thread(self):
        log=b'12-30 20:07:50.940 29558 29594 I Snowfall: View disposed\n'
        self.assertTrue(parity.renderer_stopped(29558,log,b'29558 29595\n'))
        self.assertFalse(parity.renderer_stopped(29558,log,b'29558 29594 29595\n'))
        self.assertFalse(parity.renderer_stopped(29558,log,b''))
        self.assertFalse(parity.renderer_stopped(1558,log,b'1558 29884\n'))
        self.assertFalse(parity.renderer_stopped(29558,b'',b'29558\n'))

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
        def log(frame):
            return [dict(type=name,args=data) for name,data in [
                ('weekHeight',320),('gameWeather',frame),('gameWeek',4),
                ('anchors',[dict(id='test',index=0,x=100,y=50,visible=True)])]]
        self.assertEqual(checks.compare_events(log(weather),log(weather),spec),0)
        for other in (dict(weather,goes='new time'),{}):
            with self.assertRaises(ValueError):
                checks.compare_events(log(weather),log(other),spec)
        with self.assertRaises(ValueError):
            checks.compare_events(log({}),log({}),spec)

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
