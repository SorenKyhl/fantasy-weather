"""Check analysis boundaries independently of the measured files."""
import io
import unittest
from contextlib import redirect_stdout

from bar_study import layer_costs, lowest_rate, request_label, series, sky_history, slow_cadence, steady_requests


class FrameAnalysis(unittest.TestCase):
    def test_steady_requests_require_the_cool_interval_and_respect_power(self):
        def row(t, hz, heat='nominal', power=False):
            return dict(draw_us=t*1000000, hz=hz, thermal=heat,
                        low_power=str(int(power)), gpu_boost=str(int(hz == 120)))

        rows = [row(0, 120), row(1, 60, 'fair'), row(2, 60, 'serious'),
                row(3, 30, 'critical'), row(5, 60, power=True),
                row(8, 60), row(13, 60, 'fair')]
        self.assertEqual(steady_requests(rows + [row(43, 120)]), 2)
        self.assertEqual(steady_requests([row(0, 60)]), 0)
        for bad in [row(42.99, 120), row(50, 80), row(50, 120, 'fair'),
                    row(50, 120, power=True), row(50, 60, 'critical'),
                    dict(row(50, 60, 'fair'), gpu_boost='1')]:
            with self.subTest(row=bad), self.assertRaises(ValueError):
                steady_requests(rows + [bad])

    def test_thermal_switch_keeps_detail_and_records_both_endpoints(self):
        report = dict(environment='iOS device', renderQuality='automatic',
                      skyCaptures=['globe-sky-before.jpg','globe-sky-after.jpg'])
        rows = [dict(draw_us=i*100000, submitted_us=1, quality='automatic',
                     surface_width=1179, surface_height=2556, sky_mix=weight,
                     sky_width=786 if weight else 1179, sky_height=1704 if weight else 2556,
                     capture=label) for i,(weight,label) in enumerate([
                         (0,''),(0,'before'),(.10,''),(.75,''),(1,'after')])]
        self.assertEqual(sky_history(report, rows),[(0,'full'),(.2,'fade'),(.4,'efficient')])
        rows[3]['surface_width'] = 786
        with self.assertRaises(ValueError):
            sky_history(report, rows)
        rows[3]['surface_width'] = 1179
        rows[4]['sky_mix'] = .9
        with self.assertRaises(ValueError):
            sky_history(report, rows)

    def test_ground_requires_reduced_sky_and_restores_native_detail(self):
        report = dict(environment='iOS device', renderQuality='automatic',
                      skyCaptures=['globe-sky-ground-before.jpg','globe-sky-ground-after.jpg'])
        rows = [dict(draw_us=i*100000, submitted_us=1, quality='automatic', quality_zoom=5.4,
                     surface_width=1179, surface_height=2556, sky_mix=1,
                     sky_width=786, sky_height=1704, ground_mix=weight,
                     ground_width=786 if weight else 1179, ground_height=1704 if weight else 2556,
                     capture=label) for i,(weight,label) in enumerate([
                         (0,'ground-before'), (.4,''), (1,'ground-after'), (.4,''), (0,'')])]
        rows[-1]['quality_zoom'] = 100
        self.assertEqual(sky_history(report, rows), [(0,'efficient'), (.1,'ground fade'),
                         (.2,'landscape'), (.3,'ground fade'), (.4,'efficient')])
        for name, value in [('sky_mix',.9), ('quality_zoom',11), ('ground_width',1179),
                            ('capture','ground-after')]:
            original, rows[1][name] = rows[1][name], value
            with self.assertRaises(ValueError):
                sky_history(report, rows)
            rows[1][name] = original

    def test_rate_label_uses_the_first_actual_request(self):
        self.assertEqual(request_label([(0.005, '120')]), '120 Hz requested throughout')
        self.assertEqual(request_label([(0.01, '60')]), '60 Hz requested from the start')
        self.assertIn('minute 2', request_label([(0, '120'), (60, '60')]))
        self.assertIn('30 Hz', request_label([(0, '120'), (143, '30')]))

    def test_eight_long_intervals_are_required(self):
        start = [0, 8335, 25005, 33340]  # One isolated double interval.
        after = [start[-1]+16670*i for i in range(1,9)]
        self.assertIsNone(slow_cadence(start+after[:-1]))
        self.assertEqual(slow_cadence(start+after), 0.05001)
        self.assertIsNone(slow_cadence([12503*i for i in range(9)]))

    def test_worst_windows_check_both_sides_of_every_boundary(self):
        self.assertIsNone(lowest_rate([0, 500000], 1))
        stamps = [0, 100000, 200000, 300000, 1000000, 1450000, 1900000, 2000000]
        self.assertEqual(lowest_rate(stamps, 1), (1, 0.3))
        self.assertEqual(lowest_rate(stamps, 2), (3.5, 0))

    def test_state_changes_can_precede_or_follow_a_request(self):
        rows = [
            dict(draw_us=10, hz='120', thermal='nominal'),
            dict(draw_us=8321, hz='60', thermal='nominal'),
            dict(draw_us=25032, hz='60', thermal='fair'),
            dict(draw_us=41702, hz='60', thermal='nominal'),
        ]
        self.assertEqual(series(rows, 'hz'), [(0.00001,'120'), (0.008321,'60')])
        self.assertEqual(series(rows, 'thermal'),
                         [(0.00001,'nominal'), (0.025032,'fair'), (0.041702,'nominal')])

    def test_layer_costs_skip_changes_in_heat_rate_and_phase(self):
        rows = [dict(draw_us=i*8335, phase='draft', metric='rain', period='week', hz='120',
                     thermal='fair' if i >= 2 else 'nominal', gpu_us=6000, low_power='0', omit='')
                for i in range(11)]
        rows[1].update(omit='mixed_thermal', gpu_us=500)
        rows[3].update(omit='layer', gpu_us=4500)
        rows[5].update(omit='control')
        rows[7].update(omit='mixed_hz', hz='60')
        rows[9].update(omit='mixed_phase', phase='approach')
        with redirect_stdout(io.StringIO()):
            results = layer_costs(rows)
        self.assertEqual(set(results), {'layer', 'control'})
        self.assertEqual(results['layer'][:4], (1,6,1.5,25))
        self.assertEqual(results['control'][2], 0)


if __name__ == '__main__':
    unittest.main()
