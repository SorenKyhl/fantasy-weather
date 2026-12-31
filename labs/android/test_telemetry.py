"""Native GPU telemetry uses the same flat, bounded fields on both channels."""
import copy
import re
import unittest

from parity import ROOT, fixtures
from recovery import plans
import telemetry


def event(name,fields):
    return {'type':'telemetry','args':dict(event='client.globe.'+name,properties=fields)}


def problem(code=-4,*,reason='command_error',stage='frame'):
    return dict(reason=reason,gpu_code=code,simulated=True,**{'pass':stage})


def reset(attempt=1,**fields):
    context=dict(thermal=0,roster_size=16,bars=0,foreground_cast=False,motion=False,active=True)
    return event('gpu_reset',problem()|context|dict(attempt=attempt)|fields)


def recovered(attempt=1):
    return event('renderer_recovered',dict(attempt=attempt,simulated=True,duration_ms=203))


class GpuEvents(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.specs={s['id']:s for s in [*fixtures(),*plans()]}

    def check(self,ios,android,name='reset-day'):
        telemetry.compare(ios,android,self.specs[name])

    def test_published_gpu_contract(self):
        doc=(ROOT/'app/docs/globe-channel.md').read_text()
        section=doc.split('### GPU faults',1)[1].split('\n##',1)[0]
        rows=re.findall(r'^\| client\.globe\.(\w+) \| ([^|]+) \|',section,re.M)
        expected={'gpu_reset','renderer_recovered','renderer_failed'}
        self.assertEqual({name for name,_ in rows},expected)
        self.assertEqual(len(rows),len(expected))
        for name,fields in rows:
            self.assertCountEqual([f.strip() for f in fields.split(',')],telemetry.SCHEMAS[name])

    def test_signed_codes_and_clock(self):
        metal=[reset(gpu_code=2,thermal=-1),recovered()]
        android=[reset(),recovered()]
        self.check(metal,android)
        self.check(metal,[reset(**problem(-1000000000,reason='surface_lost',stage='surface')),
                          recovered()],'surface-night')
        clock=[reset(**problem(0,reason='no_frame',stage='display')),recovered()]
        self.check(clock,clock,'lost-clock')
        for invalid in [metal,[],android[:-1],android[::-1],android*2,clock]:
            with self.assertRaises(ValueError):
                self.check(metal,invalid)

    def test_unknown_telemetry_never_passes_by_matching_on_both_sides(self):
        first=reset()
        for invalid in [reset(code=-4),reset(debug='renderer'),reset(attempt=True),
                        reset(active=1),reset(motion={}),reset(simulated=False),
                        reset(bars=-1),reset(roster_size=72),reset(thermal=4)]:
            with self.assertRaises(ValueError):
                self.check([reset(gpu_code=2),recovered()],[invalid,recovered()])
        for field in ('reason','pass','gpu_code','simulated','active','roster_size','thermal','motion',
                      'foreground_cast','bars','attempt'):
            broken=copy.deepcopy(first)
            broken['args']['properties'].pop(field)
            with self.assertRaises(ValueError):
                list(telemetry.packets([broken]))
        first['args']['extra']=1
        with self.assertRaises(ValueError):
            list(telemetry.packets([first]))
        invalid=[event('unknown',{})]
        with self.assertRaises(ValueError):
            self.check(invalid,invalid)

    def test_retry_and_foreground_sequence(self):
        twice=[reset(),reset(2),recovered(2)]
        stopped=twice[:-1]+[reset(3),event('renderer_failed',problem())]
        returned=stopped+[recovered()]
        for fixture,expected in [('two-devices',twice),('budget-stop',stopped),
                                 ('after-failure',returned),('out-of-date',[])]:
            spec=self.specs[fixture]
            telemetry.validate(expected,spec,'android')
            for wrong in [twice,stopped,returned,[],[reset(),reset(),recovered(2)],
                          [reset(),reset(2),reset(3),recovered(3)]]:
                if wrong!=expected:
                    with self.assertRaises(ValueError):
                        telemetry.validate(wrong,spec,'android')

    def test_late_or_incomplete_presentations(self):
        spec=self.specs['reset-day']
        markers=['Study inject VkResult -4','Device restored, 5 maps, 0 stamps',
                 'Replacement frame presented','Earth frame settled']
        telemetry.check_vulkan('\n'.join(markers),spec)
        for index in range(len(markers)):
            with self.assertRaises(ValueError):
                telemetry.check_vulkan('\n'.join(markers[:index]+markers[index+1:]),spec)
        with self.assertRaises(ValueError):
            telemetry.check_vulkan('\n'.join(markers[:-2]+markers[-2:][::-1]),spec)

    def test_weather_must_return_after_replacement(self):
        spec=self.specs['reset-day']
        layers=[c[1]['layer'] for c in spec['commands'] if c[0]=='map']
        self.assertEqual(len(set(layers)),5)
        updates=['Updated '+layer for layer in layers]
        recovered='Earth recovered after 472 ms, generation 1'
        def ready(lines):
            return telemetry.metal_maps_ready('\n'.join(lines),spec)
        self.assertTrue(ready([*updates,recovered,*reversed(updates)]))
        self.assertFalse(ready(updates))
        self.assertFalse(ready([*updates,recovered,*updates[1:],updates[-1]]))
        self.assertFalse(ready([recovered,*updates[1:],'Updated other']))
        metal='\n'.join(['Earth study before simulation, bars 0, foreground false, observations 5',
                         'Earth reset command_error frame code 2 simulated true',recovered,*updates])
        vulkan='\n'.join(['Study inject VkResult -4','Device restored, 5 maps, 0 stamps',
                          'Replacement frame presented','Earth frame settled'])
        telemetry.check_pair(metal,vulkan,spec)
        with self.assertRaises(ValueError):
            telemetry.check_pair(metal.replace('observations 5','observations 2'),vulkan,spec)
