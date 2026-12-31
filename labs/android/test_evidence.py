"""Guards against accepting missing commands, stale captures and partial runs."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image

import audit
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
