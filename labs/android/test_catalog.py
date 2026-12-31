"""Authoring commitments shared by Metal and Vulkan. Test the shipped files."""
import json
import unittest

from cues import validate_hits
from parity import fixtures
from parity import ROOT, cast_models


class MotionCatalog(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.assets=ROOT/'app/assets/cast'
        cls.catalog=json.loads((cls.assets/'motion-catalog.json').read_text())
        cls.cues=cls.catalog['cues']
        cls.pieces=cls.catalog.get('pieces',{})
        cls.models=set(cast_models())

    def test_asset_coverage_and_clocks(self):
        self.assertEqual(self.catalog['version'],1)
        self.assertEqual(self.catalog['ticksPerSecond'],600)
        self.assertEqual({p.name for p in self.assets.glob('*.cue')},
                         {f'motion-{name}.cue' for name in self.cues})
        for name,c in self.cues.items():
            with self.subTest(cue=name):
                self.assertRegex(name,r'^[A-Za-z0-9_]{1,64}$')
                self.assertIn(c['rig'],self.models | set(self.pieces) | {'city'})
                self.assertLessEqual((self.assets/f'motion-{name}.cue').stat().st_size,1_000_000)
                duration=c['duration']
                self.assertTrue(0<duration<=12000 and 0<=c['still']<=duration)
                self.assertIs(type(c['loop']),bool)
                impacts=c['impacts']
                self.assertEqual(impacts,sorted(set(impacts)))
                self.assertTrue(all(type(t) is int and 0<=t<=duration for t in impacts))
                self.assertEqual(c['seconds'],duration/600)
                self.assertEqual(c['hit'],impacts[0]/600 if impacts else 0)
                self.assertEqual('prop' in c,'propCue' in c)
                if 'prop' in c:
                    piece=c['prop']
                    self.assertIn(piece,self.models | set(self.pieces))
                    prop=self.cues[c['propCue']]
                    self.assertEqual(prop['rig'],piece)
                    self.assertEqual(prop['impacts'],[])
                    for field in ('duration','loop','still'):
                        self.assertEqual(c[field],prop[field])
        for piece in self.pieces:
            for ext in ('.cast','.webp'):
                self.assertTrue((self.assets/(piece+ext)).is_file())

    def test_dual_takes(self):
        for cue,model,take,tick in [('stamp','stamp','stampStrike',252),
                                    ('win','crown','crownLift',540),
                                    ('leanClose','snowGauge','gaugeLean',426),
                                    ('spinFront','snowGauge','gaugeSpin',1574),
                                    ('drop','snowPuff','puffBurst',132)]:
            c=self.cues[cue]
            self.assertEqual((c['prop'],c['propCue'],c['impacts']),(model,take,[tick]))
            self.assertIs(c.get('optionalProp',False),cue=='drop')

    def test_pairs_include_every_primary_and_companion(self):
        rows=list(fixtures())
        self.assertEqual({key for s in rows for key in s.get('tracks',[])},set(self.cues))
        self.assertEqual(len({s['id'] for s in rows}),len(rows))
        for case in rows:
            if 'tracks' in case:
                self.assertEqual(case['skinned'],len(case['tracks']))
                actor=case['commands'][0][1]
                self.assertEqual(actor['cue'],case['tracks'][0])
                if len(case['tracks'])>1:
                    self.assertEqual(self.cues[actor['cue']]['propCue'],case['tracks'][1])

    def test_contact_fields_and_counts(self):
        cases={s['id']:s for s in fixtures()}
        stamp=dict(cue='stamp',slot='demo',index=0,tick=252,hit=.42,seconds=.8,reduced=False)
        event=dict(type='castHit',args=stamp)
        validate_hits([event],cases['cue-stamp'])
        validate_hits([],cases['before-stamp'])
        self.assertEqual(cases['quiet-crown']['expectedHits'],[
            dict(cue='win',slot='demo',index=0,tick=540,hit=.9,seconds=1.4,reduced=True)])
        for change in [dict(index=False),dict(tick=252.),dict(hit=.421),dict(user=1),dict(reduced=0)]:
            with self.assertRaises(ValueError):
                validate_hits([dict(type='castHit',args=dict(stamp,**change))],cases['cue-stamp'])
        for wrong in ([],[event,event]):
            with self.assertRaises(ValueError):
                validate_hits(wrong,cases['cue-stamp'])
        for label in ('before-stamp','hit-hidden','hit-preview','cue-posters','cue-mismatch','hit-cancel'):
            with self.assertRaises(ValueError):
                validate_hits([event],cases[label])
        reset=dict(type='telemetry',args={'event':'client.globe.gpu_reset'})
        validate_hits([event,reset],cases['hit-recovery'])
        with self.assertRaises(ValueError):
            validate_hits([reset,event],cases['hit-recovery'])

    def test_city_and_mascot_contacts(self):
        for name,tick in {'enter':210,'drop':132,'pickSmall':129,'pickGood':183,'pickGreat':264,
                          'loss':261,'weatherSnow':285,'weatherRain':256,'weatherHeat':276,
                          'weatherCold':165}.items():
            with self.subTest(cue=name):
                c=self.cues[name]
                self.assertEqual(c['rig'],'city' if name=='drop' else 'mascot')
                self.assertEqual(c['impacts'],[tick])
        for name in ['idleBreath','idleTap','idleLook','idleStretch','idleWobble']:
            c=self.cues[name]
            self.assertTrue(c['loop'])
            self.assertEqual(c['impacts'],[])

    def test_collectible_reveals(self):
        for model,name,tick in [
            ('weekTrophy','revealWeek',288),('seasonTrophy','revealSeason',510),
            ('snowBadge','revealSnow',225),('upsetBadge','revealUpset',201),
            ('lineupBadge','revealLineup',311),('inviteTicket','showInvite',270)
        ]:
            with self.subTest(cue=name):
                c=self.cues[name]
                self.assertIn(model,self.pieces)
                self.assertEqual((c['rig'],c['impacts']),(model,[tick]))
                self.assertFalse(c['loop'])
                self.assertNotIn('prop',c)

    def test_avatar_actions(self):
        avatars=sorted(m for m in self.models if m.endswith('Avatar'))
        self.assertGreaterEqual(len(avatars),8)
        for model in avatars:
            character=model[:-len('Avatar')].capitalize()
            for action in ('picked','arrive','happy','smug','worried','shocked','sad','taunt','cheer'):
                name=action+character
                with self.subTest(cue=name):
                    c=self.cues[name]
                    self.assertEqual(c['rig'],model)
                    self.assertFalse(c['loop'])
                    if action=='picked':
                        self.assertEqual((c['duration'],c['impacts']),(300,[192]))
                    elif action=='arrive':
                        self.assertEqual((c['duration'],c['impacts']),(270,[120]))
                    elif action in ('taunt','cheer'):
                        self.assertEqual(len(c['impacts']),1)
                    else:
                        self.assertEqual(c['impacts'],[])
                        self.assertEqual(c['duration'],c['still'])


if __name__=='__main__':
    unittest.main()
