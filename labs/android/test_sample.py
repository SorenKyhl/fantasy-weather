"""Only credit the lab's own decoded audio players on the emulator."""
import unittest

from sample import APP, local_effects


def record(pid=891, player=167, name=APP):
    return (f'new player piid:{player} uid/pid:10151/{pid} package:{name} type:android.media.MediaPlayer\n'
            f'player piid:{player} format update:FormatInfo{{channelMask=0x1, sampleRate=44100}}\n'
            f'player piid:{player} event:stopped\n')


class SampleAudioTest(unittest.TestCase):
    def test_filters_other_processes_and_packages(self):
        history=record()+record(890,168)+record(891,169,'other')+record(891,177)
        self.assertEqual(local_effects(history,891),dict(players=2,sampleRates=[44100]))

    def test_no_player_inactive_player_or_wrong_rate(self):
        for bad in ('',record(8910),record(name='other'),record().replace('44100','0'),
                    record().replace('event:stopped','event:created'),
                    record().replace('167 format','1670 format')):
            with self.assertRaises(ValueError):
                local_effects(bad,891)
