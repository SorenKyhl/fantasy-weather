"""The camera audit must reject a missed transition even with matching pictures."""
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

import numpy as np

import camera
import duel_motion as trace


class GlobeAudit(unittest.TestCase):
    def test_both_traces_must_follow_input_and_hit_each_limit(self):
        with TemporaryDirectory() as folder:
            path=Path(folder)
            (path/'gestures.txt').write_text('0 begin\n1 pinch\n2 pinch\n3 end\n')
            rows=np.zeros((4,len(camera.COLS)))
            rows[:,0]=np.arange(4)
            rows[1:3,3]=np.log([140,.6])
            rows[1:3,13]=1

            def save(data):
                for side in ('swift','android'):
                    np.savetxt(path/(side+'.csv'),data,delimiter=',')

            save(rows)
            with patch.object(camera,'draw_curves'),patch('builtins.print'):
                camera.compare(path,'android')
            for data in (rows[:-1],rows[:,1:]):
                save(data)
                with self.assertRaisesRegex(ValueError,'invalid'):
                    camera.compare(path,'android')
            for col,values,reason in [(0,[0,.9,2,3],'clock'),(13,[0,2,0,0],'haptics'),
                                      (13,[1,0,0,1],'haptics'),(3,[0,np.nan,0,0],'invalid')]:
                bad=rows.copy()
                bad[:,col]=values
                save(bad)
                with self.assertRaisesRegex(ValueError,reason):
                    camera.compare(path,'android')


class DuelAudit(unittest.TestCase):
    def test_strokes_and_times_are_in_seconds(self):
        for hz in (60,120):
            data=trace.script(hz)
            ticks=data['ticks']
            self.assertEqual([s['t'] for s in ticks],[i/hz for i in range(16*hz+1)])
            self.assertEqual([s['pair'] for s in ticks if 'pair' in s],
                             ['pacific','lake','team','day-gain','rain-aid','tie'])
            self.assertFalse(data['pairs']['tie']['animate'])
            self.assertEqual(sum(bool(s.get('reduced')) for s in ticks),2)
            strokes=[s['touch'] for s in ticks if 'touch' in s]
            self.assertEqual(sum(p[5] for p in strokes),1)
            self.assertEqual(sum(p[3]==0 for p in strokes),4)
            self.assertGreater(max(p[4] for p in strokes),3.14)

    def test_alignment_and_subject_checks(self):
        with TemporaryDirectory() as folder:
            path=Path(folder)
            clock=[{'t':float(t)} for t in range(16)]
            (path/'input.json').write_text(json.dumps(dict(ticks=clock)))
            rows=np.zeros((len(clock),len(trace.COLUMNS)))
            idx=trace.COLUMNS.index
            rows[:,0]=np.arange(len(clock))
            rows[[1,3,9,10,11,12,13,14,15],idx('event')]=[1,1,-1,1,-1,1,-1,1,-1]
            rows[9,idx('exit')]=rows[9,idx('returning')]=1
            rows[4,idx('resistant')]=rows[5,idx('coasting')]=1
            rows[5:7,idx('roll')]=[.05,-.03]
            rows[3,idx('guide')]=rows[3,idx('alpha')]=1
            rows[4:6,idx('pulse')]=[-1,1]
            rows[11:14,idx('fade')]=[-1,.95,-1]
            def save(side):
                np.savetxt(path/(side+'.csv'),rows,delimiter=',')

            save('swift')
            save('android')
            with patch.object(trace,'draw_curves'),patch('builtins.print'):
                trace.compare(path,'android')
            for field,delta in [('t',.01),('event',1),('settled',1),('exit',1),
                                ('bars',1),('nx',.001),('rightHeight',.001),
                                ('roll',.001),('labels',.001),('pulse',.001)]:
                with self.subTest(field=field):
                    rows[8,idx(field)]=rows[8,idx(field)]+delta
                    save('android')
                    with self.assertRaises(ValueError):
                        trace.compare(path,'android')
                    rows[8,idx(field)]=rows[8,idx(field)]-delta
            rows[:,idx('exit')]=0
            save('swift')
            save('android')
            with self.assertRaisesRegex(ValueError,'Missing duel'):
                trace.compare(path,'android')


if __name__=='__main__':
    unittest.main()
