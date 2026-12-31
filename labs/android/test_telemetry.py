"""Native globe telemetry uses the same flat, bounded fields on both channels."""
import copy
import json
import re
import unittest
from unittest.mock import patch

from parity import ROOT, fixtures
from recovery import plans
import telemetry
import touch
import event_traces


def event(name,fields):
    return {'type':'telemetry','args':dict(event='client.globe.'+name,properties=fields)}


def problem(code=-4,*,reason='command_error',stage='frame'):
    return dict(reason=reason,gpu_code=code,simulated=True,**{'pass':stage})


def reset(attempt=1,**fields):
    context=dict(thermal=0,roster_size=16,bars=0,foreground_cast=False,motion=False,active=True)
    return event('gpu_reset',problem()|context|dict(attempt=attempt)|fields)


def recovered(attempt=1):
    return event('renderer_recovered',dict(attempt=attempt,simulated=True,duration_ms=203))


def gesture(**kw):
    camera=dict(lat=36.,lon=-97.45,zoom=1.92,tilt=40.2133,bearing=0.)
    row=dict(kind='tap',target='bar',fingers=1,city_id='bangor',duration_ms=35,
             rubber_band=False,cancelled=False,duel=False,pinch_exit=False,coast=False,
             panned=False,pinched=False,tilted=False,rotated=False,
             explored=False,limit_feedback=False,radar_changed=False)
    for prefix in ('start_','end_'):
        row.update({prefix+k:v for k,v in camera.items()})
    return event('gesture',row|kw)


