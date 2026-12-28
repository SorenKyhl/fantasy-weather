"""Check analysis boundaries independently of the measured files."""
import io
import unittest
from contextlib import redirect_stdout

from bar_study import layer_costs, request_label, series, slow_cadence


class FrameAnalysis(unittest.TestCase):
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
