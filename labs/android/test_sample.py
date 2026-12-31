"""Only credit the lab's own decoded audio players on the emulator."""
import io
import struct
import unittest
from zipfile import ZipFile

from sample import APP, local_effects, media_only


def record(pid=891, player=167, name=APP):
    return (f'new player piid:{player} uid/pid:10151/{pid} package:{name} type:android.media.MediaPlayer\n'
            f'player piid:{player} format update:FormatInfo{{channelMask=0x1, sampleRate=44100}}\n'
            f'player piid:{player} event:stopped\n')


def references(owner, method):
    # Only the three DEX tables that the package check reads.
    data = bytearray(112)
    data[:8] = b'dex\n039\0'
    struct.pack_into('<IIII', data, 56, 2, 112, 1, 120)
    struct.pack_into('<II', data, 88, 1, 124)
    data += struct.pack('<IIIHHI', 132, 134+len(owner), 0, 0, 0, 1)
    data += bytes([len(owner)]) + owner + b'\0' + bytes([len(method)]) + method + b'\0'
    return data


class SampleAudioTest(unittest.TestCase):
    def test_secondary_dex_and_qualified_manager_methods(self):
        manager = b'Landroid/media/AudioManager;'
        for setter in (b'setMode', b'setSpeakerphoneOn'):
            with ZipFile(io.BytesIO(), 'w') as package:
                package.writestr('classes.dex', references(manager, b'requestAudioFocus'))
                package.writestr('classes2.dex', references(b'Landroid/transition/Visibility;', setter))
                self.assertEqual(media_only(package), ['requestAudioFocus'])
                package.writestr('classes3.dex', references(manager, setter))
                with self.assertRaisesRegex(ValueError, setter.decode()):
                    media_only(package)

    def test_filters_other_processes_and_packages(self):
        history=record()+record(890,168)+record(891,169,'other')+record(891,177)
        self.assertEqual(local_effects(history,891),dict(players=2,sampleRates=[44100]))

    def test_game_effects_require_their_own_attributes(self):
        attrs = 'player piid:167 new AudioAttributes: usage=USAGE_GAME content=CONTENT_TYPE_SONIFICATION\n'
        self.assertEqual(local_effects(record()+attrs, 891, game_attributes=True)['players'], 1)
        for missing in ('', attrs.replace('167', '168'), attrs.replace('GAME', 'MEDIA'),
                        attrs.replace('SONIFICATION', 'MUSIC')):
            with self.assertRaises(ValueError):
                local_effects(record()+missing, 891, game_attributes=True)

    def test_no_player_inactive_player_or_wrong_rate(self):
        for bad in ('',record(8910),record(name='other'),record().replace('44100','0'),
                    record().replace('event:stopped','event:created'),
                    record().replace('167 format','1670 format')):
            with self.assertRaises(ValueError):
                local_effects(bad,891)