class ActionEvents(unittest.TestCase):
    def test_evidence_has_only_ordered_envelopes_and_separate_share_replies(self):
        records=[dict(type='attach',args='private'),gesture(),dict(type='anchors',args=[]),
                 event('sheet_active',{'active':True}),dict(type='ack:shareResult',args={'completed':False})]
        self.assertEqual(event_traces.extract(records,'touch'),[records[1]['args'],records[3]['args']])
        self.assertEqual(event_traces.extract(records,'share'),[{'completed':False}])
        with self.assertRaises(ValueError):
            event_traces.extract(records+[gesture(touch_x=10)],'touch')
        with self.assertRaises(ValueError):
            event_traces.extract(records+[records[-1]],'share')

    def test_exact_rate_contract_and_power_precedence(self):
        def rate(start,end,reason,thermal=0,saving=False,active=True):
            return dict(from_hz=start,to_hz=end,reason=reason,thermal=thermal,low_power=saving,active=active)
        for fields in (rate(60,120,'active'),rate(60,120,'headroom'),rate(30,60,'recovery'),
                       rate(30,60,'display',-1),rate(120,60,'gpu_pressure'),rate(120,60,'thermal',1),
                       rate(30,60,'thermal',2,True),rate(60,30,'thermal',3),rate(120,60,'low_power',0,True),
                       rate(60,20,'idle',1,True,False),rate(30,15,'idle',2,True,False),
                       rate(60,15,'cool_start',active=False)):
            telemetry.check_packet('rate_changed',fields)
        for bad in (rate(60,60,'display'),rate(60,80,'active'),rate(80,60,'display'),
                    rate(30,120,'headroom'),rate(120,60,'thermal'),rate(120,60,'low_power',1,True),
                    rate(60,120,'active',2),rate(60,30,'idle'),rate(60,30,'unknown',active=False),
                    rate(120,30,'idle',0,True,False),rate(120,60,'gpu_pressure',0,True),
                    rate(30,60,'display',active=1),rate(60,120,'active')|{'fps':120}):
            with self.subTest(fields=bad),self.assertRaises(ValueError):
                telemetry.check_packet('rate_changed',bad)
        def cycle(hz,reason):
            return [event('rate_changed',rate(hz,30,'idle',active=False)),
                    event('rate_changed',rate(30,hz,reason)),
                    event('flight',dict(phase='start',source='pose',duration_ms=0)),
                    event('flight',dict(phase='finish',source='pose',duration_ms=805)),
                    event('rate_changed',rate(hz,30,'idle',active=False))]
        spec=dict(group='tracking',id='rate-cycle')
        left,right=cycle(120,'active'),cycle(60,'display')
        telemetry.compare(left,right,spec)
        for wrong in ([],right[:-1],right[:1]+right,left[:2]+right[2:],
                      [right[i] for i in (0,2,1,3,4)]):
            with self.assertRaises(ValueError):
                telemetry.compare(left,wrong,spec)

    def test_real_android_heat_edges_and_cool_reference(self):
        spec=dict(group='tracking',id='thermal-cycle')
        rows=[event('thermal_changed',{'from':a,'to':b}) for a,b in [(0,1),(1,2),(2,3),(3,0)]]
        def request(start,end,heat,reason,active=False):
            return event('rate_changed',dict(from_hz=start,to_hz=end,reason=reason,thermal=heat,
                                             low_power=False,active=active))
        quiet=rows[:2]+[request(30,15,2,'idle')]+rows[2:]+[request(15,30,0,'idle')]
        active=[rows[0],event('thermal_changed',{'from':1,'to':3}),request(60,30,3,'thermal',True),
                rows[3],request(30,60,0,'display',True)]
        telemetry.compare([],quiet,spec)
        moving=dict(spec,id='thermal-active')
        telemetry.compare([],active,moving)
        for wrong in [[],rows,active[:-1],quiet]:
            with self.assertRaises(ValueError):
                telemetry.compare([],wrong,moving)
        for wrong in [[],rows,active,quiet[:-1],quiet[1:],quiet[:2]+quiet,quiet[::-1]]:
            with self.assertRaises(ValueError):
                telemetry.compare([],wrong,spec)

    @patch('touch.time.sleep')
    def test_thermal_rehearsal_refuses_phone_or_prior_override_and_restores_on_error(self,_):
        commands=[]
        def fake(*args):
            if 'getprop' in args:
                return b'1' if emulator else b'0'
            if 'dumpsys' in args:
                return b'IsStatusOverride: '+override+b'\nThermal Status: 0\n'
            commands.append(args[3:])
        def wait(read,why,timeout):
            if not read():
                raise TimeoutError(why)
        for emulator,override in ((False,b'false'),(True,b'true')):
            with self.assertRaises(RuntimeError):
                touch.thermal_cycle(fake,lambda:None,lambda:0,wait)
        self.assertFalse(commands)
        emulator,override=True,b'false'
        with self.assertRaises(TimeoutError):
            touch.thermal_cycle(fake,lambda:None,lambda:0,wait)
        self.assertEqual(commands,[('override-status','1'),('reset',)])

    def test_both_published_contracts(self):
        exported=json.loads((ROOT/'app/docs/globe-events.json').read_text())
        self.assertEqual(exported,sorted(telemetry.PREFIX+name for name in telemetry.SCHEMAS))
        doc=(ROOT/'app/docs/globe-channel.md').read_text()
        backend=(ROOT/'backend/docs/events.md').read_text()
        native=dict(re.findall(r'^\| client\.globe\.(\w+) \| ([^|]+) \|',doc,re.M))
        tracker=dict(re.findall(r'^\| `client\.globe\.(\w+)` \| [^|]+ \| ([^|]*)\|',backend,re.M))
        self.assertEqual(native.keys(),telemetry.SCHEMAS.keys())
        # Startup belongs to Flutter. The paired driver records it under
        # gameStartup, separate from the native earth/<id> method.
        self.assertEqual(set(tracker),set(telemetry.SCHEMAS)|{'ready','failed'})
        for name,required in telemetry.SCHEMAS.items():
            optional=telemetry.OPTIONAL.get(name,{})
            expected=required.keys()|optional.keys()
            self.assertCountEqual(re.findall(r'`(\w+)`',tracker[name]),expected)
            self.assertCountEqual(re.findall(r'`(\w+)` \(optional\)',tracker[name]),optional)
            self.assertEqual(set(re.findall(r'\w+',native[name]))-{'optional','and'},expected)

    def test_picker_open_select_or_dismiss(self):
        def log(menu,kind):
            rows=[('client.week_menu.opened',dict(menu=menu))]
            if kind=='week-closed': rows.append(('client.week_menu.closed',dict(menu=menu)))
            if kind=='week-three': rows.append(('client.week.selected',dict(chosen_week=3,before=4,chosen_past=True,changed=True)))
            return [dict(type='weekPicker',args=dict(event=n,properties=p)) for n,p in rows]
        for name in ['week-menu','week-three','week-closed']:
            spec=dict(group='menu',id=name)
            ios,android=log('system',name),log('app',name)
            telemetry.compare(ios,android,spec)
            for wrong in ([],ios,android[:-1],android*2):
                with self.assertRaises(ValueError):
                    telemetry.compare(ios,wrong,spec)

    def test_held_exit_requires_the_restored_camera_before_finger_up(self):
        case=next(s for s in fixtures() if s['id']=='matched-return')
        self.assertEqual(case['commands'][-1],['touch','hold-exit'])
        self.assertGreater(touch.gesture('hold-exit',[])[1][-1],touch.gesture('exit',[])[1][-1])
        phases=[('duel',dict(phase=p)) for p in ('enter','settled','exit','cleared')]
        fields=gesture(kind='pinch',target='empty',fingers=2,duel=True,pinch_exit=True,
                       end_zoom=1.92)['args']['properties']
        fields.pop('city_id')
        lift=('gesture',fields)
        rows=[*phases,lift]
        telemetry.compare_actions(rows,rows,case)
        for wrong in [[*phases[:-1],lift,phases[-1]],
                      [*phases,('gesture',dict(fields,pinch_exit=False))]]:
            with self.assertRaises(ValueError):
                telemetry.compare_actions(wrong,wrong,case)
        with self.assertRaises(ValueError):
            telemetry.compare_actions(rows,[*phases,('gesture',dict(fields,end_zoom=2.1))],case)

    def test_single_lift_and_no_duplicates(self):
        case=dict(gestures=[['tap','bar']])
        a=[gesture()]
        telemetry.compare(a,[gesture(duration_ms=0)],case)
        for b in [[],a+a,[gesture(cancelled=True)],[gesture(city_id='seattle')],
                  [gesture(end_lat=48.)],[gesture(fingers=2)],[gesture(kind='double_tap')]]:
            with self.assertRaises(ValueError):
                telemetry.compare(a,b,case)
        with self.assertRaises(ValueError):
            telemetry.compare([],[],case)

    def test_rejects_unsafe_or_malformed_fields(self):
        for override in [dict(city_id='https://example.invalid'),dict(touch_x=157),dict(kind='swipe'),
                         dict(start_lat=92.),dict(end_zoom=0.),dict(end_lon=float('nan')),
                         dict(duration_ms=-1),dict(city_id=None),dict(fingers=True),dict(target='contact'),
                         dict(coast=1),dict(hit_limit=True),dict(pinch_exit=True)]:
            with self.assertRaises(ValueError):
                list(telemetry.packets([gesture(**override)]))
        for name,data in [
            ('cast',dict(model='mascot',phase='start',action='place',slot='slot')),
            ('load_failed',dict(source='map',reason='decode',count=0)),
            ('thermal_changed',{'from':0,'to':5}),
            ('sheet_active',{'active':1})]:
            with self.assertRaises(ValueError):
                list(telemetry.packets([event(name,data)]))

    def test_budget_and_thermal_are_local(self):
        row=dict(duration_ms=10000,frames=303,over_budget=17,missed=3,requested_hz=60,
                 gpu_ms=8.25,max_ms=21.0,thermal=2)
        data=[event('frame_budget',row),event('thermal_changed',{'from':1,'to':2})]
        telemetry.compare([],data,{})
        for change in [dict(gpu_ms=float('inf')),dict(thermal=4),dict(frames=-1),
                       dict(over_budget=-1),dict(missed=-1),dict(max_ms=-1),dict(duration_ms=9999)]:
            with self.assertRaises(ValueError):
                list(telemetry.packets([event('frame_budget',row|change)]))

    def test_order_and_properties_for_actions(self):
        names=[
            ('flight',dict(phase='start',source='focus',duration_ms=0,city_id='buffalo')),
            ('flight',dict(phase='finish',source='focus',duration_ms=860,city_id='buffalo')),
            ('duel',dict(phase='enter',left_id='buffalo',right_id='miami',source='button')),
            ('sheet_active',dict(active=True)),('weather_shown',dict(city_id='buffalo',effect='snow')),
            ('cast',dict(model='mascot',action='play',clip='wave',phase='start')),
            ('cast',dict(model='mascot',action='play',clip='wave',phase='finish',duration_ms=855,cue='enter')),
            ('load_failed',dict(source='clouds',reason='decode',count=1))]
        a=[event(n,f) for n,f in names]
        telemetry.compare(a,a,{})
        for i in range(len(a)):
            with self.assertRaises(ValueError):
                telemetry.compare(a,a[:i]+a[i+1:],{})
        with self.assertRaises(ValueError):
            telemetry.compare(a,a[::-1],{})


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

    def test_map_gate_only_for_accepted_weather_rehearsals(self):
        gated=set()
        for case in fixtures():
            env=case.get('env',{})
            if case.get('recovery',{}).get('maps'):
                layers={c[1]['layer'] for c in case['commands'] if c[0]=='map' and len(c)==2}
                self.assertEqual(layers,{'clouds','goes','radar','wind','lightning'})
                self.assertEqual(env['RECOVERY_MAPS'],5)
                gated.add(case['id'])
            else:
                self.assertNotIn('RECOVERY_MAPS',env)
        self.assertEqual(gated,{'reset-day','late-radar','surface-night','lost-clock','reset-landing'})
        for case in plans():
            self.assertNotIn('RECOVERY_MAPS',case['env'])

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
