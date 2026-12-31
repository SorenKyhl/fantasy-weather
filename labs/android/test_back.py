"""System Back must cross into the screens tracker exactly once at commit."""
import json
import unittest
from unittest.mock import Mock

import back


class BackTest(unittest.TestCase):
    @staticmethod
    def tap(page='welcome',closed='app'):
        return 'BACK_TAP '+json.dumps(dict(page=page,closed=closed,control='system.back'))

    def test_root_back_precedes_pause(self):
        pause='BACK_LIFECYCLE paused'
        for page in ('welcome','lobby','draft'):
            event=self.tap(page)
            back.verify(page,[event,pause,'BACK_LIFECYCLE detached'])
            for rows in ([pause],[event],[event,event,pause],[self.tap('rules','step'),pause],
                         [pause,event],[event,'BACK_STAGE welcome',pause]):
                with self.assertRaises(ValueError):
                    back.verify(page,rows)

    def test_rules_goes_back_one_step(self):
        event=self.tap('rules','step')
        back.verify('rules',[event,'BACK_STAGE welcome'])
        for rows in ([event],[self.tap('rules'),'BACK_STAGE welcome'],
                     [event,'BACK_STAGE welcome','BACK_LIFECYCLE paused']):
            with self.assertRaises(ValueError):
                back.verify('rules',rows)

    def test_aborted_swipe_has_no_tap_or_navigation(self):
        back.verify('lobby',['BACK_READY lobby'],True)
        for row in [self.tap('lobby'),'BACK_STAGE loading','BACK_LIFECYCLE paused']:
            with self.assertRaises(ValueError):
                back.verify('lobby',[row],True)

    def test_rejects_non_emulators_before_adb(self):
        for value in ('','10.0.0.1:5555','phone','emulator-11 other'):
            with self.assertRaises(ValueError):
                back.Study(value)

    def test_gesture_overlay_is_restored_after_failure(self):
        study=back.Study.__new__(back.Study)
        study.mode=Mock(side_effect=['0','2','0'])
        study.shell=Mock(return_value='[ ] '+back.GESTURES)
        with self.assertRaises(TimeoutError):
            with study.gesture_mode():
                raise TimeoutError
        study.shell.assert_called_with('cmd','overlay','disable','--user','current',back.GESTURES)
        self.assertEqual(study.mode.call_count,3)

    def test_preconfigured_navigation_is_left_alone(self):
        study=back.Study.__new__(back.Study)
        study.mode=Mock(return_value='2')
        study.shell=Mock()
        with self.assertRaises(ValueError):
            with study.gesture_mode():
                self.fail('Unexpected mode accepted')
        study.shell.assert_not_called()
